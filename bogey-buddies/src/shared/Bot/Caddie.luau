--!native
--!strict
--[[
	What bots know about a hole: the way to the cup, good shots the solver wrote into the hole file, and what came out when
	somebody tried a shot in their head.

	All bots on a hole share one caddie (Caddie.of). A spot is worked out once, and a search that one bot has started is
	carried on by whichever bot thinks next, so five bots on the tee cost no more than one.

	Directions are headings in radians: 0 is -Z, a quarter turn is +X.
]]

local BallSim = require(script.Parent.Parent.Physics.BallSim)
local PhysicsConfig = require(script.Parent.Parent.Physics.PhysicsConfig)
local Route = require(script.Parent.Route)
local Sight = require(script.Parent.Sight)
local Surfaces = require(script.Parent.Parent.Physics.Surfaces)
local Thought = require(script.Parent.Thought)
local World = require(script.Parent.Parent.Physics.World)

type Ball = BallSim.Ball
type World = World.World

-- The parts of a hole file bots look at (see docs/CONTENT_FORMAT.md). `lines` are good shots from the tee as
-- { heading in degrees, power }.
export type HoleFile = {
	path: { { number } }?,
	solver: { lines: { { number } }? }?,
}

-- One simulated shot. Reused from shot to shot.
export type Trial = {
	ball: Ball, -- as it was at the end
	outcome: number, -- Caddie.SUNK, RESTED or LOST
	ticks: number,
	near: number, -- how close it came to dropping: studs from the cup, plus something for being too fast
	meets: boolean, -- it came near a moving obstacle
	banks: number, -- how often it bounced off something
	events: { BallSim.Event },
}

export type Idea = {
	heading: number,
	power: number,
	outcome: number,
	stop: Vector3,
	near: number,
	meets: boolean,
	banks: number,
	left: number, -- strokes that will probably still be needed after this shot
	beside: number, -- the same for shots that start a little to the left and right of it
	checked: boolean, -- `beside` was tried out; before that it is a cautious guess
	effort: number, -- how hard somebody had to think to find it
}

export type Note = {
	start: Ball,
	tick: number,
	ideas: { Idea }, -- best first
	effort: number, -- how thoroughly this spot has been worked out
	work: Thought.Thought?,
}

export type Caddie = {
	world: World,
	still: World, -- the same hole without its moving obstacles
	route: Route.Route,
	cup: Vector3, -- centre of a ball that sits on top of the cup
	cell: number,
	learned: { { number } },
	notes: { [number]: Note },
}

type Pause = () -> ()

local Caddie = {
	SUNK = 0,
	RESTED = 1,
	LOST = 2,
}

local SUNK, RESTED, LOST = Caddie.SUNK, Caddie.RESTED, Caddie.LOST

local RADIUS = PhysicsConfig.BALL_RADIUS
local RATE = PhysicsConfig.TICK_RATE
local UP = Vector3.yAxis
-- Putts are aimed to arrive with this speed: fast enough to hold the line, slow enough to drop.
local CUP_PACE = 12
-- Speed above which the cup starts to refuse the ball, and what every stud/s beyond is worth in studs.
local FAST = 25
local FAST_COST = 0.04
-- Bots on the same spot share a note; this is how large a spot is.
local SPOT = 0.3
local BESIDE = math.rad(1.5)
local LOOK_AHEAD = 60
-- A cannon that feeds itself would keep a shot going for ever.
local LONGEST = PhysicsConfig.MAX_SHOT_TICKS * 2

local magnitude = vector.magnitude

local turf = Surfaces.byName.Turf

function Caddie.direction(heading: number): Vector3
	return Vector3.new(math.sin(heading), 0, -math.cos(heading))
end

function Caddie.heading(from: Vector3, to: Vector3): number
	return math.atan2(to.X - from.X, from.Z - to.Z)
end

-- `cell` is the size of a spot in studs; the solver uses larger ones because it plays hundreds of rounds.
function Caddie.new(world: World, hole: HoleFile, cell: number?): Caddie
	local still = table.clone(world)
	still.movers = {}
	return {
		world = world,
		still = still,
		route = Route.new(world, hole.path),
		cup = world.cupPos + world.cupUp * RADIUS,
		cell = cell or SPOT,
		learned = if hole.solver then hole.solver.lines or {} else {},
		notes = {},
	}
end

-- Values are weak as well: a caddie holds its world, so it would otherwise keep itself alive for ever.
local shared: { [World]: Caddie } = setmetatable({}, { __mode = "kv" }) :: any

-- The caddie everybody on this hole shares. It lives as long as somebody uses it.
function Caddie.of(world: World, hole: HoleFile): Caddie
	local caddie = shared[world]
	if not caddie then
		caddie = Caddie.new(world, hole)
		shared[world] = caddie
	end
	return caddie
