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
local over = 0 -- when the time was up
local limit = 10 -- strokes on this hole; another house rule counts from the next one on
local entered: { [Racer]: number } = {} -- seconds on the hole's clock when somebody started
local asleep: { [Racer]: boolean } = {} -- slept until the end of a hole: nobody waits for them until they are back
local recent: { string } = {} -- courses played last

-- What people who left had on their card, in case they come back during the same match.
type Memory = {
	holes: { [number]: Rules.HoleScore },
	number: number, -- the hole they left on
	strokes: number, -- on that hole
	practised: number,
	entered: number?, -- when they had started it, nil when they only watched
	seconds: number, -- played on it
	helped: boolean,
}
local departed: { [number]: Memory } = {}

-- How long a bot is supposed to need for every stroke that is only estimated.
local BOT_STROKE = 4
-- Added to the total of guests when places are given, see rank().
local BEHIND = 1000000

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

-- Score cards -------------------------------------------------------------

-- How often a hole counts.
local function weight(holeNumber: number): number
	return if Rules.golden(mode, holeNumber, #setup.holes) then 2 else 1
end

-- What the places count for this hole as long as somebody still plays it: par. Where seconds are the score, what missing
-- a hole costs, and never less than the slowest of those who are in: the clock still runs for the others.
local function expected(): number
	if mode.scoring == "Strokes" then
		return par * weight(number)
	end
	local most = Rules.score(mode, par, "Late", 0, 0) * weight(number)
	for _, racer in Racers.list do
		local hole = racer.holes[number]
		most = math.max(most, if hole and hole.outcome == "Holed" then hole.score else 0)
	end
	return most
end

--[[
	What the places are made of: the total of the card, and what is expected for the hole that somebody still plays;
	otherwise a hole in one would send them to the last place until everybody is in. Whoever was there for fewer than half
	of the holes stands behind the others, because nobody should win a match with one good hole. nil: has not played a hole
	of this match.
]]
local function rank(racer: Racer): number?
	local total, holes, played = 0, 0, 0
	for _, hole in racer.holes do
		total += hole.score
		holes += 1
		played += if hole.outcome ~= "Late" then 1 else 0
	end
	if played == 0 then
		return nil
	end
	if number > 0 and not racer.holes[number] then
		total += expected()
	end
	return if played * 2 < holes then total + BEHIND else total
end

local function refreshPlaces()
	local ranks, ranked = {}, {}
	for _, racer in Racers.list do
		local mine = rank(racer)
		if mine then
			table.insert(ranked, racer)
			table.insert(ranks, mine)
		else
			Racers.set(racer, "Place", 0)
		end
	end
	for i, place in Rules.places(ranks) do
		Racers.set(ranked[i], "Place", place)
	end
end

local function refreshCard(racer: Racer)
	local total, toPar = 0, 0
	for i, hole in racer.holes do
		total += hole.score
		toPar += hole.score - Content.hole(setup.holes[i]).par * weight(i)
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
	local clock = Match.house.clock
	if clock == 0 then
		clock = Time.QUIET_LIMIT / Rules.holeSeconds(mode, holePar)
	end
	local score = Rules.score(mode, holePar, outcome, strokes, seconds, limit, clock)
	racer.holes[holeNumber] = { outcome = outcome, strokes = strokes, score = score * weight(holeNumber) }
end

-- One racer on one hole ---------------------------------------------------

type Ending = "Holed" | "Limit" | "TimeUp" | "Skipped" | "Cut"

-- `extra`: seconds on top of those on the clock.
local function finish(racer: Racer, outcome: Ending, extra: number?)
	local hole = Balls.hole
	if racer.status ~= "Playing" or not hole then
		return
	end
	local seconds = math.max(Balls.seconds(hole) - (entered[racer] or 0), 0) + (extra or 0)
	writeScore(racer, number, outcome, racer.strokes, seconds)
	if outcome == "TimeUp" and racer.idle then
		asleep[racer] = true
	end
	Racers.setStatus(racer, outcome)
	refreshCard(racer)
	refreshPlaces()
	if outcome ~= "Holed" then
		Balls.remove(racer)
	end
	Match.finished:fire(racer, number, racer.holes[number])
end

-- From when on somebody's own time counts. Where seconds are the score, everybody may enjoy the flight over the hole, and
-- whoever joins in the middle of it does not pay for the time that loading takes.
local function startClock(racer: Racer, hole: Balls.Hole, since: number?)
	local seconds, free = Balls.seconds(hole), 0
	if mode.scoring == "Time" then
		free = if seconds > Time.INTRO then seconds + Time.ARRIVE else Time.INTRO
	end
	local start = since or math.max(seconds, free)
	entered[racer] = start
	Racers.set(racer, "Since", hole.epoch + start)
end

-- `since`: when they had started this hole already, on the hole's clock.
local function enter(racer: Racer, since: number?)
	local hole = Balls.hole
	if not hole or racer.holes[number] then
		return
	end
	startClock(racer, hole, since)
	Racers.setStatus(racer, "Playing")
	Balls.tee(racer)
end

--[[
	Somebody joined: give them a card and, if there is time, a ball. Whoever was here before gets the old card back and
	goes on with the same number of strokes and the same clock, so that leaving never pays and a lost connection costs
	as little as possible.
]]
local function welcome(racer: Racer)
	local memory: Memory? = if racer.userId ~= 0 then departed[racer.userId] else nil
	if memory then
		departed[racer.userId] = nil
		racer.holes = memory.holes
		racer.helped = memory.helped
	end
	if phase == "Loading" or number == 0 then
		return
	end

	local done = racer.holes[number]
	local since = if memory and memory.number == number then memory.entered else nil
	local plays = phase == "Play"
		and not timeUp
		and not done
		and (since ~= nil or deadline == 0 or deadline - now() >= Time.LATE_LIMIT)
	for missed = 1, if plays then number - 1 else number do
		if not racer.holes[missed] then
			local begun = memory and memory.number == missed and memory.entered
			writeScore(
				racer,
				missed,
				"Late",
				if memory and begun then memory.strokes else 0,
				if memory and begun then memory.seconds else 0
			)
		end
	end
	refreshCard(racer)
	refreshPlaces()

	if memory and memory.number == number then
		Racers.setStrokes(racer, memory.strokes)
		racer.practised = memory.practised
	end
	if plays then
		enter(racer, since)
		if racer.strokes >= limit then
			finish(racer, "Limit") -- the last hit was still rolling when the connection went
		end
	elseif done and done.outcome ~= "Late" then
		-- Nobody has to wait for them.
		Racers.setStatus(racer, done.outcome)
	end
end

local function goodbye(racer: Racer)
	if racer.userId ~= 0 then
		local hole, since = Balls.hole, entered[racer]
		departed[racer.userId] = {
			holes = racer.holes,
			number = number,
			strokes = racer.strokes,
			practised = racer.practised,
			entered = since,
			seconds = if hole and since then math.max(Balls.seconds(hole) - since, 0) else 0,
			helped = racer.helped,
		}
	end
	entered[racer], asleep[racer] = nil, nil
	refreshPlaces()
end

-- The clock ---------------------------------------------------------------

local function setDeadline(time: number)
	deadline = time
	set("PhaseEnds", time)
end

-- Who the end of a hole depends on. Bots do not count, and people who slept through a whole hole do not either.
type Crowd = {
	playing: number,
	resting: number, -- could play but have not touched anything for a while
	over: number, -- finished, or came too late for this hole
	done: number, -- finished
}

local function crowd(): Crowd
	local people: Crowd = { playing = 0, resting = 0, over = 0, done = 0 }
	for _, racer in Racers.list do
		if not racer.player then
			continue
		elseif not racer.idle then
			asleep[racer] = nil
		end
		if racer.status ~= "Playing" then
			people.over += 1
			people.done += if racer.status == "Waiting" then 0 else 1
		elseif not racer.idle then
			people.playing += 1
		elseif not asleep[racer] then
			people.resting += 1
		end
	end
	return people
end

local function updateClock(hole: Balls.Hole, people: Crowd)
	local time = now()
	-- Alone there is no clock. Neither is there one in a room that does not want any.
	local clock = if Racers.people() >= 2 then Match.house.clock else 0
	local asleepOnly = people.playing == 0 and people.resting > 0 and people.over > 0
	-- Rooms that want more time, or none at all, are not hurried.
	local slow = clock == 1 and people.playing > 0 and people.done >= 2 * people.playing
	if asleepOnly or slow then
		if not hurried then
			hurried = true
			if deadline == 0 or deadline > time + Time.HURRY then
				setDeadline(time + Time.HURRY)
				set("Hurried", true)
			end
		end
	elseif clock == 0 then
		if deadline > 0 then
			hurried = false
			setDeadline(0)
			set("Hurried", false)
		end
	elseif deadline == 0 then
		setDeadline(math.max(time, hole.epoch + Time.INTRO) + Rules.holeSeconds(mode, par) * clock)
	end
end

-- Seconds since anybody has touched anything, on this hole.
local function quiet(hole: Balls.Hole): number
	local latest = -math.huge
	for _, racer in Racers.list do
		if racer.player then
			latest = math.max(latest, racer.lastInput)
		end
	end
	return math.min(os.clock() - latest, now() - hole.epoch)
end

-- Bots do not keep people waiting: what is left is estimated, and never as better than par.
local function finishBots()
	for _, racer in table.clone(Racers.list) do
		if not racer.player and racer.status == "Playing" then
			local made = racer.strokes
			local strokes = math.clamp(math.max(made + 1, par), 1, limit)
			Racers.setStrokes(racer, strokes)
			finish(racer, "Holed", (strokes - made) * BOT_STROKE)
		end
	end
end

--[[
	The time is up: balls that still roll may finish, and shots that are on their way from far away still count. Returns
	whether there is anything left to wait for.
]]
local function lastBalls(time: number): boolean
	local waiting = false
	for _, racer in table.clone(Racers.list) do
		local ball = racer.status == "Playing" and racer.player and Balls.of(racer)
		if ball then
			local rolls = ball.state == BallSim.MOVING and not ball.ready
			if time < over + (if rolls then Time.OVERTIME else Time.LATE_SHOT) then
				waiting = true
			else
				finish(racer, "TimeUp")
			end
		end
	end
	return waiting
end

-- The time for the score card. It ends early once everybody who is awake has seen enough.
local function showResult(seconds: number)
	for _, racer in Racers.list do
		racer.goesOn = false
		Racers.set(racer, "GoesOn", false)
	end
	local ends = now() + seconds
	setPhase("HoleResult", ends)
	Match.holeEnded:fire(number)
	while now() < ends do
		task.wait(0.1)
		local people, ready = 0, 0
		for _, racer in Racers.list do
			if racer.player and not racer.idle then
				people += 1
				ready += if racer.goesOn then 1 else 0
			end
		end
		if people > 0 and ready == people then
			ends = math.min(ends, now() + Time.GO_ON)
		end
	end
end

local function playHole()
	local id = setup.holes[number]
	local doc = Content.hole(id)
	par = doc.par
	serial += 1
	deadline, hurried, timeUp = 0, false, false
	limit = Match.house.strokeLimit or mode.strokeLimit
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
	set("StrokeLimit", limit)
	set("HoleSerial", serial)
	set("Hurried", false)
	setPhase("Play", 0)
	for _, racer in Racers.list do
		Racers.setStrokes(racer, 0)
		racer.practised = 0
		enter(racer)
	end
	Match.holeStarted:fire(number, hole)

	local alone = false
	local allDone: number? = nil
	while true do
		RunService.Heartbeat:Wait()
		local people = crowd()
		local time = now()
		alone = Racers.people() == 1

		if people.playing + people.resting == 0 and people.over > 0 then
			allDone = allDone or time
			if time - (allDone :: number) >= (if alone then Time.LAST_LOOK_ALONE else Time.LAST_LOOK) then
				break
			end
		else
			allDone = nil
		end
		if Match.cut or Racers.people() == 0 then
			break
		elseif not timeUp then
			updateClock(hole, people)
			if if deadline > 0 then time >= deadline else quiet(hole) >= Time.QUIET_LIMIT then
				timeUp, over = true, time
			end
		elseif not lastBalls(time) then
			break
		end
	end
	timeUp = true

	for _, racer in table.clone(Racers.list) do
		if racer.player then
			finish(racer, if Match.cut then "Cut" else "TimeUp")
		end
	end
	finishBots()
	showResult(
		if number == #setup.holes
			then Time.LAST_LOOK
			elseif alone then Time.HOLE_RESULT_ALONE
			else Time.HOLE_RESULT
	)
end

-- Results and vote --------------------------------------------------------

local function results(): { Result }
	local list: { Result } = {}
	local ranks = {}
	for _, racer in Racers.list do
		local result: Result = { racer = racer, place = 0, total = 0, strokes = 0, holesPlayed = 0 }
		for _, hole in racer.holes do
			result.total += hole.score
			result.strokes += hole.strokes
			if hole.outcome ~= "Late" then
				result.holesPlayed += 1
			end
		end
		local mine = rank(racer)
		if mine then
			table.insert(list, result)
			table.insert(ranks, mine)
		end
	end
	for i, place in Rules.places(ranks) do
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
	-- The last card is the same match once more, for those who want their revenge.
	if #setup.course > 0 then
		cards[3] = { course = setup.course, mode = setup.mode }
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
	-- `time`: when the shot was made. It may have been on the way for a while.
	Balls.mayShoot = function(racer: Racer, time: number?): boolean
		return phase == "Play"
			and racer.status == "Playing"
			and racer.strokes < limit
			and (not timeUp or (time ~= nil and time <= over))
	end
	Balls.struck:connect(function(racer: Racer)
		local hole = Balls.hole
		if hole and racer.strokes == 0 and (entered[racer] or 0) > Balls.seconds(hole) then
			-- Whoever does not wait for the end of the flight has started now.
			startClock(racer, hole, Balls.seconds(hole))
		end
		Racers.setStrokes(racer, racer.strokes + 1)
	end)
	Balls.changed:connect(function(racer: Racer, state: number)
		if state == BallSim.SUNK then
			finish(racer, "Holed")
		elseif state ~= BallSim.MOVING and state ~= BallSim.HELD and racer.strokes >= limit then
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
			racer.practised += racer.strokes
			Racers.setStrokes(racer, 0)
			startClock(racer, hole)
			Balls.tee(racer)
		end
	end)
	Channel.onAction("Skip", function(player)
		local racer = Racers.of(player)
		if racer and alone(racer) then
			finish(racer, "Skipped")
		end
	end)
	Channel.onAction("GoOn", function(player)
		local racer = Racers.of(player)
		if racer and phase == "HoleResult" and not racer.goesOn then
			Racers.touch(racer)
			racer.goesOn = true
			Racers.set(racer, "GoesOn", true)
		end
	end)
	Channel.onAction("Vote", function(player, card: unknown)
		local racer = Racers.of(player)
		if racer and phase == "Podium" and Match.house.voting and (card == 1 or card == 2 or card == 3) then
			Racers.touch(racer)
			racer.vote = card :: number
			Racers.set(racer, "Vote", card)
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
