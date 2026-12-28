--!strict
--[[
	Plays golf like a person. One brain per bot and hole:

		local brain = BotBrain.new(world, holeFile, Personalities.list[1], function()
			return generator:NextNumber()
		end)
		-- every frame:
		local shot = brain:think(ball, tick, 0.001)
		if shot then
			BallSim.strike(ball, shot.direction, shot.power)
		end

	`holeFile` is the table from assets/holes, `tick` the tick the simulation does next. think() returns nil until the
	moment has come to hit the ball. It never works longer than the budget (plus a few simulated ticks), so a search
	simply takes more frames when the server is busy; to the players that looks like thinking.
]]

local BallSim = require(script.Parent.Parent.Physics.BallSim)
local Caddie = require(script.Parent.Caddie)
local Personalities = require(script.Parent.Personalities)
local PhysicsConfig = require(script.Parent.Parent.Physics.PhysicsConfig)
local Route = require(script.Parent.Route)
local Sight = require(script.Parent.Sight)
local Thought = require(script.Parent.Thought)
local World = require(script.Parent.Parent.Physics.World)

type Ball = BallSim.Ball
type Idea = Caddie.Idea

export type Shot = {
	direction: Vector3,
	power: number,
	joke: boolean, -- it knows better; a good moment for an emote
}

type Plan = {
	heading: number,
	power: number,
	tick: number,
	idea: Idea?,
	joke: boolean,
}

type Fields = {
	caddie: Caddie.Caddie,
	personality: Personalities.Personality,
	random: () -> number,
	trial: Caddie.Trial,
	-- this frame
	ball: Ball,
	now: number,
	-- this turn
	hitTick: number?, -- when it would like to hit; nil between turns
	spot: Vector3, -- where the ball lay when the current thought began
	thought: Thought.Thought?,
	plan: Plan?,
	-- what it has learned on this hole
	strokes: number,
	joked: boolean,
	push: number, -- plays harder or softer than it looks, after a shot that went wrong
	lastSpot: Vector3?,
	lastIdea: Idea?,
	tired: { [Idea]: number }, -- ideas that have failed before
}

local BotBrain = {}
BotBrain.__index = BotBrain

export type BotBrain = typeof(setmetatable({} :: Fields, BotBrain))

local RATE = PhysicsConfig.TICK_RATE
local TAU = 2 * math.pi

-- Obstacles: how far ahead a gap is looked for, in steps of this many ticks.
local MOMENT_STEP = 32
local MOMENTS = 20
-- A shot can be planned for this many ticks from now at the earliest.
local REACTION = 12
-- How much better a shot has to leave the ball, in strokes, before a bot leaves a raft with it.
local WORTH_LEAVING = 0.3
local RIDE_PATIENCE = 8 * RATE
-- A thorough search may keep everybody waiting this much longer than planned; then the best idea so far has to do.
local OVERTIME = 2.5 * RATE
-- A stroke that gains less than this many studs has gone wrong.
local NO_GAIN = 3
-- Nobody knows exactly where a ball goes after a bank: each of the first two adds this share to the aim error.
local BANK_ERROR = 0.8

function BotBrain.new(
	world: World.World,
	hole: Caddie.HoleFile,
	personality: Personalities.Personality,
	random: () -> number,
	caddie: Caddie.Caddie? -- the solver brings its own
): BotBrain
	local fields: Fields = {
		caddie = caddie or Caddie.of(world, hole),
		personality = personality,
		random = random,
		trial = Caddie.newTrial(),
		ball = BallSim.newBall(world.data.tee),
		now = 0,
		hitTick = nil,
		spot = Vector3.zero,
		thought = nil,
		plan = nil,
		strokes = 0,
		joked = false,
		push = 1,
		lastSpot = nil,
		lastIdea = nil,
		tired = {},
	}
	return setmetatable(fields, BotBrain)
end

-- Normally distributed, mostly between -2 and 2.
local function bell(self: BotBrain): number
	local u, v = math.max(self.random(), 1e-6), self.random()
	return math.sqrt(-2 * math.log(u)) * math.cos(TAU * v)
end

-- Where the way leads from here.
local function wayAhead(self: BotBrain, ahead: number): number
	local route, pos = self.caddie.route, self.ball.pos
	return Caddie.heading(pos, Route.point(route, Route.locate(route, pos) + ahead))
end

-- Something nobody would do who wants to win.
local function joke(self: BotBrain): Plan
	local main, kind = wayAhead(self, 10), self.random()
	local heading, power
	if kind < 0.4 then -- see how far it flies
		heading, power = main + math.rad(20) * (self.random() * 2 - 1), 1
	elseif kind < 0.7 then -- the smallest putt in the world
		heading, power = main, 0.04
	else -- the other way round
		heading, power = main + math.pi + math.rad(30) * (self.random() * 2 - 1), 0.45
	end
	return { heading = heading, power = power, tick = self.hitTick or self.now, idea = nil, joke = true }
