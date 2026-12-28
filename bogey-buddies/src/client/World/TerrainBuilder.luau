--!strict
--[[
	Turns the height map around a hole into Roblox terrain.

	One column of the map is one voxel of 4 x 4 x 4 studs wide. How full a voxel is tells Roblox where the smooth surface
	runs: land that is 5 studs high becomes one full voxel and a quarter full one on top. Water has its own channel, so
	that a beach voxel can hold sand and water at once.

	There is only one Terrain, shared by all holes that exist at the moment. Every hole writes its own box and clears
	exactly that box again.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArtTypes = require(script.Parent.ArtTypes)
local HoleData = require(ReplicatedStorage.Shared.Physics.HoleData)

local CELL = HoleData.GROUND_CELL
local NOTHING = -9999 -- marks a column without land in the file
local FOUNDATION = 8 -- studs of ground below the lowest land when the map has no underside
local ROWS_PER_STEP = 8
local SEA_REACH = 480 -- studs of real water around the map; a flat plane continues from there
local SEA_DEPTH = 12
local SEA_STRIP = 128 -- studs of it that are written at once
local AIR = Enum.Material.Air

type Data = {
	land: ArtTypes.Terrain,
	onlyWater: boolean,
	corner: Vector3, -- lowest corner of the box that holds the map
	size: Vector3,
	base: number, -- world height of the hole's own zero
	level: number?, -- world height of the water
}

local TerrainBuilder = {}
TerrainBuilder.__index = TerrainBuilder

export type TerrainBuilder = typeof(setmetatable({} :: Data, TerrainBuilder))

local function floorToGrid(value: number): number
	return math.floor(value / CELL) * CELL
end

local function ceilToGrid(value: number): number
	return math.ceil(value / CELL) * CELL
end

-- With onlyWater the land itself is left out, because sculpted meshes show it.
-- Voxels cannot be moved or turned: the origin must stand upright on the 4 stud grid.
function TerrainBuilder.new(land: ArtTypes.Terrain, origin: CFrame, onlyWater: boolean): TerrainBuilder
	local base = origin.Position
	assert(
		origin.Rotation:FuzzyEq(CFrame.identity) and base.X % CELL == 0 and base.Z % CELL == 0,
		"a hole with land must stand on the terrain grid"
	)
	local lowest, highest = math.huge, -math.huge
	for column, top in land.top do
		if top ~= NOTHING then
			lowest = math.min(lowest, if land.under then land.under[column] else top)
			highest = math.max(highest, top)
		end
	end
	if lowest > highest then
		lowest, highest = 0, 0 -- open water without any land
	end
	local low = base.Y + lowest / 10 - if land.under then 0 else FOUNDATION
	local high = base.Y + highest / 10
	local water = land.water
	local level: number? = nil
	if water then
		local surface = base.Y + water
		low = math.min(low, surface - if land.sea then SEA_DEPTH else 0)
		high = math.max(high, surface)
		level = surface
	end
	low = floorToGrid(low)
	high = ceilToGrid(high)
	return setmetatable(
		{
			land = land,
			onlyWater = onlyWater,
			corner = Vector3.new(base.X + land.x0 - CELL / 2, low, base.Z + land.z0 - CELL / 2),
			size = Vector3.new(land.nx * CELL, math.max(high - low, CELL), land.nz * CELL),
			base = base.Y,
			level = level,
		} :: Data,
		TerrainBuilder
	)
end

-- The height from which a column may hold water, or nil where it stays dry. Ponds reach one column under their shore,
-- so that no gap opens between the water and a slope.
function TerrainBuilder._waterFloor(self: TerrainBuilder, ix: number, iz: number): number?
	local land, level = self.land, self.level
	if not level then
		return nil
	end
	if land.sea then
		return floorToGrid(level - SEA_DEPTH)
	end
	local lowest = math.huge
	for z = math.max(iz - 1, 1), math.min(iz + 1, land.nz) do
		for x = math.max(ix - 1, 1), math.min(ix + 1, land.nx) do
			local top = land.top[(z - 1) * land.nx + x]
			if top ~= NOTHING then
				lowest = math.min(lowest, top)
			end
		end
	end
	local floor = self.base + lowest / 10
	return if floor < level then floor else nil
end

type Voxels = { { { any } } }

local function newVoxels(nx: number, ny: number, nz: number, value: any): Voxels
	local voxels = table.create(nx) :: Voxels
	for x = 1, nx do
		local layers = table.create(ny) :: { { any } }
		for y = 1, ny do
			layers[y] = table.create(nz, value)
		end
		voxels[x] = layers
	end
	return voxels
end

function TerrainBuilder._writeRows(self: TerrainBuilder, firstRow: number, lastRow: number)
	local land, corner = self.land, self.corner
	local nx, ny, nz = land.nx, self.size.Y / CELL, lastRow - firstRow + 1
	local level = self.level
	local materials = newVoxels(nx, ny, nz, AIR)
	local solids = newVoxels(nx, ny, nz, 0)
	local liquids = newVoxels(nx, ny, nz, 0)
	local palette: { any } = {}
	for index, name in land.mats do
		palette[index] = (Enum.Material :: any)[name]
	end

	for row = firstRow, lastRow do
		local z = row - firstRow + 1
		for x = 1, nx do
			local column = (row - 1) * nx + x
			local top = land.top[column]
			if top ~= NOTHING and not self.onlyWater then
				local high = self.base + top / 10
				local low = if land.under then self.base + land.under[column] / 10 else corner.Y
				for y = (low - corner.Y) // CELL + 1, math.ceil((high - corner.Y) / CELL) do
					local floor = corner.Y + (y - 1) * CELL
					materials[x][y][z] = palette[land.mat[column]]
					solids[x][y][z] = (math.min(high, floor + CELL) - math.max(low, floor)) / CELL
				end
			end
			local waterFloor = self:_waterFloor(x, row)
			if waterFloor and level then
				for y = (waterFloor - corner.Y) // CELL + 1, math.ceil((level - corner.Y) / CELL) do
					if solids[x][y][z] < 1 then
						local floor = corner.Y + (y - 1) * CELL
						liquids[x][y][z] = (math.min(level, floor + CELL) - floor) / CELL
					end
				end
			end
		end
	end

	local channels: { [string]: Voxels } = {}
	if not self.onlyWater then
		channels.SolidMaterial = materials
		channels.SolidOccupancy = solids
	end
	if level then
		channels.LiquidOccupancy = liquids
	end
	local low = corner + Vector3.new(0, 0, (firstRow - 1) * CELL)
	local region = Region3.new(low, low + Vector3.new(nx, ny, nz) * CELL)
	workspace.Terrain:WriteVoxelChannels(region, CELL, channels)
end

-- The four boxes of water that surround the map: along both sides, and between them in front and behind.
function TerrainBuilder._seaBoxes(self: TerrainBuilder): { { center: Vector3, size: Vector3 } }
	local level = self.level
	if not level or not self.land.sea then
		return {}
	end
	local floor = floorToGrid(level - SEA_DEPTH)
	local size = Vector3.new(self.size.X, level - floor, self.size.Z)
	local center = Vector3.new(self.corner.X, floor, self.corner.Z) + size / 2
	local aside = Vector3.xAxis * (size.X + SEA_REACH) / 2
	local ahead = Vector3.zAxis * (size.Z + SEA_REACH) / 2
	local long = Vector3.new(SEA_REACH, size.Y, size.Z + 2 * SEA_REACH)
	local short = Vector3.new(size.X, size.Y, SEA_REACH)
	return {
		{ center = center - aside, size = long },
		{ center = center + aside, size = long },
		{ center = center - ahead, size = short },
		{ center = center + ahead, size = short },
	}
end

-- Writes the land and water. step() is called after every bit of work and may wait.
function TerrainBuilder.write(self: TerrainBuilder, step: () -> ())
	if self.onlyWater and not self.level then
		return
	end
	for firstRow = 1, self.land.nz, ROWS_PER_STEP do
		self:_writeRows(firstRow, math.min(firstRow + ROWS_PER_STEP - 1, self.land.nz))
		step()
	end
	for _, box in self:_seaBoxes() do
		local near = box.center.Z - box.size.Z / 2
		for from = 0, box.size.Z - 1, SEA_STRIP do
			local length = math.min(SEA_STRIP, box.size.Z - from)
			local center = Vector3.new(box.center.X, box.center.Y, near + from + length / 2)
			local size = Vector3.new(box.size.X, box.size.Y, length)
			workspace.Terrain:FillBlock(CFrame.new(center), size, Enum.Material.Water)
			step()
		end
	end
end

-- The bottom of the sea: a plane that shows through the water and goes on to the horizon where the water ends.
function TerrainBuilder.seaFloor(self: TerrainBuilder, waterColor: Color3): Part?
	local level = self.level
	if not level or not self.land.sea then
		return nil
	end
	local floor = Instance.new("Part")
	floor.Name = "SeaFloor"
	floor.Anchored = true
	floor.CanCollide = false
	floor.CanTouch = false
	floor.CanQuery = false
	floor.CastShadow = false
	floor.Material = Enum.Material.SmoothPlastic
	floor.Color = waterColor:Lerp(Color3.new(), 0.35)
	floor.Size = Vector3.new(2000, 1, 2000)
	local center = self.corner + self.size / 2
	floor.CFrame = CFrame.new(center.X, floorToGrid(level - SEA_DEPTH) + 0.5, center.Z)
	-- Parts end at 2048 studs, their meshes do not.
	local plane = Instance.new("SpecialMesh")
	plane.MeshType = Enum.MeshType.Brick
	plane.Scale = Vector3.new(3, 1, 3)
	plane.Parent = floor
	return floor
end

-- Removes everything that write() may have left, finished or not.
function TerrainBuilder.clear(self: TerrainBuilder)
	workspace.Terrain:FillBlock(CFrame.new(self.corner + self.size / 2), self.size, AIR)
	for _, box in self:_seaBoxes() do
		-- Up to the top of the highest cells: one that is only partly filled with air could keep a film of water.
		local bottom = box.center.Y - box.size.Y / 2
		local height = ceilToGrid(box.size.Y)
		local center = Vector3.new(box.center.X, bottom + height / 2, box.center.Z)
		workspace.Terrain:FillBlock(CFrame.new(center), Vector3.new(box.size.X, height, box.size.Z), AIR)
	end
end

return TerrainBuilder
