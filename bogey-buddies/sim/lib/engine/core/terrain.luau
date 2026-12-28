--!strict
--[[
	Terrain. What scripts write is kept as a list of calls, because that is compact and what a renderer wants. Single
	voxels are only worked out when somebody looks at them (ReadVoxels, Raycast).

	A voxel is 4 x 4 x 4 studs and holds three bytes: material slot, how full it is, how much water is in it. Cell (0, 0, 0)
	reaches from (0, 0, 0) to (4, 4, 4) studs. The shape of partly covered voxels is close to Roblox's, not identical.

	A call is a table that never changes: { op, low, high (studs, the box it touches), ... } with
	  op = "block" | "ball" | "cylinder" | "wedge": cframe, size, slot
	  op = "voxels": cell (lowest one), count, and the buffers slots, solid, liquid (nil: left as it was)
	  op = "replace": from, to
]]

return function(engine, Instances)
	local Terrain = {}
	local RAW = "\0raw"
	local fail = engine.fail
	local datatypes = engine.datatypes
	local CFrame, Color3 = datatypes.CFrame, datatypes.Color3
	local Material = engine.Enum.Material

	local CELL = 4
	local MAX_VOXELS = 4194304
	local AIR, WATER, FIRST_LAND, LAST_LAND = 0, 1, 2, 22
	local MAX_SLOT = 63

	-- Slots 2 to 22 with the colours Roblox gives them.
	local LAND = {
		{ "Grass", 106, 127, 63 },
		{ "Slate", 63, 127, 107 },
		{ "Concrete", 127, 102, 63 },
		{ "Brick", 138, 86, 62 },
		{ "Sand", 143, 126, 95 },
		{ "WoodPlanks", 139, 109, 79 },
		{ "Rock", 102, 108, 111 },
		{ "Glacier", 101, 176, 234 },
		{ "Snow", 195, 199, 218 },
		{ "Sandstone", 137, 90, 71 },
		{ "Mud", 58, 46, 36 },
		{ "Basalt", 30, 30, 37 },
		{ "Ground", 102, 92, 59 },
		{ "CrackedLava", 232, 156, 74 },
		{ "Asphalt", 115, 123, 107 },
		{ "Cobblestone", 132, 123, 90 },
		{ "Ice", 129, 194, 224 },
		{ "LeafyGrass", 115, 132, 74 },
		{ "Salt", 198, 189, 181 },
		{ "Limestone", 206, 173, 148 },
		{ "Pavement", 148, 148, 140 },
	}

	local slotOf = { [Material.Air] = AIR, [Material.Water] = WATER }
	local materialOf = { [AIR] = Material.Air, [WATER] = Material.Water }
	for index, entry in LAND do
		local slot = index + FIRST_LAND - 1
		slotOf[Material[entry[1]]] = slot
		materialOf[slot] = Material[entry[1]]
	end

	local function toSlot(material)
		return slotOf[material] or fail(`{material.Name} is not a terrain material`)
	end

	local function landSlot(material)
		local slot = toSlot(material)
		if slot < FIRST_LAND then
			fail(`{material.Name} does not have a material color`)
		end
		return slot
	end

	-- What `material` a slot counts as for scripts that do not know slots.
	local function slotMaterial(slot)
		return materialOf[slot] or Material.Grass
	end

	-- ------------------------------------------------------------ state
	-- raw.terrain = { calls, slots = { [slot] = { material, variant, color } }, version }

	local function newState()
		local slots = {}
		for index, entry in LAND do
			slots[index + FIRST_LAND - 1] = {
				material = Material[entry[1]],
				variant = "",
				color = Color3.fromRGB(entry[2], entry[3], entry[4]),
			}
		end
		return { calls = {}, slots = slots, version = 0 }
	end

	engine.onCreate("Terrain", function(_, self)
		local raw = self[RAW]
		raw.terrain = newState()
		-- for clients that join later, see replication.luau
		raw.getExtraState = function()
			local state = raw.terrain
			return { calls = table.clone(state.calls), slots = table.clone(state.slots) }
		end
		raw.setExtraState = function(state)
			raw.terrain = { calls = table.clone(state.calls), slots = table.clone(state.slots), version = 1 }
		end
	end)

	local EPSILON = 1e-3

	-- Whether `outer` fills every voxel that `inner` touches. A box that ends inside a voxel leaves a rest of it.
	local function covers(outer, inner)
		local low = vector.floor(inner.low / CELL + vector.one * EPSILON) * CELL
		local high = vector.ceil(inner.high / CELL - vector.one * EPSILON) * CELL
		local a, b, c, d = outer.low - low, high - outer.high, vector.zero, vector.one * EPSILON
		return vector.max(a, c) == vector.min(vector.max(a, c), d)
			and vector.max(b, c) == vector.min(vector.max(b, c), d)
	end

	local function touches(a, b)
		local gap = vector.max(a.low - b.high, b.low - a.high)
		return math.max(gap.x, gap.y, gap.z) < -EPSILON
	end

	-- Adds a call and forgets those that it hides completely.
	local function append(raw, call)
		local state = raw.terrain
		local hidesAll = call.fillsBox
		local kept, somethingBelow = {}, false
		for _, old in state.calls do
			if not (hidesAll and covers(call, old)) then
				table.insert(kept, old)
				somethingBelow = somethingBelow or touches(call, old)
			end
		end
		if somethingBelow or call.slot ~= AIR then
			table.insert(kept, call)
		end
		state.calls = kept
		state.version += 1
	end

	local function clear(raw)
		raw.terrain.calls = {}
		raw.terrain.version += 1
	end

	local function setSlot(raw, slot, value)
		raw.terrain.slots[slot] = value
	end

	-- Does something on this peer and, on the server, on all clients.
	local function act(raw, handler, ...)
		handler(raw, ...)
		if raw.peer.isServer then
			engine.replication.action(raw, handler, ...)
		end
	end

	-- ------------------------------------------------------------ shapes

	local function shapeCall(op, cframe, size, material)
		local slot = toSlot(material)
		if math.min(size.x, size.y, size.z) <= 0 or size ~= size then
			fail("The size of the filled region must be positive")
		end
		local right, up, back = cframe.XVector, cframe.YVector, cframe.ZVector
		local half = (vector.abs(right) * size.x + vector.abs(up) * size.y + vector.abs(back) * size.z) / 2
		local center = cframe.Position
		local isUpright = math.max(math.abs(right.x), math.abs(right.y), math.abs(right.z)) > 1 - 1e-6
			and math.max(math.abs(up.x), math.abs(up.y), math.abs(up.z)) > 1 - 1e-6
		return {
			op = op,
			cframe = cframe,
			size = size,
			slot = slot,
			low = center - half,
			high = center + half,
			fillsBox = op == "block" and isUpright,
		}
	end

	-- How far a point is outside of a shape (negative: inside), in studs.
	local function distanceTo(call, point)
		local spot = call.cframe:PointToObjectSpace(point)
		local half = call.size / 2
		local op = call.op
		if op == "ball" then
			return vector.magnitude(spot) - half.x
		elseif op == "cylinder" then
			return math.max(math.sqrt(spot.x ^ 2 + spot.z ^ 2) - half.x, math.abs(spot.y) - half.y)
		end
		local outside = vector.abs(spot) - half
		local distance = math.max(outside.x, outside.y, outside.z)
		if op == "wedge" then
			local slope = vector.normalize(vector.create(0, call.size.z, -call.size.y))
			distance = math.max(distance, vector.dot(spot, slope))
		end
		return distance
	end

	-- The part of a voxel that a shape covers, 0 to 1.
	local function coverage(call, corner)
		if call.fillsBox then
			local overlap = vector.min(corner + vector.one * CELL, call.high) - vector.max(corner, call.low)
			overlap = vector.max(overlap, vector.zero) / CELL
			return overlap.x * overlap.y * overlap.z
		end
		return math.clamp(0.5 - distanceTo(call, corner + vector.one * CELL / 2) / CELL, 0, 1)
	end

	-- ------------------------------------------------------------ voxels
	-- A block of voxels: { cell, count, slots, solid, liquid }. Index: x + count.x * (y + count.y * z), from 0.

	local function newBlock(cell, count)
		local total = count.x * count.y * count.z
		return {
			cell = cell,
			count = count,
			slots = buffer.create(total),
			solid = buffer.create(total),
			liquid = buffer.create(total),
		}
	end

	local function toByte(value)
		return math.clamp(math.round(value * 255), 0, 255)
	end

	local function applyShape(block, call, x, y, z, index)
		local covered = toByte(coverage(call, vector.create(x, y, z) * CELL))
		if covered == 0 then
			return
		end
		local free = 255 - covered
		local solid = buffer.readu8(block.solid, index)
		local liquid = buffer.readu8(block.liquid, index)
		if call.slot >= FIRST_LAND then
			if covered >= solid or covered == 255 then
				buffer.writeu8(block.slots, index, call.slot)
			end
			buffer.writeu8(block.solid, index, math.max(solid, covered))
			buffer.writeu8(block.liquid, index, if covered == 255 then 0 else liquid)
			return
		end
		buffer.writeu8(block.solid, index, math.min(solid, free))
		if free == 0 or solid == 0 then
			buffer.writeu8(block.slots, index, AIR)
		end
		buffer.writeu8(
			block.liquid,
			index,
			if call.slot == WATER then math.max(liquid, covered) else math.min(liquid, free)
		)
	end

	local function applyVoxels(block, call, x, y, z, index)
		local own = call.count
		local from = (x - call.cell.x) + own.x * ((y - call.cell.y) + own.y * (z - call.cell.z))
		if call.slots then
			buffer.writeu8(block.slots, index, buffer.readu8(call.slots, from))
		end
		if call.solid then
			buffer.writeu8(block.solid, index, buffer.readu8(call.solid, from))
		end
		if call.liquid then
			buffer.writeu8(block.liquid, index, buffer.readu8(call.liquid, from))
		end
		if buffer.readu8(block.solid, index) == 255 and buffer.readu8(block.slots, index) ~= AIR then
			buffer.writeu8(block.liquid, index, 0)
		end
	end

	local function applyReplace(block, call, _, _, _, index)
		if buffer.readu8(block.slots, index) == call.from then
			buffer.writeu8(block.slots, index, call.to)
		end
	end

	local function apply(block, call)
		local handler = if call.op == "voxels"
			then applyVoxels
			elseif call.op == "replace" then applyReplace
			else applyShape
		local count, first = block.count, block.cell
		local low = vector.max(vector.floor(call.low / CELL + vector.one * EPSILON), first)
		local high = vector.min(vector.ceil(call.high / CELL - vector.one * EPSILON), first + count)
			- vector.one
		for z = low.z, high.z do
			for y = low.y, high.y do
				local row = count.x * ((y - first.y) + count.y * (z - first.z)) - first.x
				for x = low.x, high.x do
					handler(block, call, x, y, z, row + x)
				end
			end
		end
	end

	-- Works out what the calls add up to in a box of cells.
	local function voxelsOf(raw, cell, count)
		local block = newBlock(cell, count)
		for _, call in raw.terrain.calls do
			apply(block, call)
		end
		return block
	end

	-- ------------------------------------------------------------ reading and writing voxels

	-- The cells of a Region3: the lowest one and how many there are in each direction.
	local function cellsOf(region, resolution)
		if resolution ~= CELL then
			fail("Resolution has to equal 4")
		end
		local size, center = region.Size, region.CFrame.Position
		local low = (center - size / 2) / CELL
		local cell, count =
			vector.create(math.round(low.x), math.round(low.y), math.round(low.z)),
			vector.create(math.round(size.x / CELL), math.round(size.y / CELL), math.round(size.z / CELL))
		local off = vector.max(vector.abs(low - cell), vector.abs(size / CELL - count))
		if math.max(off.x, off.y, off.z) > 1e-3 then
			fail("Region has to be aligned to the grid (use Region3:ExpandToGrid)")
		elseif math.min(count.x, count.y, count.z) < 1 then
			fail("Region is empty")
		elseif count.x * count.y * count.z > MAX_VOXELS then
			fail(`Region is too large ({count.x * count.y * count.z} voxels, the limit is {MAX_VOXELS})`)
		end
		return cell, count
	end

	local function checkLength(list, expected, what, where)
		if type(list) ~= "table" then
			fail(`{what}: array expected {where}, got {typeof(list)}`)
		elseif #list ~= expected then
			fail(`{what}: the array {where} has {#list} entries, the region needs {expected}`)
		end
		return list
	end

	-- Turns a script's 3D array [x][y][z] into a buffer; toNumber(value) gives the byte or nil if the value is wrong.
	local function pack(values, count, what, toNumber)
		local out = buffer.create(count.x * count.y * count.z)
		checkLength(values, count.x, what, "of X layers")
		for x = 1, count.x do
			local layer = checkLength(values[x], count.y, what, `[{x}]`)
			for y = 1, count.y do
				local row = checkLength(layer[y], count.z, what, `[{x}][{y}]`)
				local index = x - 1 + count.x * (y - 1)
				local step = count.x * count.y
				for z = 1, count.z do
					local byte = toNumber(row[z])
					if not byte then
						fail(`{what}: bad value at [{x}][{y}][{z}]: {typeof(row[z])} {tostring(row[z])}`)
					end
					buffer.writeu8(out, index, byte)
					index += step
				end
			end
		end
		return out
	end

	local function unpack3D(block, name, fromNumber)
		local count = block.count
		local source, step = block[name], count.x * count.y
		local out = table.create(count.x)
		for x = 1, count.x do
			local layer = table.create(count.y)
			for y = 1, count.y do
				local row = table.create(count.z)
				local index = x - 1 + count.x * (y - 1)
				for z = 1, count.z do
					row[z] = fromNumber(buffer.readu8(source, index), index)
					index += step
				end
				layer[y] = row
			end
			out[x] = layer
		end
		return out
	end

	local function occupancyByte(value)
		return if type(value) == "number" and value == value then toByte(value) else nil
	end

	local function materialByte(value)
		return slotOf[value]
	end

	local function voxelCall(cell, count, slots, solid, liquid)
		return {
			op = "voxels",
			cell = cell,
			count = count,
			slots = slots,
			solid = solid,
			liquid = liquid,
			low = cell * CELL,
			high = (cell + count) * CELL,
			fillsBox = slots ~= nil and solid ~= nil and liquid ~= nil,
		}
	end

	local function writeVoxels(_, self, region, resolution, materials, occupancy)
		local cell, count = cellsOf(region, resolution)
		local slots = pack(materials, count, "materials", materialByte)
		local solid = pack(occupancy, count, "occupancy", occupancyByte)
		-- here water is a material, in the voxels it is a channel of its own
		local liquid = buffer.create(buffer.len(slots))
		for index = 0, buffer.len(slots) - 1 do
			local slot = buffer.readu8(slots, index)
			if slot == WATER then
				buffer.writeu8(liquid, index, buffer.readu8(solid, index))
				buffer.writeu8(slots, index, AIR)
			end
			if slot < FIRST_LAND then
				buffer.writeu8(solid, index, 0)
			end
		end
		act(self[RAW], append, voxelCall(cell, count, slots, solid, liquid))
	end

	local function readVoxels(_, self, region, resolution)
		local cell, count = cellsOf(region, resolution)
		local block = voxelsOf(self[RAW], cell, count)
		local solid, liquid = block.solid, block.liquid
		local materials: any = unpack3D(block, "slots", function(slot, index)
			if buffer.readu8(solid, index) > 0 then
				return slotMaterial(slot)
			end
			return if buffer.readu8(liquid, index) > 0 then Material.Water else Material.Air
		end)
		local occupancies: any = unpack3D(block, "solid", function(byte, index)
			return (if byte > 0 then byte else buffer.readu8(liquid, index)) / 255
		end)
		materials.Size, occupancies.Size = count, count
		return materials, occupancies
	end

	local CHANNELS = { "SolidMaterial", "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" }

	local function unknownChannel(name)
		fail(`Unknown voxel channel {tostring(name)}, there are {table.concat(CHANNELS, ", ")}`)
	end

	local function writeChannels(_, self, region, resolution, channels)
		local cell, count = cellsOf(region, resolution)
		local known = self[RAW].terrain.slots
		for name in channels do
			if not table.find(CHANNELS, name) and name ~= "Size" then
				unknownChannel(name)
			end
		end
		if channels.SolidMaterial and channels.SolidMaterialIndex then
			fail("SolidMaterial and SolidMaterialIndex cannot be written together")
		end
		local slots, solid, liquid = nil, nil, nil
		if channels.SolidMaterial then
			slots = pack(channels.SolidMaterial, count, "SolidMaterial", function(value)
				local slot = slotOf[value]
				return if slot ~= WATER then slot else nil
			end)
		elseif channels.SolidMaterialIndex then
			slots = pack(channels.SolidMaterialIndex, count, "SolidMaterialIndex", function(value)
				return if known[value] or value == AIR then value else nil
			end)
		end
		if channels.SolidOccupancy then
			solid = pack(channels.SolidOccupancy, count, "SolidOccupancy", occupancyByte)
		end
		if channels.LiquidOccupancy then
			liquid = pack(channels.LiquidOccupancy, count, "LiquidOccupancy", occupancyByte)
		end
		if slots or solid or liquid then
			act(self[RAW], append, voxelCall(cell, count, slots, solid, liquid))
		end
	end

	local function readChannels(_, self, region, resolution, channelIds)
		local cell, count = cellsOf(region, resolution)
		local block = voxelsOf(self[RAW], cell, count)
		local out: any = { Size = count }
		for _, name in channelIds do
			if name == "SolidMaterial" then
				out[name] = unpack3D(block, "slots", slotMaterial)
			elseif name == "SolidMaterialIndex" then
				out[name] = unpack3D(block, "slots", function(slot)
					return slot
				end)
			elseif name == "SolidOccupancy" or name == "LiquidOccupancy" then
				out[name] = unpack3D(
					block,
					if name == "SolidOccupancy" then "solid" else "liquid",
					function(byte)
						return byte / 255
					end
				)
			else
				unknownChannel(name)
			end
		end
		return out
	end

	-- ------------------------------------------------------------ methods

	local function fill(op, sizeOf)
		return function(_, self, cframe, ...)
			local size, material = sizeOf(...)
			act(self[RAW], append, shapeCall(op, cframe, size, material))
		end
	end

	local function writableSlot(slot)
		if slot < FIRST_LAND or slot > MAX_SLOT then
			fail(`Material slot {slot} cannot be changed, only {FIRST_LAND} to {MAX_SLOT} can`)
		end
	end

	engine.methods("Terrain", {
		Clear = function(_, self)
			act(self[RAW], clear)
		end,
		FillBlock = fill("block", function(size, material)
			return size, material
		end),
		FillWedge = fill("wedge", function(size, material)
			return size, material
		end),
		FillCylinder = fill("cylinder", function(height, radius, material)
			return vector.create(radius * 2, height, radius * 2), material
		end),
		FillBall = function(_, self, center, radius, material)
			local size = vector.one * radius * 2
			act(self[RAW], append, shapeCall("ball", CFrame.new(center), size, material))
		end,
		FillRegion = function(_, self, region, resolution, material)
			cellsOf(region, resolution)
			act(self[RAW], append, shapeCall("block", region.CFrame, region.Size, material))
		end,
		ReplaceMaterial = function(_, self, region, resolution, source, target)
			local cell, count = cellsOf(region, resolution)
			act(self[RAW], append, {
				op = "replace",
				from = toSlot(source),
				to = toSlot(target),
				low = cell * CELL,
				high = (cell + count) * CELL,
			})
		end,
		WriteVoxels = writeVoxels,
		ReadVoxels = readVoxels,
		WriteVoxelChannels = writeChannels,
		ReadVoxelChannels = readChannels,
		CountCells = function(_, self)
			local low, high = nil, nil
			for _, call in self[RAW].terrain.calls do
				low = if low then vector.min(low, call.low) else call.low
				high = if high then vector.max(high, call.high) else call.high
			end
			if not low or not high then
				return 0
			end
			local cell = vector.floor(low / CELL)
			local block = voxelsOf(self[RAW], cell, vector.ceil(high / CELL) - cell)
			local count = 0
			for index = 0, buffer.len(block.solid) - 1 do
				if buffer.readu8(block.solid, index) > 0 or buffer.readu8(block.liquid, index) > 0 then
					count += 1
				end
			end
			return count
		end,
		GetMaterialColor = function(_, self, material)
			return self[RAW].terrain.slots[landSlot(material)].color
		end,
		SetMaterialColor = function(_, self, material, color)
			local slot = landSlot(material)
			local old = self[RAW].terrain.slots[slot]
			act(self[RAW], setSlot, slot, { material = old.material, variant = old.variant, color = color })
		end,
		GetMaterialSlot = function(_, self, slot)
			if slot < 0 or slot > MAX_SLOT then
				fail(`There is no material slot {slot}, only 0 to {MAX_SLOT}`)
			end
			local entry = self[RAW].terrain.slots[slot]
			if not entry then
				return nil
			end
			return entry.material, entry.variant, entry.color
		end,
		SetMaterialSlot = function(_, self, slot, base, variant, color)
			writableSlot(slot)
			landSlot(base)
			act(self[RAW], setSlot, slot, { material = base, variant = variant, color = color })
		end,
		ResetMaterialSlot = function(_, self, slot)
			writableSlot(slot)
			act(self[RAW], setSlot, slot, nil)
		end,
		WorldToCell = function(_, _, position)
			return vector.floor(position / CELL)
		end,
		WorldToCellPreferEmpty = function(_, _, position)
			return vector.floor(position / CELL)
		end,
		WorldToCellPreferSolid = function(_, _, position)
			return vector.floor(position / CELL)
		end,
		CellCornerToWorld = function(_, _, x, y, z)
			return vector.create(x, y, z) * CELL
		end,
		CellCenterToWorld = function(_, _, x, y, z)
			return (vector.create(x, y, z) + vector.one * 0.5) * CELL
		end,
	})
	engine.getters("Terrain", {
		MaxExtents = function()
			local corner = datatypes.Vector3int16.new(32000, 32000, 32000)
			return datatypes.Region3int16.new(datatypes.Vector3int16.new(-32000, -32000, -32000), corner)
		end,
		IsSmooth = function()
			return true
		end,
	})

	-- ------------------------------------------------------------ rays

	local BLOCK = 16 -- voxels are worked out in cubes of this size and kept until the terrain changes

	local function voxelAt(raw, x, y, z)
		local cache = raw.terrain.cache
		if not cache or cache.version ~= raw.terrain.version then
			cache = { version = raw.terrain.version, blocks = {} }
			raw.terrain.cache = cache
		end
		local bx, by, bz = x // BLOCK, y // BLOCK, z // BLOCK
		local key = vector.create(bx, by, bz)
		local block = cache.blocks[key]
		if not block then
			block = voxelsOf(raw, key * BLOCK, vector.one * BLOCK)
			cache.blocks[key] = block
		end
		local index = (x - bx * BLOCK) + BLOCK * ((y - by * BLOCK) + BLOCK * (z - bz * BLOCK))
		return buffer.readu8(block.slots, index),
			buffer.readu8(block.solid, index),
			buffer.readu8(block.liquid, index)
	end

	-- Where a ray enters a box: fraction of its length and the normal there; nil if it misses or starts inside.
	local function rayBox(origin, direction, low, high)
		local enter, leave, normal = -math.huge, math.huge, vector.zero
		for _, axis in { vector.create(1, 0, 0), vector.create(0, 1, 0), vector.create(0, 0, 1) } do
			local from, along = vector.dot(origin, axis), vector.dot(direction, axis)
			local a, b = vector.dot(low, axis), vector.dot(high, axis)
			if math.abs(along) < 1e-9 then
				if from < a or from > b then
					return nil, normal
				end
				continue
			end
			local first, second = (a - from) / along, (b - from) / along
			local facing = -axis
			if first > second then
				first, second = second, first
				facing = axis
			end
			if first > enter then
				enter, normal = first, facing
			end
			leave = math.min(leave, second)
		end
		if enter > leave or enter < 0 or enter > 1 then
			return nil, normal
		end
		return enter, normal
	end

	-- First terrain that a ray meets: fraction of its length, normal, material. The land in a voxel fills it from below.
	function Terrain.raycast(raw, origin, direction, ignoreWater)
		if not raw.terrain.calls[1] then
			return nil
		end
		local low, high = raw.terrain.calls[1].low, raw.terrain.calls[1].high
		for _, call in raw.terrain.calls do
			low, high = vector.min(low, call.low), vector.max(high, call.high)
		end
		local start = 0
		local isInside = vector.clamp(origin, low, high) == origin
		if not isInside then
			local enter = rayBox(origin, direction, low, high)
			if not enter then
				return nil
			end
			start = enter
		end
		local length = vector.magnitude(direction)
		local unit = direction / length
		local travelled = start * length
		while travelled <= length do
			local point = origin + unit * (travelled + 1e-3)
			local cell = vector.floor(point / CELL)
			local slot, solid, liquid = voxelAt(raw, cell.x, cell.y, cell.z)
			local corner = cell * CELL
			local best, bestNormal, bestSlot = nil, nil, nil
			for _, layer in { { solid, slot }, { if ignoreWater then 0 else liquid, WATER } } do
				if layer[1] > 0 then
					local top = corner + vector.create(CELL, CELL * layer[1] / 255, CELL)
					local hit, normal = rayBox(origin, direction, corner, top)
					if hit and (not best or hit < best) then
						best, bestNormal, bestSlot = hit, normal, layer[2]
					end
				end
			end
			if best then
				return best, bestNormal, slotMaterial(bestSlot)
			end
			-- on to the next voxel
			local ahead = (vector.max(vector.sign(unit), vector.zero) * CELL + corner - point)
			local nearest = math.huge
			for _, axis in { "x", "y", "z" } do
				if math.abs((unit :: any)[axis]) > 1e-9 then
					nearest = math.min(nearest, (ahead :: any)[axis] / (unit :: any)[axis])
				end
			end
			travelled += math.max(nearest, 1e-3) + 1e-3
			if travelled > length or vector.clamp(point, low - vector.one, high + vector.one) ~= point then
				break
			end
		end
		return nil
	end

	-- ------------------------------------------------------------ for the scene dump

	local function numbers(value)
		return { value.x, value.y, value.z }
	end

	local function channelText(content)
		return if content then buffer.tostring(engine.encoding.toBase64(content)) else nil
	end

	-- Plain data for the renderer; the format is in sim/README.md.
	function Terrain.describe(raw)
		local names = { "Air", "Water" }
		local materials = {}
		for slot, entry in raw.terrain.slots do
			materials[tostring(slot)] = {
				material = entry.material.Name,
				variant = entry.variant,
				color = { entry.color.R, entry.color.G, entry.color.B },
			}
		end
		local calls = {}
		for index, call in raw.terrain.calls do
			local out: any = { op = call.op }
			if call.op == "voxels" then
				out.corner, out.count = numbers(call.low), numbers(call.count)
				out.material, out.solid, out.liquid =
					channelText(call.slots), channelText(call.solid), channelText(call.liquid)
			elseif call.op == "replace" then
				out.low, out.high, out.from, out.to =
					numbers(call.low), numbers(call.high), call.from, call.to
			else
				out.cframe, out.size, out.material =
					{ call.cframe:GetComponents() }, numbers(call.size), call.slot
			end
			calls[index] = out
		end
		return { calls = calls, materials = materials, reserved = names }
	end

	Terrain.LAST_LAND = LAST_LAND
	return Terrain
end
