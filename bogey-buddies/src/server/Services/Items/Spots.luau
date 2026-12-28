--!strict
--[[
	Where item boxes float: one to three places along the best way to the cup, now and then a little beside it, so that
	fetching one is a small decision. Never on moving floors, on slopes that a ball cannot stop on, near the tee or the cup.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local BallSim = require(Shared.Physics.BallSim)
local PhysicsConfig = require(Shared.Physics.PhysicsConfig)
local World = require(Shared.Physics.World)

local FLAT = Vector3.new(1, 0, 1)
-- One box for every so many studs of the way.
local STUDS_PER_BOX, MOST = 40, 3
local FIRST_SHARE = 0.15 -- nothing in this first part of the way
local FROM_CUP, FROM_TEE = 9, 8
local BESIDE = 1.7
-- How a place is tried out: a ball is put down there and has to stay, more or less.
local TRY_TICKS, LANDING_TICKS, DRIFT = 45, 20, 1.2
local STEP = 1.5

local Spots = {}

-- The point after so many studs of the way, and the direction to the right of it.
local function along(path: { { number } }, distance: number): (Vector3, Vector3)
	for i = 1, #path - 1 do
		local a = Vector3.new(path[i][1], path[i][2], path[i][3])
		local b = Vector3.new(path[i + 1][1], path[i + 1][2], path[i + 1][3])
		local length = (b - a).Magnitude
		if distance <= length or i == #path - 1 then
			local way = (b - a) * FLAT
			local right = if way.Magnitude > 0.01 then way.Unit:Cross(Vector3.yAxis) else Vector3.xAxis
			return a:Lerp(b, math.clamp(distance / math.max(length, 0.01), 0, 1)), right
		end
		distance -= length
	end
	return Vector3.zero, Vector3.xAxis
end

local function lengthOf(path: { { number } }): number
	local length = 0
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		length += Vector3.new(b[1] - a[1], b[2] - a[2], b[3] - a[3]).Magnitude
	end
	return length
end

-- The floor below a place where a ball can lie, nil when it is no good.
function Spots.floorAt(world: World.World, place: Vector3): Vector3?
	for _, mover in world.movers do
		if (place - mover.sweepCenter).Magnitude < mover.sweepRadius + 1.5 then
			return nil
		end
	end
	local ball = BallSim.newBall(place + Vector3.new(0, PhysicsConfig.BALL_RADIUS + 0.3, 0))
	ball.state, ball.ready = BallSim.MOVING, false
	local floor: Vector3? = nil
	for tick = 1, TRY_TICKS do
		BallSim.step(world, ball, tick, nil)
		if ball.state ~= BallSim.MOVING and ball.state ~= BallSim.REST then
			return nil
		elseif ball.airTicks == 0 and not floor then
			floor = ball.pos - ball.groundNormal * ball.radius
		elseif not floor and tick > LANDING_TICKS then
			return nil
		end
	end
	if ball.riding or ((ball.pos - place) * FLAT).Magnitude > DRIFT then
		return nil
	end
	return floor
end

-- Points on the floor, in hole space. `random` returns numbers from 0 to 1.
function Spots.find(world: World.World, path: { { number } }, random: () -> number): { Vector3 }
	local tee, cup = world.data.tee, world.cupPos
	local length = lengthOf(path)
	local from, to = math.max(length * FIRST_SHARE, FROM_TEE), length - FROM_CUP
	if to <= from then
		return {}
	end
	local count = math.clamp(math.round(length / STUDS_PER_BOX), 1, MOST)
	local share = (to - from) / count
	local spots: { Vector3 } = {}

	local function good(distance: number, beside: number): boolean
		local point, right = along(path, distance)
		local place = point + right * beside
		if (place - tee).Magnitude < FROM_TEE or (place - cup).Magnitude < FROM_CUP then
			return false
		end
		local floor = Spots.floorAt(world, place)
		if floor then
			table.insert(spots, floor)
		end
		return floor ~= nil
	end

	for i = 1, count do
		local middle = from + (i - 0.5) * share
		local side = if random() < 0.5 then -BESIDE else BESIDE
		-- The middle of its stretch first, then further and further away from there.
		for step = 0, math.floor(share / 2 / STEP) * 2 do
			local shift = math.ceil(step / 2) * STEP * (if step % 2 == 0 then 1 else -1)
			local distance = middle + shift
			if good(distance, side) or good(distance, 0) then
				break
			end
		end
	end
	return spots
end

return Spots
