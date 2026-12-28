--!strict
--[[
	Practice opponents: somebody who is alone in a public server gets company until another person arrives. Then the bots
	finish the hole and go. In a private room they come when the host wants them, however many people are there.

	They are always marked as bots, wear what everybody gets for free, and have manners: they let a person begin, they take
	their time, but nobody ever waits for them (Match estimates what they still need). Beginners get gentle ones.

	Shared/Bot decides their shots. All bots together may think for a short moment per frame, less when the server is busy.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local BallSim = require(Shared.Physics.BallSim)
local Balls = require(script.Parent.Balls)
local BotBrain = require(Shared.Bot.BotBrain)
local Catalog = require(Shared.Catalog)
local Channel = require(script.Parent.Channel)
local Config = require(Shared.Config)
local Content = require(Shared.Content)
local HoleSim = require(Shared.Netcode.HoleSim)
local ItemList = require(Shared.Items)
local Items = require(script.Parent.Items)
local Match = require(script.Parent.Match)
local Personalities = require(Shared.Bot.Personalities)
local Racers = require(script.Parent.Racers)
local Rules = require(Shared.Rules)

type Racer = Racers.Racer

type Bot = {
	racer: Racer,
	personality: Personalities.Personality,
	clumsy: boolean, -- plays worse than it could, for this match
	brain: BotBrain.BotBrain?,
	serial: number, -- the hole the brain is for
	itemTime: number, -- when it thinks about its party item again
	reactTime: number, -- not another reaction before this
}

local Bots = {}

-- Seconds of thinking per frame for all bots, and when the frames take longer than they should.
local BUDGET, BUDGET_BUSY = 0.0015, 0.0004
local BUSY_FRAME = 1 / 40
-- They come in one after the other, like people do.
local FIRST_ARRIVAL, NEXT_ARRIVAL = 4, { 1.2, 3 }
local FAREWELL = 3
local REACT_PAUSE = 14
-- They wait this long for the first hit of a person, and then a gentle bot takes this much more time for every shot.
local POLITE = 12
local GENTLE_PATIENCE = 2.5
-- Below these levels somebody plays their first match, is new here, or has not met the really good ones yet.
local FIRST, NEW, PRACTISED = 2, 3, 5
-- With two left hands. In our model (tests/ages_players.luau) a child with some help comes first in 50 to 72 % of the matches
-- against two of these, depending on the course, and in 12 to 26 % against the gentle ones.
local CLUMSY: Personalities.Skill = { effort = 0, aimError = 7, powerError = 0.26, timingError = 0.5 }

local random = Random.new()
local bots: { Bot } = {}
local nextArrival = 0
local turn = 0
local budget = BUDGET
local rested: Personalities.Personality? = nil -- the one who left last
local lost: { [number]: number } = {} -- by user id: matches alone behind a bot. A win takes one away.
local begun = false -- a person has hit on this hole

local function roll(): number
	return random:NextNumber()
end

-- Who comes along -------------------------------------------------------------

-- How many bots there should be right now.
function Bots.wanted(): number
	local people, wish = Racers.people(), Match.house.bots
	if wish == nil then
		-- Not a private room, or one in which nobody has decided.
		wish = Config.BOTS and people == 1 and (ReplicatedStorage.Match:GetAttribute("RoomCode") or "") == ""
	end
	return if wish and people > 0
		then math.clamp(Config.MAX_PLAYERS - people, 0, Config.BOTS_FOR_ONE_PLAYER)
		else 0
end

--[[
	The strongest kind of golfer who may come (Skill.effort). Everybody should win now and then: whoever is new, wants a lot
	of help or has just lost against bots gets the gentle kinds, and the really good ones only come for people who have been
	here for a while. In the first match of all, and after two lost ones, even those are clumsy (-1). With several people the
	one who needs it most decides.
]]
function Bots.strongest(): number
	local limit = 2
	for _, racer in Racers.list do
		if racer.player then
			local level = racer.record:GetAttribute("Level") :: number? or 1
			local losses = lost[racer.userId] or 0
			local gentle = level < NEW or losses > 0 or racer.record:GetAttribute("Help") == "big"
			local mine = if level < FIRST or losses > 1
				then -1
				elseif gentle then 0
				elseif level < PRACTISED then 1
				else 2
			limit = math.min(limit, mine)
		end
	end
	return limit
end

local function choosePersonality(): Personalities.Personality
	local limit = math.max(Bots.strongest(), 0)
	local fresh = {}
	for _, personality in Personalities.list do
		local taken = personality.skill.effort > limit or personality == rested
		for _, bot in bots do
			-- Two of the same strength would make a dull match, unless both have to be gentle.
			local same = bot.personality.skill == personality.skill and limit > 0
			taken = taken or same or bot.personality == personality
		end
		if not taken then
			table.insert(fresh, personality)
		end
	end
	if #fresh == 0 then
		fresh = Personalities.list
	end
	return fresh[random:NextInteger(1, #fresh)]
end

local function dress(racer: Racer)
	for _, kind in Catalog.KINDS do
		local choice = Catalog.free(kind)
		if #choice > 0 then
			Racers.set(racer, kind, choice[random:NextInteger(1, #choice)].id)
		end
	end
	Racers.set(racer, "Help", "none")
end

local function arrive()
	local personality = choosePersonality()
	local racer = Racers.add(nil, personality.name)
	dress(racer)
	table.insert(bots, {
		racer = racer,
		personality = personality,
		clumsy = Bots.strongest() < 0,
		brain = nil,
		serial = 0,
		itemTime = 0,
		reactTime = os.clock() + 6,
	})
end

-- Those who came last go first. The list is kept in order by `removed`.
local function sendAway(count: number)
	for _ = 1, math.min(count, #bots) do
		Racers.remove(bots[#bots].racer)
	end
end

local function checkGuests()
	local wanted = Bots.wanted()
	if Racers.people() == 0 then
		sendAway(#bots)
	elseif #bots < wanted and Match.phase() == "Play" and os.clock() >= nextArrival then
		nextArrival = os.clock() + random:NextNumber(NEXT_ARRIVAL[1], NEXT_ARRIVAL[2])
		arrive()
	end
end

-- Playing -----------------------------------------------------------------------

local function react(bot: Bot, kind: string, chance: number)
	local time = os.clock()
	if time >= bot.reactTime and roll() < chance then
		bot.reactTime = time + REACT_PAUSE * (1 + roll())
		task.delay(0.4 + roll(), function()
			if table.find(bots, bot) then
				Channel.tellAll("React", { id = bot.racer.id, kind = kind })
			end
		end)
	end
end

-- Party items: now and then, whenever it makes sense for that item. Bots never aim at anybody in particular.
local function playItem(bot: Bot, ball: BallSim.Ball, hole: Balls.Hole)
	local item = ItemList.get(bot.racer.record:GetAttribute("Item"))
	local time = os.clock()
	if not item or time < bot.itemTime then
		return
	end
	local rolls = ball.state == BallSim.MOVING and not ball.ready
	local way = hole.world.cupPos - ball.pos
	local good
	if item.id == "ice" then
		-- Rolling past the cup is the moment for it.
		good = rolls and way.Magnitude < 7 and ball.vel:Dot(way) < 0 and ball.vel.Magnitude > 6
	elseif item.id == "spring" then
		good = rolls and ball.vel.Magnitude > 15 and way.Magnitude > 20
	elseif item.id == "magnet" then
		good = ball.ready and way.Magnitude < 25
	else
		good = true
	end
	if good then
		bot.itemTime = time + 2 + 3 * roll()
		if roll() < 0.7 then
			Items.use(bot.racer, HoleSim.packYaw(way))
		end
	end
end

local function brainOf(bot: Bot, hole: Balls.Hole): BotBrain.BotBrain
	local brain = bot.brain
	if not brain or bot.serial ~= hole.serial then
		local personality = bot.personality
		if personality.skill.effort == 0 then
			personality = table.clone(personality)
			personality.patience += GENTLE_PATIENCE
			personality.skill = if bot.clumsy then CLUMSY else personality.skill
		end
		brain = BotBrain.new(hole.world, Content.hole(hole.id) :: any, personality, roll)
		bot.brain, bot.serial = brain, hole.serial
		bot.itemTime = os.clock() + 2 + 5 * roll()
	end
	return brain :: BotBrain.BotBrain
end

local function think(clock: number)
	local hole = Balls.hole
	if not hole or #bots == 0 or Match.phase() ~= "Play" then
		return
	end
	if not begun and Balls.seconds(hole) < POLITE then
		return
	end
	local deadline = os.clock() + budget
	-- Another one begins in every frame, so that a long thought of one does not keep the others from playing.
	turn += 1
	for i = 1, #bots do
		local bot = bots[(turn + i) % #bots + 1]
		local ball = Balls.of(bot.racer)
		if ball and bot.racer.status == "Playing" and ball.state ~= BallSim.SUNK then
			local left = deadline - os.clock()
			if left > 0 then
				local shot = brainOf(bot, hole):think(ball, clock, left)
				if shot and Balls.shoot(bot.racer, shot.direction, shot.power) and shot.joke then
					react(bot, "dance", 0.8)
				end
			end
			if Match.mode().items then
				playItem(bot, ball, hole)
			end
		end
	end
end

-- A word from the bots when somebody has holed out, themselves included.
local function onFinished(racer: Racer, number: number, score: Rules.HoleScore)
	local par = Content.hole(Match.setup().holes[number]).par
	for _, bot in bots do
		if racer == bot.racer then
			if score.outcome == "Holed" and score.strokes < par then
				react(bot, "confetti", 0.7)
			end
		elseif racer.player and score.outcome == "Holed" and score.strokes <= par then
			react(bot, "clap", if score.strokes == 1 then 1 else 0.35)
		end
	end
end

function Bots.init()
	Racers.removed:connect(function(racer: Racer)
		for index, bot in bots do
			if bot.racer == racer then
				table.remove(bots, index)
				break
			end
		end
		if racer.player and Racers.people() == 1 then
			nextArrival = os.clock() + FIRST_ARRIVAL
		end
	end)
	Racers.added:connect(function(racer: Racer)
		if racer.player then
			nextArrival = os.clock() + FIRST_ARRIVAL
		end
	end)
	Balls.struck:connect(function(racer: Racer)
		begun = begun or racer.player ~= nil
	end)
	Match.holeStarted:connect(function()
		begun = false
	end)
	-- They stay for the scores. After the last hole they also stay for the podium.
	Match.holeEnded:connect(function(number: number)
		if number < #Match.setup().holes then
			task.wait(FAREWELL)
			if Match.phase() ~= "Play" then
				sendAway(#bots - Bots.wanted())
			end
		end
	end)
	Match.matchEnded:connect(function(results: { Match.Result })
		if Racers.people() == 1 then
			for _, result in results do
				if result.racer.player and #bots > 0 then
					local id = result.racer.userId
					lost[id] = math.clamp((lost[id] or 0) + (if result.place > 1 then 1 else -1), 0, 2)
				end
			end
		end
	end)
	Match.matchStarted:connect(function()
		sendAway(#bots - Bots.wanted())
		if bots[1] then
			-- A new face for the new match, and nobody who has become too strong.
			rested = bots[1].personality
			Racers.remove(bots[1].racer)
			local limit = Bots.strongest()
			for _, bot in table.clone(bots) do
				bot.clumsy = limit < 0
				if bot.personality.skill.effort > math.max(limit, 0) then
					Racers.remove(bot.racer)
				end
			end
		end
	end)
	Match.finished:connect(onFinished)
	Balls.stepped:connect(think)
	RunService.Heartbeat:Connect(function(dt)
		budget = if dt > BUSY_FRAME then BUDGET_BUSY else BUDGET
	end)
end

function Bots.start()
	while true do
		task.wait(0.5)
		checkGuests()
	end
end

return Bots
