--!native
--!optimize 2
--[[
	Follows one ball and watches everything a course designer needs to know about it: how the shot ended, where a lost
	ball left the ground and why, whether it slipped through a wall or a floor, and which floor it rolled over.
]]

local BallSim = shared("Physics/BallSim")
local Caddie = shared("Bot/Caddie")
local PhysicsConfig = shared("Physics/PhysicsConfig")
local World = shared("Physics/World")

local dot, magnitude = vector.dot, vector.magnitude

local REST, MOVING, HAZARD, SUNK = BallSim.REST, BallSim.MOVING, BallSim.HAZARD, BallSim.SUNK
local SHOT_LIMIT = PhysicsConfig.MAX_SHOT_TICKS
-- Cannons start the game's own clock again, so a cannon that feeds itself needs a limit of our own.
local ENDLESS = SHOT_LIMIT * 3
-- A ball that jumps further than this in one tick went through a portal.
local PORTAL_JUMP = 2.5
-- A ball that is still behind a wall this many ticks after it crossed it will not be pushed back any more.
local CONFIRM_TICKS = 10
-- Whatever happened to a ball this many ticks before it stopped rolling has thrown it off the ground.
local CAUSE_TICKS = 14
local CAUSES = { Kick = "bumper", LipOut = "rim", CannonFire = "cannon" }
-- Rolling this long counts as having been somewhere; a ball that only bounces off a rail's top has not.
local ROLL_TICKS = 6

local Flight = {
	SUNK = "sunk",
	RESTED = "rested",
	LOST = "lost",
}

--[[
	A watch keeps what is reused from shot to shot, and `seen`: the cells (1 stud) in which a ball has rolled so far.
	`world` can be the hole without its obstacles.
]]
function Flight.newWatch(hole, world)
	return {
		hole = hole,
		world = world or hole.world,
		ball = BallSim.newBall(Vector3.zero),
		events = {},
		seen = {},
		shots = 0,
	}
end

