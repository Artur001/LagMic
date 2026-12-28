--[[
	How often can a ball get past a moving obstacle? Rolls balls along the lane towards it, starting at every moment of
	its cycle.
]]

local BallSim = shared("Physics/BallSim")
local Caddie = shared("Bot/Caddie")
local PhysicsConfig = shared("Physics/PhysicsConfig")
local Route = shared("Bot/Route")
local Sight = shared("Bot/Sight")

local RATE = PhysicsConfig.TICK_RATE
local RADIUS = PhysicsConfig.BALL_RADIUS
local KINDS = { "Spin", "Swing", "Slide", "Flow" }
-- Balls start this far in front of the obstacle.
local RUN_UP = 8
local SIDES = { 0, -1.6, 1.6 }
local PACES = { 14, 34 }
-- A ball that has not got past after this long is stuck behind it.
local PATIENCE = 6 * RATE

local Obstacles = {}

local function getsPast(hole, world, shot, tick, goal)
	local ball = BallSim.newBall(shot.from)
	BallSim.strike(ball, Caddie.direction(shot.heading), shot.power)
	for now = tick, tick + PATIENCE do
		BallSim.step(world, ball, now)
		if ball.state == BallSim.SUNK then
			return true
		elseif ball.state == BallSim.HAZARD or ball.state == BallSim.REST then
			return ball.state == BallSim.REST and Route.locate(hole.route, ball.pos) >= goal
		elseif now % 4 == 0 and ball.airTicks < 4 and Route.locate(hole.route, ball.pos) >= goal then
			return true
		end
	end
	return false
end

-- The part of the way that lies within the obstacle's reach, in studs from the tee; nil when it stays off the lane.
local function stretch(hole, mover)
	local first, last
	for along = 0, hole.route.length, 0.5 do
		local point = Route.point(hole.route, along) + Vector3.yAxis * RADIUS
		if (point - mover.sweepCenter).Magnitude < mover.sweepRadius + RADIUS then
			first, last = first or along, along
		end
	end
	return first, last
end

--[[
	Returns one entry per obstacle: { kind, pos, period, onLane, passable (share of the time in which there is a way
	past), untimed (share of shots that get past without waiting for a gap), closed (longest time without a way, in
	seconds), needed (nobody gets past without it: a raft or a lift) }.
]]
function Obstacles.measure(hole, quick)
	local result = {}
	for index, mover in hole.world.movers do
		if #mover.colliders == 0 then
			continue
		end
		local entry = {
			mover = index,
			kind = KINDS[mover.data.kind],
			pos = mover.sweepCenter,
			period = math.abs(mover.data.period),
			onLane = false,
		}
		table.insert(result, entry)
		local first, last = stretch(hole, mover)
		if not first then
			continue
		end
		entry.onLane = true
		local start = math.max(first - RUN_UP, 0)
		local goal = math.min(last + 1.5, hole.route.length - 0.5)
		local from, to = Route.point(hole.route, start), Route.point(hole.route, goal)
		local heading = Caddie.heading(from, to)
		local right = Caddie.direction(heading + math.pi / 2)

		local all, plain = {}, {}
		for _, side in SIDES do
			local spot = from + right * side
			local floor = Sight.floor(hole.world, spot.X, spot.Y + 1, spot.Z)
			local ballAt = Vector3.new(spot.X, (floor or spot.Y) + RADIUS, spot.Z)
			local middle = from + Vector3.yAxis * RADIUS
			if floor and (side == 0 or Sight.clear(hole.world, middle, ballAt)) then
				for _, pace in PACES do
					local target = to + right * side
					local power = Sight.powerFor(Sight.speedFor(hole.world, ballAt, target, pace))
					local shot = { from = ballAt, heading = heading, power = power }
					table.insert(all, shot)
					if getsPast(hole, hole.still, shot, 0, goal) then
						table.insert(plain, shot)
					end
				end
			end
		end
		-- Shots that fail without the obstacle as well say nothing about it, unless all of them do.
		entry.needed = #plain == 0
		local shots = if entry.needed then all else plain

		local moments = if quick then 20 else 40
		local open, passed, run, longest = {}, 0, 0, 0
		for i = 1, moments do
			local tick = math.floor(entry.period * RATE * (i - 1) / moments)
			for _, shot in shots do
				if getsPast(hole, hole.world, shot, tick, goal) then
					passed += 1
					open[i] = true
				end
			end
		end
		local openCount = 0
		for i = 1, 2 * moments do
			if open[(i - 1) % moments + 1] then
				openCount += 1
				run = 0
			else
				run += 1
				longest = math.max(longest, run)
			end
		end
		entry.passable = openCount / (2 * moments)
		entry.untimed = passed / math.max(#shots * moments, 1)
		entry.closed = math.min(longest, moments) / moments * entry.period
	end
	return result
end

return Obstacles
