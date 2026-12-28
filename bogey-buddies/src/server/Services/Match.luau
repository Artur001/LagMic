--!strict
--[[
	The endless loop: a match of nine holes, the results, a vote, the next match. There is no lobby
	and nobody ever waits to be let in: whoever joins gets a ball at once.

	The state of the match is written to the attributes of ReplicatedStorage.Match for all clients
	(docs/ARCHITECTURE.md). Other services listen to the signals below.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local BallSim = require(Shared.Physics.BallSim)
local Balls = require(script.Parent.Balls)
local Channel = require(script.Parent.Channel)
local Config = require(Shared.Config)
local Content = require(Shared.Content)
local Modes = require(Shared.Modes)
local Racers = require(script.Parent.Racers)
local Rules = require(Shared.Rules)
local Signal = require(Shared.Signal)

type Racer = Racers.Racer

export type Setup = {
	course: string,
	mode: string,
	holes: { string },
}

export type Result = {
	racer: Racer,
	place: number,
	total: number,
	strokes: number,
	holesPlayed: number,
}

-- What a private room may change. Public servers keep these values.
export type House = {
	holes: number, -- per match
	clock: number, -- multiplies the time per hole, 0 = no clock
	strokeLimit: number?,
	collisions: boolean?,
	bots: boolean?,
	voting: boolean, -- false: the host picks the next course
}

local Match = {
	matchStarted = Signal.new(), -- (setup)
	holeStarted = Signal.new(), -- (holeNumber, Balls.Hole)
	finished = Signal.new(), -- (racer, holeNumber, HoleScore)
	holeEnded = Signal.new(), -- (holeNumber)
	matchEnded = Signal.new(), -- ({ Result }, setup)
	voteCast = Signal.new(), -- (racer)

	house = {
		holes = Config.HOLES_PER_MATCH,
		clock = 1,
		strokeLimit = nil,
		collisions = nil,
		bots = nil,
		voting = true,
	} :: House,
	-- Set by the host of a private room: played next, without a vote.
	chosen = nil :: { course: string, mode: string }?,
	-- Set to end the current hole or match early (host panel).
	cut = nil :: ("Hole" | "Match")?,
}

local Time = Config.Time
local record: any = ReplicatedStorage.Match

local phase = "Loading"
local setup: Setup = { course = "", mode = "Classic", holes = {} }
local mode: Modes.Mode = Modes.Classic
local number = 0 -- of the current hole
local par = 3
local serial = 0
local deadline = 0 -- server time, 0 = no clock
local hurried = false
local timeUp = false
local entered: { [Racer]: number } = {} -- seconds on the hole's clock when somebody started
local recent: { string } = {} -- courses played last

-- What people who left had on their card, in case they come back during the same match.
type Memory = { holes: { [number]: Rules.HoleScore }, number: number, strokes: number }
local departed: { [number]: Memory } = {}

local function set(name: string, value: any)
	record:SetAttribute(name, value)
end

local function setPhase(name: string, ends: number)
	phase = name
	set("PhaseEnds", ends)
	set("Phase", name)
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function strokeLimit(): number
	return Match.house.strokeLimit or mode.strokeLimit
end

-- Score cards -------------------------------------------------------------

local function refreshPlaces()
	local totals, played = {}, {}
	for _, racer in Racers.list do
		local total, count = 0, 0
		for _, hole in racer.holes do
			total += hole.score
			count += 1
		end
		if count > 0 then
			table.insert(played, racer)
			table.insert(totals, total)
		else
			Racers.set(racer, "Place", 0)
		end
	end
	for i, place in Rules.places(totals) do
		Racers.set(played[i], "Place", place)
	end
end

local function refreshCard(racer: Racer)
	local total, toPar = 0, 0
	for i, hole in racer.holes do
		total += hole.score
		toPar += hole.score - Content.hole(setup.holes[i]).par
	end
	Racers.set(racer, "Card", Rules.packCard(racer.holes, #setup.holes))
	Racers.set(racer, "Total", total)
	Racers.set(racer, "ToPar", if mode.scoring == "Strokes" then toPar else 0)
end

local function writeScore(
	racer: Racer,
	holeNumber: number,
	outcome: Rules.Outcome,
	strokes: number,
	seconds: number
)
	local holePar = Content.hole(setup.holes[holeNumber]).par
	racer.holes[holeNumber] = {
		outcome = outcome,
		strokes = strokes,
		score = Rules.score(mode, holePar, outcome, strokes, seconds),
	}
end

-- One racer on one hole ---------------------------------------------------

type Ending = "Holed" | "Limit" | "TimeUp" | "Skipped"

local function finish(racer: Racer, outcome: Ending)
	local hole = Balls.hole
	if racer.status ~= "Playing" or not hole then
		return
	end
	writeScore(racer, number, outcome, racer.strokes, Balls.seconds(hole) - (entered[racer] or 0))
	Racers.setStatus(racer, outcome)
	refreshCard(racer)
	refreshPlaces()
	if outcome ~= "Holed" then
		Balls.remove(racer)
	end
	Match.finished:fire(racer, number, racer.holes[number])
end

local function enter(racer: Racer)
	local hole = Balls.hole
	if not hole or racer.holes[number] then
		return
	end
	entered[racer] = Balls.seconds(hole)
	racer.helped = racer.helped or racer.record:GetAttribute("Help") == "big"
	Racers.setStatus(racer, "Playing")
	Balls.tee(racer)
end

-- Somebody joined: give them a card and, if there is time, a ball.
local function welcome(racer: Racer)
	local memory = departed[racer.userId]
	local strokes = 0
	if memory and racer.userId ~= 0 then
		departed[racer.userId] = nil
		racer.holes = memory.holes
		if memory.number == number then
			strokes = memory.strokes
		end
	end
	if phase == "Loading" or number == 0 then
		return
	end
	for missed = 1, number - 1 do
		if not racer.holes[missed] then
			writeScore(racer, missed, "Late", 0, 0)
		end
	end
	refreshCard(racer)
	refreshPlaces()
	if phase == "Play" and not timeUp and (deadline == 0 or deadline - now() >= Time.LATE_LIMIT) then
		Racers.setStrokes(racer, strokes)
		enter(racer)
	elseif phase == "Play" and not racer.holes[number] then
		writeScore(racer, number, "Late", 0, 0)
		refreshCard(racer)
	end
end

local function goodbye(racer: Racer)
	entered[racer] = nil
	if racer.userId ~= 0 then
		departed[racer.userId] = { holes = racer.holes, number = number, strokes = racer.strokes }
	end
	refreshPlaces()
end

-- The clock ---------------------------------------------------------------

local function setDeadline(time: number)
	deadline = time
	set("PhaseEnds", time)
end

-- People who can still finish, and people who already have.
local function count(): (number, number)
	local playing, done = 0, 0
	for _, racer in Racers.list do
		if racer.player then
			if racer.status ~= "Playing" and racer.status ~= "Waiting" then
				done += 1
			elseif racer.status == "Playing" and not racer.idle then
				playing += 1
			end
		end
	end
	return playing, done
end

local function updateClock(hole: Balls.Hole)
	local time = now()
	if deadline == 0 then
		if Racers.people() >= 2 and Match.house.clock > 0 then
			local start = math.max(time, hole.epoch + Time.INTRO)
			setDeadline(start + Rules.holeSeconds(mode, par) * Match.house.clock)
		end
	elseif not hurried then
		local playing, done = count()
		if playing > 0 and done > 0 and done >= 2 * playing then
			hurried = true
			setDeadline(math.min(deadline, time + Time.HURRY))
		end
	end
end

-- Bots do not keep people waiting: what is left is estimated.
local function finishBots()
	for _, racer in table.clone(Racers.list) do
		if not racer.player and racer.status == "Playing" then
			racer.strokes = math.clamp(racer.strokes + 1, 1, strokeLimit())
			Racers.setStrokes(racer, racer.strokes)
			finish(racer, "Holed")
		end
	end
end

local function playHole()
	local id = setup.holes[number]
	local doc = Content.hole(id)
	par = doc.par
	serial += 1
	deadline, hurried, timeUp = 0, false, false
	Match.cut = nil
	table.clear(entered)

	local collisions = mode.collisions
	if Match.house.collisions ~= nil then
		collisions = Match.house.collisions
	end
	local hole = Balls.open(id, serial, collisions)
	set("HoleNumber", number)
	set("HoleId", id)
	set("NextHoleId", setup.holes[number + 1] or "")
	set("HoleEpoch", hole.epoch)
	set("Slot", serial % 2)
	set("Collisions", collisions)
	set("StrokeLimit", strokeLimit())
	set("HoleSerial", serial)
	setPhase("Play", 0)
	for _, racer in Racers.list do
		Racers.setStrokes(racer, 0)
		enter(racer)
	end
	Match.holeStarted:fire(number, hole)

	local allDone: number? = nil
	while true do
		RunService.Heartbeat:Wait()
		updateClock(hole)
		local time = now()
		local playing, done = count()

		if playing == 0 and done > 0 then
			allDone = allDone or time
			if time - (allDone :: number) >= Time.LAST_LOOK then
				break
			end
		else
			allDone = nil
		end

		local limit = if deadline > 0 then deadline else hole.epoch + Time.SOLO_LIMIT
		if time >= limit or Match.cut then
			timeUp = true
			local rolling = false
			for _, racer in table.clone(Racers.list) do
				local ball = racer.status == "Playing" and Balls.of(racer)
				if ball then
					if ball.state == BallSim.MOVING and not ball.ready and time < limit + Time.OVERTIME then
						rolling = true
					elseif racer.player then
						finish(racer, "TimeUp")
					end
				end
			end
			if not rolling or Match.cut then
				break
			end
		elseif Racers.people() == 0 then
			break
		end
	end

	for _, racer in table.clone(Racers.list) do
		if racer.player then
			finish(racer, "TimeUp")
		end
	end
	finishBots()
	timeUp = true
	local last = number == #setup.holes
	setPhase("HoleResult", now() + (if last then Time.LAST_LOOK else Time.HOLE_RESULT))
	Match.holeEnded:fire(number)
	task.wait(if last then Time.LAST_LOOK else Time.HOLE_RESULT)
end

-- Results and vote --------------------------------------------------------

local function results(): { Result }
	local list: { Result } = {}
	local totals = {}
	for _, racer in Racers.list do
		local result: Result = { racer = racer, place = 0, total = 0, strokes = 0, holesPlayed = 0 }
		for _, hole in racer.holes do
			result.total += hole.score
			result.strokes += hole.strokes
			if hole.outcome ~= "Late" then
				result.holesPlayed += 1
			end
		end
		if result.holesPlayed > 0 then
			table.insert(list, result)
			table.insert(totals, result.total)
		end
	end
	for i, place in Rules.places(totals) do
		list[i].place = place
	end
	table.sort(list, function(a: Result, b: Result)
		return if a.place ~= b.place then a.place < b.place else a.racer.id < b.racer.id
	end)
	return list
end

local function shuffle<T>(list: { T }): { T }
	for i = #list, 2, -1 do
		local j = math.random(i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

type Card = { course: string, mode: string }

-- Three different courses that were not played just now, each in another mode.
local function deal(): { Card }
	local fresh, played = {}, {}
	for _, course in Content.courses() do
		local when = table.find(recent, course.id)
		table.insert(if when then played else fresh, course.id)
	end
	shuffle(fresh)
	table.sort(played, function(a: string, b: string)
		return (table.find(recent, a) :: number) < (table.find(recent, b) :: number)
	end)
	local courses = table.move(played, 1, #played, #fresh + 1, fresh)
	local modes = shuffle({ "Classic", "Party", "Rush" })
	local cards = {}
	for i = 1, 3 do
		cards[i] = { course = courses[(i - 1) % #courses + 1], mode = modes[i] }
	end
	return cards
end

local function podium(): Card
	local list = results()
	local cards = deal()
	for i, card in cards do
		set(`Card{i}Course`, card.course)
		set(`Card{i}Mode`, card.mode)
	end
	set("Winner", 0)
	set("NextHoleId", "") -- a match that was cut short still names a hole that will not be played
	set("Voting", Match.house.voting)
	for _, racer in Racers.list do
		racer.vote = 0
		Racers.set(racer, "Vote", 0)
	end
	local ends = now() + Time.PODIUM
	setPhase("Podium", ends)
	Match.matchEnded:fire(list, setup)

	while now() < ends do
		task.wait(0.25)
		if Match.chosen then
			break
		end
		local people, votes = 0, 0
		for _, racer in Racers.list do
			if racer.player and not racer.idle then
				people += 1
				votes += if racer.vote > 0 then 1 else 0
			end
		end
		if people == 0 and Racers.people() == 0 then
			break
		elseif people > 0 and votes == people and Match.house.voting then
			ends = math.min(ends, now() + 1.5)
		end
	end

	local chosen = Match.chosen
	Match.chosen = nil
	if not chosen then
		local counts = { 0, 0, 0 }
		for _, racer in Racers.list do
			if counts[racer.vote] then
				counts[racer.vote] += 1
			end
		end
		local winner = Rules.winner(counts, math.random())
		set("Winner", winner)
		chosen = cards[winner]
	end
	-- Clients start to build the first hole now, while the winning card is celebrated.
	set("NextHoleId", Content.course((chosen :: Card).course).holes[1])
	task.wait(2)
	return chosen :: Card
end

local function holesOf(course: string): { string }
	local wanted = Match.house.holes
	local holes = table.clone(Content.course(course).holes)
	if wanted > #holes then
		-- A long match goes on with the next course.
		local courses = Content.courses()
		for i, other in courses do
			if other.id == course then
				local following = courses[i % #courses + 1]
				table.move(following.holes, 1, #following.holes, #holes + 1, holes)
				break
			end
		end
	end
	return table.move(holes, 1, math.min(wanted, #holes), 1, {})
end

local function playMatch(card: Card)
	mode = Modes[card.mode] or Modes.Classic
	setup = { course = card.course, mode = mode.id, holes = holesOf(card.course) }
	table.insert(recent, 1, card.course)
	recent[3] = nil
	table.clear(departed)
	number = 0
	for _, racer in Racers.list do
		racer.holes = {}
		racer.helped = false
		refreshCard(racer)
	end
	refreshPlaces()
	set("Course", setup.course)
	set("Mode", setup.mode)
	set("HoleCount", #setup.holes)
	Match.matchStarted:fire(setup)

	for i = 1, #setup.holes do
		number = i
		playHole()
		if Racers.people() == 0 or Match.cut == "Match" then
			break
		end
	end
end

-- Actions -----------------------------------------------------------------

function Match.setup(): Setup
	return setup
end

function Match.mode(): Modes.Mode
	return mode
end

function Match.phase(): string
	return phase
end

function Match.holeNumber(): number
	return number
end

local function alone(racer: Racer): boolean
	return phase == "Play" and racer.status == "Playing" and Racers.people() == 1
end

function Match.init()
	Balls.mayShoot = function(racer)
		return phase == "Play" and not timeUp and racer.status == "Playing" and racer.strokes < strokeLimit()
	end
	Balls.struck:connect(function(racer: Racer)
		Racers.setStrokes(racer, racer.strokes + 1)
	end)
	Balls.changed:connect(function(racer: Racer, state: number)
		if state == BallSim.SUNK then
			finish(racer, "Holed")
		elseif state ~= BallSim.MOVING and state ~= BallSim.HELD and racer.strokes >= strokeLimit() then
			finish(racer, "Limit")
		end
	end)
	Racers.added:connect(welcome)
	Racers.removed:connect(goodbye)

	local lastReset: { [Racer]: number } = {}
	Racers.removed:connect(function(racer: Racer)
		lastReset[racer] = nil
	end)

	Channel.onAction("Ready", Balls.ready)
	Channel.onAction("Active", function(player)
		local racer = Racers.of(player)
		if racer then
			Racers.touch(racer)
		end
	end)
	Channel.onAction("Reset", function(player)
		local racer = Racers.of(player)
		if
			racer
			and phase == "Play"
			and racer.status == "Playing"
			and os.clock() - (lastReset[racer] or 0) > 1.5
		then
			lastReset[racer] = os.clock()
			Racers.touch(racer)
			Balls.putBack(racer)
		end
	end)
	Channel.onAction("Restart", function(player)
		local racer = Racers.of(player)
		local hole = Balls.hole
		if racer and hole and alone(racer) then
			Racers.setStrokes(racer, 0)
			entered[racer] = Balls.seconds(hole)
			Balls.tee(racer)
		end
	end)
	Channel.onAction("Skip", function(player)
		local racer = Racers.of(player)
		if racer and alone(racer) then
			finish(racer, "Skipped")
		end
	end)
	Channel.onAction("Vote", function(player, card: unknown)
		local racer = Racers.of(player)
		if racer and phase == "Podium" and Match.house.voting and (card == 1 or card == 2 or card == 3) then
			Racers.touch(racer)
			racer.vote = card :: number
			Racers.set(racer, "Vote", card)
			Match.voteCast:fire(racer)
		end
	end)
end

function Match.start()
	local following: Card? = nil
	while true do
		while Racers.people() == 0 do
			task.wait(0.1)
		end
		-- In a private room the host may have picked the first course already.
		local card = following or Match.chosen or { course = Config.FIRST_COURSE, mode = Config.FIRST_MODE }
		if not following then
			Match.chosen = nil
		end
		following = nil
		-- Whatever goes wrong on one course, the evening goes on with another one.
		local ok, problem = xpcall(function(): any
			playMatch(card)
			if Racers.people() > 0 then
				following = podium()
			end
			return nil
		end, debug.traceback)
		if not ok then
			warn(`[Match] {setup.course} hole {number} was given up: {problem}`)
			task.wait(2)
			following = deal()[1]
		end
	end
end

return Match