function Flight.cell(pos)
	return ((pos.X // 1 + 512) * 1024 + pos.Z // 1 + 512) * 256 + pos.Y // 1 + 128
end

-- Has a ball rolled here? Heights that are a hair off must not matter.
function Flight.visited(watch, pos)
	local little = Vector3.new(0, 0.3, 0)
	return watch.seen[Flight.cell(pos - little)] or watch.seen[Flight.cell(pos + little)] or false
end

-- The face whose front the ball's centre went through on its way from one point to the other.
local function crossedFace(world, from, to)
	for _, face in World.nearbyFaces(world, to.X, to.Z) or {} do
		local after = dot(to - face.a, face.normal)
		if after < 0 and after > -PORTAL_JUMP then
			local before = dot(from - face.a, face.normal)
			if before >= 0 then
				local at = from + (to - from) * (before / (before - after)) - face.a
				if
					dot(at, face.outAB) <= 0.01
					and dot(at, face.outBC) <= face.reachBC + 0.01
					and dot(at, face.outCA) <= 0.01
				then
					return face
				end
			end
		end
	end
	return nil
end

-- Moves watch.ball on until it may be hit again, has dropped or is lost; a ball that `lies` until the time is up.
local function follow(watch, tick, ticks, lies, trace)
	local world, ball, events, seen = watch.world, watch.ball, watch.events, watch.seen
	local cupPos, cupUp, cupRadius = world.cupPos, world.cupUp, world.cupRadius + 0.05
	local cup, movers = watch.hole.caddie.cup, world.movers
	local flight = {
		near = 0, -- closest it came to dropping, in studs, a little more for being too fast
		last = ball.pos, -- where it touched the ground for the last time
		cause = nil, -- what threw it off the ground: "rim" (of the cup), "bumper", "cannon" or "obstacle"
		through = nil, -- { pos, vel, normal } where it slipped through a surface
		tooLong = false, -- the shot limit stopped it ...
		hanging = false, -- ... although it hardly moved
		losses = 0,
		quiet = 0, -- longest time in which it could be hit, in ticks
	}
	local near, quiet, last = math.huge, 0, ball.pos
	-- When it touched the ground last, when it rolled properly last, and when an obstacle touched it last.
	local lastTick, rollTick, moverTick = tick, tick, -math.huge
	local rolled, ready = 0, 0
	local crossed, crossedAt, crossedPos, crossedVel = nil, 0, nil, nil
	local from, state = ball.pos, ball.state
	local now, stop = tick, tick + ticks
	repeat
		local wasTicks, wasState = ball.shotTicks, state
		BallSim.step(world, ball, now, events)
		now += 1
		local pos, vel = ball.pos, ball.vel
		state = ball.state
		if trace then
			table.insert(trace, pos)
		end

		if state == MOVING then
			local gap = magnitude(pos - cup)
			if gap < near then
				near = math.min(near, gap + math.max(magnitude(vel) - 25, 0) * 0.04)
			end
			if ball.airTicks == 0 then
				last, lastTick = pos, now
				rolled += 1
				if rolled > ROLL_TICKS then
					rollTick = now
					seen[((pos.X // 1 + 512) * 1024 + pos.Z // 1 + 512) * 256 + pos.Y // 1 + 128] = true
				end
			else
				rolled = 0
			end
			for _, mover in movers do
				if mover.near then
					for _, collider in mover.colliders do
						if BallSim.probe(collider, pos, ball.radius) < ball.radius + 0.02 then
							moverTick = now
						end
					end
				end
			end
			if not crossed and magnitude(pos - from) < PORTAL_JUMP then
				local face = crossedFace(world, from, pos)
				if face then
					-- A ball that drops into the cup passes the floor there.
					local rel = pos - cupPos
					if magnitude(rel - cupUp * dot(rel, cupUp)) > cupRadius then
						crossed, crossedAt, crossedPos, crossedVel = face, now, pos, vel
					end
				end
			end
		else
			if state == HAZARD and wasState ~= HAZARD then
				flight.losses += 1
			end
			if wasState == MOVING and wasTicks >= SHOT_LIMIT - 1 then
				flight.tooLong = true
				flight.hanging = magnitude(pos - from) < 0.02
			end
		end
		if crossed and (now - crossedAt >= CONFIRM_TICKS or state == HAZARD) then
			if dot(pos - crossed.a, crossed.normal) < -0.3 then
				flight.through = flight.through
					or { pos = crossedPos, vel = crossedVel, normal = crossed.normal }
			end
			crossed = nil
		end
		if ball.ready then
			ready += 1
			quiet = math.max(quiet, ready)
		else
			ready = 0
		end
		from = pos
		local over = if lies then false else ball.ready or state == HAZARD
	until over or state == SUNK or now >= stop

	flight.near = if state == SUNK then 0 else near
	flight.last, flight.quiet = last, quiet
	flight.ticks = now - tick
	flight.air = now - lastTick -- ticks since it last touched the ground
	local kicks, banks = 0, 0
	local causeTick = rollTick - CAUSE_TICKS
	for _, event in events do
		local kind = event.kind
		if kind == "Kick" then
			kicks += 1
		end
		if kind == "Kick" or kind == "Bounce" then
			banks += 1
		end
		if CAUSES[kind] and event.tick >= causeTick then
			flight.cause, causeTick = CAUSES[kind], event.tick
		end
	end
	if moverTick >= causeTick then
		flight.cause = "obstacle"
	end
	flight.kicks, flight.banks = kicks, banks
	flight.ball = table.clone(ball)
	flight.outcome = if state == SUNK
		then Flight.SUNK
		elseif state == REST or ball.ready then Flight.RESTED
		else Flight.LOST
	flight.endless = flight.outcome == Flight.LOST and state ~= HAZARD
	return flight
end

--[[
	Hits a ball that lies like `start` (which is left untouched) and follows it to the end of the shot, or for this many
	ticks. A `trace` table receives its position after every tick.
]]
function Flight.play(watch, start, heading, power, tick, ticks, trace)
	table.clear(watch.events)
	BallSim.assign(watch.ball, start)
	BallSim.strike(watch.ball, Caddie.direction(heading), power)
	watch.shots += 1
	local flight = follow(watch, tick, ticks or ENDLESS, false, trace)
	flight.heading, flight.power, flight.tick = heading, power, tick
	return flight
end

-- Leaves a ball alone for a while, whatever happens to it: `losses` says how often it was lost, `endless` means nothing.
function Flight.lie(watch, start, tick, ticks)
	table.clear(watch.events)
	BallSim.assign(watch.ball, start)
	return follow(watch, tick, ticks, true)
end

-- Ticks until an obstacle touches a ball that lies here; math.huge when none ever does.
function Flight.undisturbed(hole, ball, tick)
	local cycle = 0
	for _, mover in hole.world.movers do
		if magnitude(ball.pos - mover.sweepCenter) < mover.sweepRadius + ball.radius then
			cycle = math.max(cycle, math.abs(mover.data.period))
		end
	end
	local probe = table.clone(ball)
	for passed = 0, math.ceil(cycle * PhysicsConfig.TICK_RATE) do
		if cycle > 0 then
			BallSim.step(hole.world, probe, tick + passed)
		end
		if not probe.ready then
			return passed
		end
	end
	return math.huge
end

return Flight
