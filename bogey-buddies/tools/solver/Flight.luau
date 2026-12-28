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
-- Whatever a ball touched this many ticks before it left the ground for good has thrown it off.
local CAUSE_TICKS = 14
-- Rolling this long counts as having been somewhere; a ball that only bounces off a rail's top has not.
local ROLL_TICKS = 6

local Flight = {
	SUNK = "sunk",
	RESTED = "rested",
	LOST = "lost",
}

--[[
	A watch keeps what is reused from shot to shot, and `seen`: the cells (1 stud, two studs high) in which a ball has
	rolled so far. `world` can be the hole without its obstacles.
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
	return ((pos.X // 1 + 512) * 1024 + pos.Z // 1 + 512) * 256 + pos.Y // 2 + 128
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
		near = math.huge, -- closest it came to dropping, in studs, a little more for being too fast
		last = ball.pos, -- where it touched the ground for the last time ...
		leaving = ball.vel, -- ... and which way it went from there
		mover = nil, -- the obstacle that touched it last before that
		through = nil, -- { pos, vel, normal } where it slipped through a surface
		tooLong = false, -- the shot limit stopped it
		losses = 0,
	}
	local lastTick, moverTick, rolled = tick, -math.huge, 0
	local crossed, crossedAt, crossedPos, crossedVel = nil, 0, nil, nil
	local now, stop = tick, tick + ticks
	repeat
		local from, wasTicks, wasState = ball.pos, ball.shotTicks, ball.state
		BallSim.step(world, ball, now, events)
		now += 1
		local pos, state = ball.pos, ball.state
		if trace then
			table.insert(trace, pos)
		end

		local gap = magnitude(pos - cup)
		if gap < flight.near then
			flight.near = math.min(flight.near, gap + math.max(magnitude(ball.vel) - 25, 0) * 0.04)
		end
		if state == MOVING and ball.airTicks == 0 then
			flight.last, flight.leaving, lastTick = pos, ball.vel, now
			rolled += 1
			if rolled > ROLL_TICKS then
				seen[((pos.X // 1 + 512) * 1024 + pos.Z // 1 + 512) * 256 + pos.Y // 2 + 128] = true
			end
		else
			rolled = 0
		end
		for _, mover in movers do
			if mover.near and state == MOVING then
				for _, collider in mover.colliders do
					if BallSim.probe(collider, pos, ball.radius) < ball.radius + 0.02 then
						flight.mover, moverTick = mover.index, now
					end
				end
			end
		end

		if crossed then
			if now - crossedAt >= CONFIRM_TICKS or state == HAZARD then
				if dot(pos - crossed.a, crossed.normal) < -0.3 then
					flight.through = flight.through
						or { pos = crossedPos, vel = crossedVel, normal = crossed.normal }
				end
				crossed = nil
			end
		elseif state == MOVING and pos ~= from and magnitude(pos - from) < PORTAL_JUMP then
			local face = crossedFace(world, from, pos)
			if face then
				-- A ball that drops into the cup passes the floor there.
				local rel = pos - cupPos
				if magnitude(rel - cupUp * dot(rel, cupUp)) > cupRadius then
					crossed, crossedAt, crossedPos, crossedVel = face, now, pos, ball.vel
				end
			end
		end
		if wasState == MOVING and wasTicks >= SHOT_LIMIT - 1 and state ~= MOVING then
			flight.tooLong = true
		end
		if state == HAZARD and wasState ~= HAZARD then
			flight.losses += 1
		end
		local over = if lies then false else ball.ready or state == HAZARD
	until over or state == SUNK or now >= stop

	flight.ticks = now - tick
	if moverTick < lastTick - CAUSE_TICKS then
		flight.mover = nil
	end
	local kicks, banks = 0, 0
	for _, event in events do
		local kind = event.kind
		if kind == "Kick" then
			kicks += 1
			banks += 1
			flight.kicked = event.tick >= lastTick - CAUSE_TICKS
		elseif kind == "Bounce" then
			banks += 1
		elseif kind == "LipOut" then
			flight.lipped = event.tick >= lastTick - CAUSE_TICKS
		elseif kind == "Splash" or kind == "Out" then
			flight.lostTo = kind
		end
	end
	flight.kicks, flight.banks = kicks, banks
	flight.air = now - lastTick -- ticks since it last touched the ground
	flight.ball = table.clone(ball)
	flight.outcome = if ball.state == SUNK
		then Flight.SUNK
		elseif ball.state == REST or ball.ready then Flight.RESTED
		else Flight.LOST
	flight.endless = flight.outcome == Flight.LOST and ball.state ~= HAZARD
	return flight
end

--[[
	Hits a ball that lies like `start` (which is left untouched) and follows it to the end of the shot. A `trace` table
	receives its position after every tick.
]]
function Flight.play(watch, start, heading, power, tick, trace)
	table.clear(watch.events)
	BallSim.assign(watch.ball, start)
	BallSim.strike(watch.ball, Caddie.direction(heading), power)
	watch.shots += 1
	local flight = follow(watch, tick, ENDLESS, false, trace)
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
