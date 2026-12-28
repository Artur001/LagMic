--!native
--!optimize 2
--[[
	Makes the ball simulation several times faster on finely modelled holes, without changing where a single ball goes.

	The game sorts triangles into cells of 2 studs, which is quick to build but gives a ball next to a rounded rail more
	than a hundred triangles to look at. The solver plays millions of ticks on one hole, so it sorts them once more into
	small cells, whenever a ball enters one for the first time, and leaves out everything the ball cannot touch there.
]]

local World = shared("Physics/World")

local PER_STUD = 4
local HALF = 0.5 / PER_STUD
-- How far around its cell a ball can touch something: its radius, a little for edges, and what a contact pushes it.
local REACH = 0.8
local OFFSET, STRIDE = 4096, 8192

local coarse = World.nearbyFaces

-- Is there a line on the ground, along one side of the triangle, that separates it from the square?
local function apart(from, to, third, x, z, reach)
	local nx, nz = from.Z - to.Z, to.X - from.X
	local length = math.sqrt(nx * nx + nz * nz)
	if length < 1e-4 then
		return false
	end
	nx /= length
	nz /= length
	local middle = nx * (x - from.X) + nz * (z - from.Z)
	local other = nx * (third.X - from.X) + nz * (third.Z - from.Z)
	local wide = HALF * (math.abs(nx) + math.abs(nz)) + reach
	return middle - wide > math.max(other, 0) or middle + wide < math.min(other, 0)
end

local function touches(face, x, z)
	local a, b, c = face.a, face.b, face.c
	local far = HALF + REACH
	return math.min(a.X, b.X, c.X) <= x + far
		and math.max(a.X, b.X, c.X) >= x - far
		and math.min(a.Z, b.Z, c.Z) <= z + far
		and math.max(a.Z, b.Z, c.Z) >= z - far
		and not apart(a, b, c, x, z, REACH)
		and not apart(b, c, a, x, z, REACH)
		and not apart(c, a, b, x, z, REACH)
end

local FineGrid = {}

-- Speeds up every world that has been given to add(); others are played as in the game.
function World.nearbyFaces(world, x, z)
	local cells = world.fineFaces
	if not cells then
		return coarse(world, x, z)
	end
	local column, row = x * PER_STUD // 1, z * PER_STUD // 1
	local key = (column + OFFSET) * STRIDE + row + OFFSET
	local list = cells[key]
	if not list then
		list = {}
		local middleX, middleZ = (column + 0.5) / PER_STUD, (row + 0.5) / PER_STUD
		-- The order stays the same: of two triangles that are equally close, the first one counts.
		for _, face in coarse(world, middleX, middleZ) or {} do
			if touches(face, middleX, middleZ) then
				table.insert(list, face)
			end
		end
		cells[key] = list
	end
	return list
end

function FineGrid.add(world)
	world.fineFaces = {}
end

return FineGrid
