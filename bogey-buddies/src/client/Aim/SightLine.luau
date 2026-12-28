--!strict
--[[
	Is there floor, land or a roof between the ball and the camera? Asks the shapes of the ball simulation, because the
	pictures of a lane may be one big mesh that nothing sensible can be asked about.

	Low rails next to the ball do not count as a wall: they are made see-through instead (SeeThrough.luau), so that the
	camera stays calm while a ball rolls along them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HoleData = require(ReplicatedStorage.Shared.Physics.HoleData)
local World = require(ReplicatedStorage.Shared.Physics.World)

type World = World.World

local GROUND_CELL, NO_LAND = HoleData.GROUND_CELL, HoleData.NO_LAND
local STEP = 1
local UPRIGHT = 0.5
-- Rails end this far above the ball and are found this close to it.
local RAIL_HEIGHT, RAIL_REACH = 2, 7
local EDGE = 0.02

local dot = vector.dot

local SightLine = {}

-- Height of the land under a point, -math.huge where there is none.
function SightLine.land(world: World, x: number, z: number): number
	local ground = world.data.ground
	if not ground then
		return -math.huge
	end
	local column = math.floor((x - ground.x0) / GROUND_CELL + 0.5)
	local row = math.floor((z - ground.z0) / GROUND_CELL + 0.5)
	if column < 0 or row < 0 or column >= ground.nx or row >= ground.nz then
		return if ground.sea then ground.water else -math.huge
	end
	local height = ground.heights[row * ground.nx + column + 1]
	local level = if height <= NO_LAND then -math.huge else height
	return if ground.water > NO_LAND then math.max(level, ground.water) else level
end

--[[
	Follows the line from the ball to the camera. Returns how much of it is free (0 to 1, 1 = all of it), and whether
	a low rail hides the ball.
]]
function SightLine.trace(world: World, ball: Vector3, camera: Vector3): (number, boolean)
	local way = camera - ball
	local flat = math.sqrt(way.X * way.X + way.Z * way.Z)
	local steps = math.max(math.ceil(flat / STEP), 1)
	local free, rail = 1, false
	local seen: any = nil
	for i = 0, steps do
		local at = i / steps
		if at > free + 0.15 then
			break
		end
		local x, y, z = ball.X + way.X * at, ball.Y + way.Y * at, ball.Z + way.Z * at
		if i > 1 and y < SightLine.land(world, x, z) then
			free = math.min(free, at)
			break
		end
		local faces = World.nearbyFaces(world, x, z)
		if faces and faces ~= seen then
			seen = faces
			for _, face in faces do
				local normal = face.normal
				local before, after = dot(ball - face.a, normal), dot(camera - face.a, normal)
				if before * after < 0 then
					local t = before / (before - after)
					if t < free then
						local point = ball + way * t
						local inside = point - face.a
						if
							dot(inside, face.outAB) < EDGE
							and dot(inside, face.outBC) < face.reachBC + EDGE
							and dot(inside, face.outCA) < EDGE
						then
							local low = point.Y - ball.Y < RAIL_HEIGHT and flat * t < RAIL_REACH
							if low and (math.abs(normal.Y) < UPRIGHT or (normal.Y > 0 and before < 0)) then
								rail = true -- the side of a rail, or out through its top
							else
								free = t
							end
						end
					end
				end
			end
		end
	end
	return free, rail
end

return SightLine
