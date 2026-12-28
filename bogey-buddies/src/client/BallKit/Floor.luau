--!strict
--[[
	Where the lane is below a flying ball, for its shadow. Looks at the same shapes the ball simulation uses, because
	the scenery takes no part in raycasts.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HoleData = require(ReplicatedStorage.Shared.Physics.HoleData)
local World = require(ReplicatedStorage.Shared.Physics.World)

local UP = Vector3.yAxis
local FLAT = Vector3.new(1, 0, 1)
local STEEPEST = 0.3 -- walls catch no shadow
local WEDGE = HoleData.SHAPE_WEDGE

local Floor = {}

-- Where the vertical line through `pos` meets a triangle, or nil when it passes by.
local function onFace(face: World.Face, pos: Vector3): number?
	local normal = face.normal
	if normal.Y < STEEPEST then
		return nil
	end
	local y = pos.Y - (pos - face.a):Dot(normal) / normal.Y
	local point = Vector3.new(pos.X, y, pos.Z)
	if
		(point - face.a):Dot(face.outAB) > 0.01
		or (point - face.b):Dot(face.outBC) > 0.01
		or (point - face.c):Dot(face.outCA) > 0.01
	then
		return nil
	end
	return y
end

-- The same for the top of a solid. Round ones count as boxes, which is close enough for a shadow.
local function onSolid(solid: World.Collider, pos: Vector3): (number?, Vector3)
	local from = pos - solid.pos
	local highest, lowest, normal = math.huge, -math.huge, UP
	for axis = 1, 3 do
		local direction = if axis == 1 then solid.rx elseif axis == 2 then solid.ry else solid.rz
		local half = if axis == 1 then solid.hx elseif axis == 2 then solid.hy else solid.hz
		local start, slope = from:Dot(direction), direction.Y
		if math.abs(slope) < 1e-4 then
			if math.abs(start) > half then
				return nil, UP
			end
		else
			local a, b = (half - start) / slope, (-half - start) / slope
			if math.max(a, b) < highest then
				highest = math.max(a, b)
				normal = if slope > 0 then direction else -direction
			end
			lowest = math.max(lowest, math.min(a, b))
		end
	end
	if solid.shape == WEDGE then
		-- The slope runs from the bottom of the front (-Z) to the top of the back.
		local slope = (solid.ry * solid.hz - solid.rz * solid.hy).Unit
		if slope.Y > 1e-4 then
			local cut = -from:Dot(slope) / slope.Y
			if cut < highest then
				highest, normal = cut, slope
			end
		end
	end
	if highest < lowest or normal.Y < STEEPEST then
		return nil, UP
	end
	return pos.Y + highest, normal
end

-- The best floor found so far. Kept here instead of in a closure, because this runs in every frame.
local best: number? = nil
local bestNormal, limit = UP, 0

local function take(y: number?, normal: Vector3)
	if y and y <= limit and (best == nil or y > best) then
		best, bestNormal = y, normal
	end
end

-- Height and direction of the highest floor below `pos` (in hole space), nil when there is none.
function Floor.below(world: World.World, pos: Vector3): (number?, Vector3)
	best, bestNormal, limit = nil, UP, pos.Y
	local faces = World.nearbyFaces(world, pos.X, pos.Z)
	if faces then
		for _, face in faces do
			take(onFace(face, pos), face.normal)
		end
	end
	local solids = World.nearby(world, pos.X, pos.Z)
	if solids then
		for _, solid in solids do
			take(onSolid(solid, pos))
		end
	end
	for _, mover in world.movers do
		if ((pos - mover.sweepCenter) * FLAT).Magnitude < mover.sweepRadius then
			for _, solid in mover.colliders do
				take(onSolid(solid, pos))
			end
		end
	end
	return best, bestNormal
end

return Floor