end

function Caddie.newTrial(): Trial
	return {
		ball = BallSim.newBall(Vector3.zero),
		outcome = RESTED,
		ticks = 0,
		near = 0,
		meets = false,
		banks = 0,
		events = {},
	}
end

-- Plays one shot to its end: until the ball may be hit again, has dropped or is lost.
function Caddie.try(
	caddie: Caddie,
	trial: Trial,
	start: Ball,
	heading: number,
	power: number,
	world: World,
	tick: number,
	pause: Pause?
)
	local ball, events = trial.ball, trial.events
	table.clear(events)
	BallSim.assign(ball, start)
	BallSim.strike(ball, Caddie.direction(heading), power)

	local cup, movers = caddie.cup, caddie.world.movers
	local near, meets = math.huge, false
	local now, last = tick, tick + LONGEST
	repeat
		BallSim.step(world, ball, now, events)
		now += 1
		local pos = ball.pos
		local gap = magnitude(pos - cup)
		if gap < near then
			near = math.min(near, gap + math.max(magnitude(ball.vel) - FAST, 0) * FAST_COST)
		end
		if not meets then
			for _, mover in movers do
				if magnitude(pos - mover.sweepCenter) < mover.sweepRadius + 1 then
					meets = true
				end
			end
		end
		if pause and now % 8 == 0 then
			pause()
		end
	until ball.ready or ball.state == BallSim.SUNK or ball.state == BallSim.HAZARD or now > last

	local banks = 0
	for _, event in events do
		if event.kind == "Bounce" or event.kind == "Kick" then
			banks += 1
		end
	end
	trial.outcome = if ball.state == BallSim.SUNK then SUNK elseif ball.ready then RESTED else LOST
	trial.ticks = now - tick
	trial.near = near
	trial.meets = meets
	trial.banks = banks
end

-- A quick guess at how many strokes an average player needs from here.
function Caddie.guess(caddie: Caddie, pos: Vector3): number
	if Sight.clear(caddie.world, pos, caddie.cup) then
		return 1 + math.min(magnitude(pos - caddie.cup) / 140, 0.9)
	end
	return 2 + math.min(Route.remaining(caddie.route, pos) / 100, 4)
end

-- Strokes that will probably still be needed after this shot from `from`.
function Caddie.left(caddie: Caddie, trial: Trial, from: Vector3): number
	if trial.outcome == SUNK then
		return 0
	elseif trial.outcome == LOST then
		return Caddie.guess(caddie, from) + 0.5
	end
	return Caddie.guess(caddie, trial.ball.pos)
end

--[[
	Starts from a shot that comes close and turns the two knobs, direction and power, until the ball drops or the tries
	are used up. Returns the best shot and how close it came (0 = it drops).
]]
function Caddie.hone(
	caddie: Caddie,
	trial: Trial,
	start: Ball,
	heading: number,
	power: number,
	world: World,
	tick: number,
	tries: number,
	pause: Pause?
): (number, number, number)
	Caddie.try(caddie, trial, start, heading, power, world, tick, pause)
	local best = if trial.outcome == SUNK then 0 else trial.near
	local turn, push = math.rad(2.4), 0.12
	local lastKnob = 1
	while best > 0 and tries > 0 and turn > math.rad(0.05) do
		local better = false
		-- The knob that helped last time goes first.
		for i = 0, 3 do
			local knob = (lastKnob + i - 1) % 4 + 1
			local h = heading + (if knob == 1 then turn elseif knob == 2 then -turn else 0)
			local p = power * (1 + (if knob == 3 then push elseif knob == 4 then -push else 0))
			Caddie.try(caddie, trial, start, h, math.min(p, 1), world, tick, pause)
			tries -= 1
			local near = if trial.outcome == SUNK then 0 else trial.near
			if near < best then
				best, heading, power, lastKnob, better = near, h, math.min(p, 1), knob, true
				break
			elseif tries <= 0 then
				break
			end
		end
		if not better then
			turn, push = turn * 0.45, push * 0.45
		end
	end
	return heading, power, best
end

-- Launch speed that carries a ball this far over level turf and leaves it with `pace`.
local function levelSpeed(distance: number, pace: number): number
	local steps = 16
	local length = distance / steps
	local speed = pace
	for _ = 1, steps do
		speed = math.sqrt(speed * speed + 2 * length * (turf.roll + turf.drag * speed))
	end
	return speed
end

-- The farthest point of the way that is in plain sight, in studs from here; 0 when there is none.
function Caddie.seen(caddie: Caddie, pos: Vector3, along: number): number
	local route = caddie.route
	for ahead = math.min(LOOK_AHEAD, route.length - along), 3, -4 do
		if Sight.clear(caddie.world, pos, Route.point(route, along + ahead) + UP * RADIUS) then
			return ahead
		end
	end
	return 0
