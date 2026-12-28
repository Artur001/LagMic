--!native
--!strict
--[[
	What a player sees from behind the ball: is there floor all the way to a point and nothing in between, and how hard
	must a ball be hit to get there?

	This looks at the shapes only and is much cheaper than simulating a shot. Moving obstacles are not seen.
]]

local BallSim = require(script.Parent.Parent.Physics.BallSim)
local PhysicsConfig = require(script.Parent.Parent.Physics.PhysicsConfig)
local Surfaces = require(script.Parent.Parent.Physics.Surfaces)
local World = require(script.Parent.Parent.Physics.World)

type World = World.World

local RADIUS = PhysicsConfig.BALL_RADIUS
local FLOOR_Y = PhysicsConfig.GROUND_NORMAL_Y
local CUP_PLATE = PhysicsConfig.CUP_PLATE_RADIUS
local STEP = 0.8
-- How far the floor may rise or fall within one step before it counts as a wall or a drop.
local CLIMB = 1
-- A wall this close to the ball's centre is in the way. A little less than the radius, so that a ball lying against a rail
-- can still look along it.
local SQUEEZE = 0.42

local dot, magnitude = vector.dot, vector.magnitude

local Sight = {}

-- Height of the highest floor under (x, z) that is not above `top`, and its surface; nil where there is none.
function Sight.floor(world: World, x: number, top: number, z: number): (number?, number)
	local cup = world.cupPos
	local fromCup = Vector3.new(x - cup.X, 0, z - cup.Z)
	if cup.Y <= top and cup.Y > top - 2 * CLIMB - 1 and dot(fromCup, fromCup) < CUP_PLATE * CUP_PLATE then
		return cup.Y, 1
	end
	local best, surface = -math.huge, 1
	for _, face in World.nearbyFaces(world, x, z) or {} do
		local normal = face.normal
		if normal.Y > FLOOR_Y then
			local a = face.a
			local height = a.Y - ((x - a.X) * normal.X + (z - a.Z) * normal.Z) / normal.Y
			if height > best and height <= top then
				local rel = Vector3.new(x, height, z) - a
				if
					dot(rel, face.outAB) < 0.02
					and dot(rel, face.outBC) < face.reachBC + 0.02
					and dot(rel, face.outCA) < 0.02
				then
					best, surface = height, face.surface
				end
			end
		end
	end
	return if best > -math.huge then best else nil, surface
end

-- Does a ball bump into something upright on this short step?
local function blocked(world: World, from: Vector3, to: Vector3): boolean
	for _, face in World.nearbyFaces(world, to.X, to.Z) or {} do
		local normal = face.normal
		if normal.Y <= FLOOR_Y then
			local before, after = dot(from - face.a, normal), dot(to - face.a, normal)
			if after < SQUEEZE and before >= SQUEEZE then
				local at = from + (to - from) * ((before - SQUEEZE) / (before - after)) - face.a
				if
					dot(at, face.outAB) < SQUEEZE
					and dot(at, face.outBC) < face.reachBC + SQUEEZE
					and dot(at, face.outCA) < SQUEEZE
				then
					return true
				end
			end
		end
	end
	for _, solid in World.nearby(world, to.X, to.Z) or {} do
		local distance, normal = BallSim.probe(solid, to, SQUEEZE)
		if distance < SQUEEZE and normal.Y <= FLOOR_Y then
			return true
		end
	end
	return false
end

-- Can a ball roll in a straight line from here to there? Both points are ball centres.
function Sight.clear(world: World, from: Vector3, to: Vector3): boolean
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local steps = math.max(math.ceil(magnitude(flat) / STEP), 1)
	local move = flat / steps
	local at, height = from, from.Y - RADIUS
	for _ = 1, steps do
		local x, z = at.X + move.X, at.Z + move.Z
		local floor = Sight.floor(world, x, height + CLIMB, z)
		if not floor or floor < height - CLIMB then
			return false
		end
		local nextAt = Vector3.new(x, floor + RADIUS, z)
		if blocked(world, at, nextAt) then
			return false
		end
		at, height = nextAt, floor
	end
	return math.abs(at.Y - to.Y) < 2
end

-- Launch speed for a ball that should still have `pace` studs/s when it arrives after rolling in a straight line. Knows
-- slopes and surfaces, and pretends the floor is level turf where there is none.
function Sight.speedFor(world: World, from: Vector3, to: Vector3, pace: number): number
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local distance = magnitude(flat)
	local steps = math.max(math.ceil(distance / 1.5), 1)
	local move = flat / steps
	local length = distance / steps

	-- Forwards for the floor, backwards for the speed.
	local heights, kinds = { from.Y - RADIUS }, { 1 }
	for i = 1, steps do
		local x, z = from.X + move.X * i, from.Z + move.Z * i
		local floor, surface = Sight.floor(world, x, heights[i] + CLIMB * 2, z)
		heights[i + 1] = floor or heights[i]
		kinds[i + 1] = surface
	end
	local speed = pace
	for i = steps, 1, -1 do
		local surface = Surfaces.get(kinds[i + 1])
		local friction = surface.roll + surface.drag * speed
		local climb = heights[i + 1] - heights[i]
		speed = math.sqrt(math.max(speed * speed + 2 * (friction * length + world.gravity * climb), 0))
	end
	return speed
end

-- The power that launches the ball with this speed; the reverse of BallSim.launchSpeed.
function Sight.powerFor(speed: number): number
	local low, high = PhysicsConfig.SHOT_MIN_SPEED, PhysicsConfig.SHOT_MAX_SPEED
	return math.clamp((speed - low) / (high - low), 0, 1) ^ (1 / PhysicsConfig.SHOT_CURVE)
end

return Sight