end

-- A beginner's shot: at the cup if there is a line, else as far along the way as one can see.
local function byEye(self: BotBrain): Plan
	local caddie, from = self.caddie, self.ball.pos
	local world, route = caddie.world, caddie.route
	local target, pace = caddie.cup, 12
	if not Sight.clear(world, from, caddie.cup) then
		local along = Route.locate(route, from)
		local seen = Caddie.seen(caddie, from, along)
		if seen > 7 then
			target, pace = Route.point(route, along + seen), 6
		else
			-- Something is in the way, or there is a gap: just hit it properly.
			target, pace = Route.point(route, along + math.max(seen, 6) + 6), 40
		end
	end
	local speed = Sight.speedFor(world, from, target, pace)
		* self.push
		* (0.93 + 0.14 * self.personality.boldness)
	return {
		heading = Caddie.heading(from, target),
		power = Sight.powerFor(speed),
		tick = self.hitTick or self.now,
		idea = nil,
		joke = false,
	}
end

-- How far this bot will be off when it plays an idea, in degrees.
local function aimError(self: BotBrain, idea: Idea?): number
	return self.personality.skill.aimError * (1 + if idea then BANK_ERROR * math.min(idea.banks, 2) else 0)
end

-- The idea this bot likes best. Those who cannot rely on their aim look at what happens when they miss.
local function favourite(self: BotBrain, note: Caddie.Note, without: { [Idea]: boolean }): Idea?
	local skill, boldness = self.personality.skill, self.personality.boldness
	local best: Idea?, bestCost = nil, math.huge
	for _, idea in note.ideas do
		if idea.effort <= skill.effort and not without[idea] then
			local trust = 1 / (1 + 0.8 * aimError(self, idea) ^ 2)
			trust += (1 - trust) * 0.5 * boldness
			local cost = idea.left * trust + idea.beside * (1 - trust) + (self.tired[idea] or 0)
			if cost < bestCost then
				best, bestCost = idea, cost
			end
		end
	end
	return best
end

-- An idea may come from a ball that lay a little further left; aims it again from where this ball really is.
local function fitted(self: BotBrain, note: Caddie.Note, idea: Idea, pause: () -> ()): (number, number)
	local caddie, pos, start = self.caddie, self.ball.pos, note.start.pos
	if idea.outcome ~= Caddie.SUNK or vector.magnitude(pos - start) < 0.05 then
		return idea.heading, idea.power
	end
	local heading = idea.heading
	if Sight.clear(caddie.world, pos, caddie.cup) then
		heading += Caddie.heading(pos, caddie.cup) - Caddie.heading(start, caddie.cup)
	end
	local tries = 6 * self.personality.skill.effort
	local world, now = caddie.still, self.now
	local power
	heading, power = Caddie.hone(caddie, self.trial, self.ball, heading, idea.power, world, now, tries, pause)
	return heading, power
end

--[[
	Looks for a moment at which the shot gets past the moving obstacles. Returns that tick, or the least bad one and how
	many strokes would still be needed after it.
]]
local function findMoment(
	self: BotBrain,
	heading: number,
	power: number,
	wanted: number,
	pause: () -> ()
): (number, number)
	local caddie, trial, ball = self.caddie, self.trial, self.ball
	local at = self.hitTick or self.now
	local best, bestTick = math.huge, at
	for _ = 1, MOMENTS do
		at = math.max(at, self.now + REACTION)
		Caddie.try(caddie, trial, ball, heading, power, caddie.world, at, pause)
		local left = Caddie.left(caddie, trial, ball.pos)
		if left < best then
			best, bestTick = left, at
		end
		if left <= wanted + 0.2 then
			break
		end
		at += MOMENT_STEP
	end
	return bestTick, best
end