end

-- What it takes to work out a spot.
type Search = {
	caddie: Caddie,
	note: Note,
	trial: Trial,
	effort: number,
	pause: Pause,
	from: Vector3,
	here: number, -- strokes needed from the spot itself
}

local function consider(search: Search, heading: number, power: number, world: World, tick: number): Idea
	local caddie, trial = search.caddie, search.trial
	Caddie.try(caddie, trial, search.note.start, heading, power, world, tick, search.pause)
	local left = Caddie.left(caddie, trial, search.from)
	local idea: Idea = {
		heading = heading,
		power = power,
		outcome = trial.outcome,
		stop = trial.ball.pos,
		near = trial.near,
		meets = trial.meets,
		banks = trial.banks,
		left = left,
		beside = left + (if trial.outcome == SUNK then 0.8 else 0.4),
		checked = false,
		effort = search.effort,
	}
	table.insert(search.note.ideas, idea)
	return idea
end

local function honed(search: Search, idea: Idea, tries: number): Idea
	local caddie, note = search.caddie, search.note
	local heading, power = Caddie.hone(
		caddie,
		search.trial,
		note.start,
		idea.heading,
		idea.power,
		caddie.still,
		note.tick,
		tries,
		search.pause
	)
	return consider(search, heading, power, caddie.still, note.tick)
end

local function sortIdeas(ideas: { Idea })
	table.sort(ideas, function(a: Idea, b: Idea)
		local scoreA, scoreB = a.left + a.beside, b.left + b.beside
		if scoreA ~= scoreB then
			return scoreA < scoreB
		end
		return a.heading < b.heading
	end)
end

