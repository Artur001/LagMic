--!strict
--[[
	Which parts are near a place: a grid over the Workspace of each peer, so that a ray does not have to look at every part
	of a course. Parts report when they move (Space.moved) and are sorted in again when somebody asks the next time.
]]

return function(engine)
	local RAW = "\0raw"
	local CELL = 16 -- studs
	local MOST_CELLS = 64 -- larger parts are in no cell but looked at every time
	local LIMIT = 2000 -- cells from the middle; what is further away counts as large
	local ROW = 4096

	type Part = any
	type Grid = { cells: { [number]: { Part } }, large: { Part }, waiting: { Part }, stamp: number }

	local Space = {}

	local function gridOf(peer): Grid
		if not peer.grid then
			peer.grid = { cells = {}, large = {}, waiting = {}, stamp = 0 }
		end
		return peer.grid
	end

	-- The part has moved, changed its size or entered the world.
	function Space.moved(raw: Part)
		if raw.inWorld and not raw.waitingAt and raw.className ~= "Terrain" then
			local waiting = gridOf(raw.peer).waiting
			table.insert(waiting, raw)
			raw.waitingAt = #waiting
		end
	end

	local function take(raw: Part)
		for _, list in raw.lists or {} do
			local index = table.find(list, raw)
			if index then
				list[index] = list[#list]
				list[#list] = nil
			end
		end
		raw.lists = nil
	end

	local function put(grid: Grid, raw: Part)
		local cframe, size = raw.props.CFrame, raw.props.Size
		local half = vector.abs(cframe.RightVector) * (size.x / 2)
			+ vector.abs(cframe.UpVector) * (size.y / 2)
			+ vector.abs(cframe.LookVector) * (size.z / 2)
		local position = cframe.Position
		local low, high = vector.floor((position - half) / CELL), vector.floor((position + half) / CELL)
		local count = (high.x - low.x + 1) * (high.y - low.y + 1) * (high.z - low.z + 1)
		local reach = vector.max(vector.abs(low), vector.abs(high))
		raw.low, raw.high = position - half, position + half
		if not (count <= MOST_CELLS and math.max(reach.x, reach.y, reach.z) < LIMIT) then
			raw.lists = { grid.large }
			table.insert(grid.large, raw)
			return
		end
		local lists = {}
		for x = low.x, high.x do
			for y = low.y, high.y do
				for z = low.z, high.z do
					local key = ((x + LIMIT) * ROW + y + LIMIT) * ROW + z + LIMIT
					local list = grid.cells[key]
					if not list then
						list = {}
						grid.cells[key] = list
					end
					table.insert(list, raw)
					table.insert(lists, list)
				end
			end
		end
		raw.lists = lists
	end

	local function current(peer): Grid
		local grid = gridOf(peer)
		if grid.waiting[1] then
			for _, raw in grid.waiting do
				raw.waitingAt = nil
				take(raw)
				put(grid, raw)
			end
			table.clear(grid.waiting)
		end
		return grid
	end

	-- Calls visitor(part) once for every part whose surrounding box touches this box and that has not been seen with this
	-- stamp yet.
	local function visitBox(grid: Grid, stamp: number, low: any, high: any, visitor: (Part) -> ())
		local first = vector.floor(vector.max(low / CELL, vector.one * -LIMIT))
		local last = vector.floor(vector.min(high / CELL, vector.one * LIMIT))
		local cells = grid.cells
		for x = first.x, last.x do
			for y = first.y, last.y do
				local row = ((x + LIMIT) * ROW + y + LIMIT) * ROW + LIMIT
				for z = first.z, last.z do
					local list = cells[row + z]
					if list then
						for _, raw in list do
							if raw.stamp ~= stamp then
								local from, to = raw.low, raw.high
								if
									from.x <= high.x
									and to.x >= low.x
									and from.y <= high.y
									and to.y >= low.y
									and from.z <= high.z
									and to.z >= low.z
								then
									raw.stamp = stamp
									visitor(raw)
								end
							end
						end
					end
				end
			end
		end
	end

	-- Every part whose surrounding box touches the box, and perhaps some more.
	function Space.near(peer, low: any, high: any, visitor: (Part) -> ())
		local grid = current(peer)
		grid.stamp += 1
		for _, raw in grid.large do
			visitor(raw)
		end
		visitBox(grid, grid.stamp, low, high, visitor)
	end

	-- Every part near a ray, roughly from its start to its end. `visitor` returns how far the ray gets, as a fraction.
	function Space.along(peer, origin: any, direction: any, radius: number, visitor: (Part) -> number)
		local grid = current(peer)
		grid.stamp += 1
		local reach = 1
		for _, raw in grid.large do
			reach = visitor(raw)
		end
		local pieces = math.max(1, math.ceil(vector.magnitude(direction) / CELL))
		local grow = vector.one * (radius + 0.01)
		for piece = 1, pieces do
			if (piece - 1) / pieces > reach then
				return
			end
			local from, to =
				origin + direction * ((piece - 1) / pieces), origin + direction * (piece / pieces)
			visitBox(grid, grid.stamp, vector.min(from, to) - grow, vector.max(from, to) + grow, function(raw)
				reach = visitor(raw)
			end)
		end
	end

	engine.onEnterWorld("BasePart", function(_, self)
		Space.moved(self[RAW])
	end)
	engine.onLeaveWorld("BasePart", function(_, self)
		local raw = self[RAW]
		take(raw)
		if raw.waitingAt then
			local waiting = gridOf(raw.peer).waiting
			local last = waiting[#waiting]
			waiting[raw.waitingAt] = last
			last.waitingAt = raw.waitingAt
			waiting[#waiting] = nil
			raw.waitingAt = nil
		end
	end)

	return Space
end