local function byThought(self: BotBrain, pause: () -> (), wait: () -> ()): Plan
	local caddie, skill = self.caddie, self.personality.skill
	local note = Caddie.note(caddie, self.ball, self.now)
	local thought = self.thought :: Thought.Thought
	while not Caddie.study(caddie, note, skill.effort, thought.deadline) do
		if note.effort > 0 and self.now > (self.hitTick or self.now) + OVERTIME then
			break
		end
		wait()
	end

	local rejected: { [Idea]: boolean } = {}
	local fallback: Plan?, fallbackLeft = nil, math.huge
	for _ = 1, 3 do
		local idea = favourite(self, note, rejected)
		if not idea then
			break
		end
		local heading, power = fitted(self, note, idea, pause)
		local plan: Plan =
			{ heading = heading, power = power, tick = self.hitTick or self.now, idea = idea, joke = false }
		if not idea.meets then
			return plan
		end
		local moment, left = findMoment(self, heading, power, idea.left, pause)
		plan.tick = moment + bell(self) * skill.timingError * RATE
		if left <= idea.left + 0.2 then
			return plan
		elseif left < fallbackLeft then
			fallback, fallbackLeft = plan, left
		end
		rejected[idea] = true
	end
	return fallback or byEye(self)
end

--[[
	On a raft or any other moving floor: there is no time for a long search, and the best moment comes by itself. Tries
	one simple shot after the other from wherever the ball is now and takes the first that leads on.
]]
local function byRide(self: BotBrain, pause: () -> (), wait: () -> ()): Plan
	local caddie, trial = self.caddie, self.trial
	local simple = self.personality.skill.effort == 0
	local hitTick = self.hitTick or self.now
	while true do
		for _, ahead in { 0, 7, 14, 24 } do
			for _, distance in { 9, 20, 40 } do
				local heading = if ahead == 0
					then Caddie.heading(self.ball.pos, caddie.cup)
					else wayAhead(self, ahead)
				local power = Sight.powerFor(math.sqrt(2 * distance * 15))
				local at = self.now
				if at >= hitTick then
					local here = Caddie.guess(caddie, self.ball.pos)
					Caddie.try(caddie, trial, self.ball, heading, power, caddie.world, at, pause)
					local worth = Caddie.left(caddie, trial, self.ball.pos) < here - WORTH_LEAVING
					if worth or simple or at > hitTick + RIDE_PATIENCE then
						return { heading = heading, power = power, tick = self.now, idea = nil, joke = false }
					end
				end
				wait()
			end
		end
	end
end

local function startTurn(self: BotBrain)
	local personality, ball = self.personality, self.ball
	self.hitTick = self.now + math.round(personality.patience * (0.6 + 0.8 * self.random()) * RATE)

	local lastSpot = self.lastSpot
	if lastSpot then
		local route = self.caddie.route
		if Route.locate(route, ball.pos) - Route.locate(route, lastSpot) >= NO_GAIN then
			self.push = 1
		else
			-- That went wrong. Beginners try it harder; when the ball was lost it could also have been too hard.
			local lost = vector.magnitude(ball.pos - lastSpot) < 0.05
			local harder = not lost or self.random() < 0.5
			self.push = math.clamp(self.push * (if harder then 1.25 else 0.8), 0.5, 2)
			local idea = self.lastIdea
			if idea then
				self.tired[idea] = (self.tired[idea] or 0) + 0.35
			end
		end
	end
end

local function decide(self: BotBrain, pause: () -> (), wait: () -> ()): Plan
	if self.ball.state == BallSim.MOVING then
		return byRide(self, pause, wait)
	elseif not self.joked and self.strokes < 5 and self.random() < self.personality.mischief then
		self.joked = true
		return joke(self)
	elseif self.personality.skill.effort == 0 then
		return byEye(self)
	end
	return byThought(self, pause, wait)
end

function BotBrain.think(self: BotBrain, ball: Ball, tick: number, budgetSeconds: number): Shot?
	local deadline = os.clock() + budgetSeconds
	self.ball, self.now = ball, tick
	if not ball.ready then
		-- Rolling, or knocked away while its owner was still looking at it.
		self.thought, self.plan = nil, nil
		return nil
	end
	if not self.hitTick then
		startTurn(self)
	end
	if ball.state == BallSim.REST and vector.magnitude(ball.pos - self.spot) > 0.05 then
		self.thought, self.plan = nil, nil
		self.spot = ball.pos
	end
	if not self.plan then
		local thought: Thought.Thought = self.thought
			or Thought.new(function(pause, wait)
				self.plan = decide(self, pause, wait)
			end)
		self.thought = thought
		Thought.continue(thought, deadline)
	end

	local plan = self.plan
	if not plan or tick < plan.tick then
		return nil
	end
	local skill = self.personality.skill
	local heading = plan.heading + bell(self) * math.rad(aimError(self, plan.idea))
	local power = math.clamp(plan.power * (1 + bell(self) * skill.powerError), 0.01, 1)
	self.strokes += 1
	self.lastSpot, self.lastIdea = ball.pos, plan.idea
	self.hitTick, self.thought, self.plan = nil, nil, nil
	return { direction = Caddie.direction(heading), power = power, joke = plan.joke }
end

return BotBrain