-- What happens to somebody who does not hit it quite straight? Only worth asking for the best ideas.
local function checkBeside(search: Search, count: number)
	local caddie, note, trial = search.caddie, search.note, search.trial
	sortIdeas(note.ideas)
	for i = 1, math.min(count, #note.ideas) do
		local idea = note.ideas[i]
		if not idea.checked then
			local sum = 0
			for side = -1, 1, 2 do
				local heading = idea.heading + side * BESIDE
				Caddie.try(
					caddie,
					trial,
					note.start,
					heading,
					idea.power,
					caddie.still,
					note.tick,
					search.pause
				)
				sum += Caddie.left(caddie, trial, search.from)
			end
			idea.beside, idea.checked = sum / 2, true
		end
	end
	sortIdeas(note.ideas)
end

local function bestLeft(ideas: { Idea }): number
	local best = math.huge
	for _, idea in ideas do
		best = math.min(best, idea.left)
	end
	return best
end

-- Straight at the cup. True when that works.
local function tryPutt(search: Search): boolean
	local caddie = search.caddie
	if not Sight.clear(caddie.world, search.from, caddie.cup) then
		return false
	end
	local speed = Sight.speedFor(caddie.world, search.from, caddie.cup, CUP_PACE)
	local heading = Caddie.heading(search.from, caddie.cup)
	local idea = consider(search, heading, Sight.powerFor(speed), caddie.still, search.note.tick)
	if idea.outcome ~= SUNK then
		idea = honed(search, idea, 10)
	end
	return idea.outcome == SUNK
end

--[[
	A look around, as a casual player does it: straight at the cup if there is a line, else along the way, a little
	round the corner, and a few banks to both sides.
]]
local function lookAround(search: Search)
	local caddie, note = search.caddie, search.note
	local route, still, tick, from = caddie.route, caddie.still, note.tick, search.from

	if magnitude(from - caddie.world.data.tee) < 1 then
		for _, line in caddie.learned do
			consider(search, math.rad(line[1]), line[2], still, tick)
		end
	end
	if tryPutt(search) then
		checkBeside(search, 1)
		return
	end

	local along = Route.locate(route, from)
	local toGo = route.length - along
	local seen = Caddie.seen(caddie, from, along)
	local main = Caddie.heading(from, Route.point(route, along + math.max(seen, 8)))
	if seen > 0 then
		local target = Route.point(route, along + seen) + UP * RADIUS
		for _, pace in { 2, 18, 45 } do
			consider(
				search,
				main,
				Sight.powerFor(Sight.speedFor(caddie.world, from, target, pace)),
				still,
				tick
			)
		end
	end
	for _, extra in { 8, 18 } do
		local heading = Caddie.heading(from, Route.point(route, along + seen + extra))
		for _, pace in { 8, 40 } do
			consider(search, heading, Sight.powerFor(levelSpeed(seen + extra, pace)), still, tick)
		end
	end
	local soft = Sight.powerFor(levelSpeed(math.min(toGo, 90) * 1.1 + 4, 8))
	local hard = math.min(1, soft * 1.5)
	for _, turn in { 9, 18, 30, 45, 65 } do
		for side = -1, 1, 2 do
			local heading = main + side * math.rad(turn)
			consider(search, heading, soft, still, tick)
			consider(search, heading, hard, still, tick)
		end
	end

	if bestLeft(note.ideas) > search.here - 0.25 then
		-- Nothing leads on. Perhaps the ball lies in a corner and has to go back first ...
		for i = 0, 15 do
			consider(search, main + i * math.pi / 8, 0.25, still, tick)
			consider(search, main + (i + 0.5) * math.pi / 8, 0.6, still, tick)
		end
	end
	if bestLeft(note.ideas) > search.here - 0.25 and #caddie.world.movers > 0 then
		-- ... or it needs a raft or a lift: try the way itself at different moments.
		for moment = 0, 7 do
			local at = tick + moment * RATE * 3 // 4
			for _, power in { soft, hard } do
				consider(search, main, power, caddie.world, at).meets = true
			end
		end
	end
	checkBeside(search, 3)
end

--[[
	A thorough search, as a player does it who knows the course: many directions, the closest ones improved until they
	drop, and for shots that do not drop a look at what the next one would be.
]]
local function searchHard(search: Search)
	local caddie, note = search.caddie, search.note
	local first = note.ideas[1]
	if first and first.outcome == SUNK and first.beside < 1 then
		return
	end
	local route, still, tick, from = caddie.route, caddie.still, note.tick, search.from
	local along = Route.locate(route, from)
	local seen = Caddie.seen(caddie, from, along)
	local main = Caddie.heading(from, Route.point(route, along + math.max(seen, 8)))
	local soft = levelSpeed(math.min(route.length - along, 90) * 1.1 + 4, 8)
	for turn = -96, 96, 6 do
		for _, strength in { 0.75, 1.1, 1.6 } do
			consider(search, main + math.rad(turn), Sight.powerFor(soft * strength), still, tick)
		end
	end

	-- Improve the three closest calls that start in different directions.
	table.sort(note.ideas, function(a: Idea, b: Idea)
		return if a.near ~= b.near then a.near < b.near else a.heading < b.heading
	end)
	local tried: { number } = {}
	for _, idea in table.clone(note.ideas) do
		local fresh = idea.outcome ~= SUNK and idea.near < 8
		for _, heading in tried do
			fresh = fresh and math.abs(heading - idea.heading) > math.rad(4)
		end
		if fresh then
			table.insert(tried, idea.heading)
			honed(search, idea, 14)
			if #tried == 3 then
				break
			end
		end
	end
	sortIdeas(note.ideas)

	-- One shot ahead: does a straight putt from there really drop?
	for i = 1, math.min(3, #note.ideas) do
		local idea = note.ideas[i]
		if idea.outcome == RESTED and idea.left < 2 then
			local ball = BallSim.newBall(idea.stop)
			local heading = Caddie.heading(idea.stop, caddie.cup)
			local speed = Sight.speedFor(caddie.world, idea.stop, caddie.cup, CUP_PACE)
			local trial = search.trial
			Caddie.try(caddie, trial, ball, heading, Sight.powerFor(speed), still, tick, search.pause)
			if trial.outcome ~= SUNK then
				idea.left += 0.5
				idea.beside += 0.5
			end
		end
	end
	checkBeside(search, 4)
end

local stages: { (Search) -> () } = { lookAround, searchHard }

-- The note for the spot where this ball lies.
function Caddie.note(caddie: Caddie, ball: Ball, tick: number): Note
	local cell, pos = caddie.cell, ball.pos
	local key = ((pos.X // cell + 8192) * 16384 + pos.Z // cell + 8192) * 1024 + pos.Y // 1 + 512
	local known = caddie.notes[key]
	if known then
		return known
	end
	local note: Note = { start = BallSim.copy(ball), tick = tick, ideas = {}, effort = 0, work = nil }
	caddie.notes[key] = note
	return note
end

-- Works on a note until it has been worked out this thoroughly (1 or 2) or os.clock() reaches the deadline.
function Caddie.study(caddie: Caddie, note: Note, effort: number, deadline: number): boolean
	while note.effort < effort do
		local stage = note.effort + 1
		local work: Thought.Thought = note.work
			or Thought.new(function(pause)
				stages[stage]({
					caddie = caddie,
					note = note,
					trial = Caddie.newTrial(),
					effort = stage,
					pause = pause,
					from = note.start.pos,
					here = Caddie.guess(caddie, note.start.pos),
				})
			end)
		note.work = work
		if not Thought.continue(work, deadline) then
			return false
		end
		note.work = nil
		note.effort += 1
	end
	return true
end

return Caddie
