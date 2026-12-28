--[[
	Small holes drawn as text, for tests. One character is a tile of 5 x 5 studs, the top row is the far end (-Z), and the
	tee tile is the origin:

		T tee     C cup     . turf     s sand     i ice     r rough
		~         open water: nothing to stand on, and no rail towards it
		v         pit: floor 4 studs lower with straight walls, so there is no way out
		(space)   nothing; a rail stands wherever a tile borders on it

	HoleMap.build returns the same table a hole file holds, with the path found by walking from tile to tile.
]]

local TILE = 5
local RAIL_HEIGHT = 1.2
local RAIL_WIDTH = 0.6
local PIT_DEPTH = 4

local SURFACES = { ["."] = "Turf", T = "Turf", C = "Turf", v = "Turf", s = "Sand", i = "Ice", r = "Rough" }
local NEIGHBOURS = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }

local HoleMap = {}

-- Collects triangles; equal corners become one vertex, as in the files the course tools write.
local function newMesh()
	local verts, tris, surfaces, numbers = {}, {}, {}, {}
	local mesh = { verts = verts, tris = tris, surfaces = surfaces }

	local function vertex(p)
		local key = `{math.round(p.X * 1000)},{math.round(p.Y * 1000)},{math.round(p.Z * 1000)}`
		if not numbers[key] then
			table.insert(verts, p.X)
			table.insert(verts, p.Y)
			table.insert(verts, p.Z)
			numbers[key] = #verts / 3
		end
		return numbers[key]
	end

	-- Corners counter-clockwise seen from the side the ball is on.
	function mesh.quad(a, b, c, d, surface)
		local id = table.find(surfaces, surface)
		if not id then
			table.insert(surfaces, surface)
			id = #surfaces
		end
		local i, j, k, l = vertex(a), vertex(b), vertex(c), vertex(d)
		for _, number in { i, j, k, id, i, k, l, id } do
			table.insert(tris, number)
		end
	end
	return mesh
end

-- A rail from p to q (at floor height); `out` points away from the lane.
local function addRail(mesh, p, q, out)
	local up = Vector3.new(0, RAIL_HEIGHT, 0)
	local back = out * RAIL_WIDTH
	local down = Vector3.new(0, -1, 0)
	mesh.quad(p, q, q + up, p + up, "Wall")
	mesh.quad(p + up, q + up, q + up + back, p + up + back, "Wall")
	mesh.quad(q + back + down, p + back + down, p + up + back, q + up + back, "Wall")
end

-- A rail from p to q, without the stretches that lie in one of the gaps { x, z, width }.
local function addRailWithGaps(mesh, p, q, out, gaps)
	local along = (q - p).Unit
	local from, length = 0, (q - p).Magnitude
	local breaks = {}
	for _, gap in gaps do
		local rel = Vector3.new(gap[1], p.Y, gap[2]) - p
		if math.abs(rel:Dot(out)) < 0.5 then
			local middle = rel:Dot(along)
			table.insert(breaks, { middle - gap[3] / 2, middle + gap[3] / 2 })
		end
	end
	table.sort(breaks, function(a, b)
		return a[1] < b[1]
	end)
	table.insert(breaks, { length, length })
	for _, stretch in breaks do
		local to = math.min(stretch[1], length)
		if to - from > 0.01 then
			addRail(mesh, p + along * from, p + along * to, out)
		end
		from = math.max(from, stretch[2])
	end
end

local function findPath(tiles, from, to)
	local queue, cameFrom = { from }, { [from] = from }
	local head = 1
	while queue[head] and queue[head] ~= to do
		local tile = queue[head]
		head += 1
		for _, step in NEIGHBOURS do
			local row = tiles[tile.row + step[2]]
			local other = row and row[tile.column + step[1]]
			if other and SURFACES[other.kind] and other.kind ~= "v" and not cameFrom[other] then
				cameFrom[other] = tile
				table.insert(queue, other)
			end
		end
	end
	if not cameFrom[to] then
		return { from, to }
	end
	local path = { to }
	while path[1] ~= from do
		table.insert(path, 1, cameFrom[path[1]])
	end
	return path
end

--[[
	options (all may be missing): id, name, par, solids, movers, zones as in a hole file, gaps in rails
	{ { x, z, width }, ... }, change = function(hole) for anything else.
]]
function HoleMap.build(lines, options)
	options = options or {}
	local tiles, tee, cup = {}, nil, nil
	for row, line in lines do
		tiles[row] = {}
		for column = 1, #line do
			local tile = { row = row, column = column, kind = string.sub(line, column, column) }
			tiles[row][column] = tile
			if tile.kind == "T" then
				tee = tile
			elseif tile.kind == "C" then
				cup = tile
			end
		end
	end
	local function centre(tile, y)
		return Vector3.new((tile.column - tee.column) * TILE, y or 0, (tile.row - tee.row) * TILE)
	end

	local mesh = newMesh()
	for row, line in tiles do
		for column, tile in line do
			local surface = SURFACES[tile.kind]
			if not surface then
				continue
			end
			local depth = if tile.kind == "v" then -PIT_DEPTH else 0
			local middle = centre(tile, depth)
			local h = TILE / 2
			mesh.quad(
				middle + Vector3.new(-h, 0, h),
				middle + Vector3.new(h, 0, h),
				middle + Vector3.new(h, 0, -h),
				middle + Vector3.new(-h, 0, -h),
				surface
			)
			for _, step in NEIGHBOURS do
				local other = tiles[row + step[2]] and tiles[row + step[2]][column + step[1]]
				local kind = if other then other.kind else " "
				local out = Vector3.new(step[1], 0, step[2])
				local side = out:Cross(Vector3.yAxis) * h
				local edge = centre(tile) + out * h
				-- p to q runs left to right seen from the lane
				local p, q = edge - side, edge + side
				if kind == " " then
					addRailWithGaps(mesh, p, q, out, options.gaps or {})
				end
				if tile.kind == "v" and kind ~= "v" then
					local down = Vector3.new(0, -PIT_DEPTH, 0)
					mesh.quad(p + down, q + down, q, p, "Wall")
				end
			end
		end
	end

	local path = {}
	for i, tile in findPath(tiles, tee, cup) do
		local p = centre(tile)
		path[i] = { p.X, p.Y, p.Z }
	end
	local low, high = Vector3.zero, Vector3.zero
	for i = 1, #mesh.verts, 3 do
		local p = Vector3.new(mesh.verts[i], mesh.verts[i + 1], mesh.verts[i + 2])
		low, high = low:Min(p), high:Max(p)
	end
	local target = centre(cup)
	local look = Vector3.new(path[2][1], 0, path[2][3]).Unit
	local hole = {
		format = 1,
		id = options.id or "test_1",
		course = "test",
		index = 1,
		name = options.name or "Test",
		par = options.par or 2,
		physics = {
			tee = { 0, 0, 0 },
			look = { look.X, 0, look.Z },
			cup = { target.X, target.Y, target.Z },
			cupUp = { 0, 1, 0 },
			killY = low.Y - 15,
			boundsMin = { low.X - 80, low.Y - 55, low.Z - 80 },
			boundsMax = { high.X + 80, high.Y + 160, high.Z + 80 },
			verts = mesh.verts,
			tris = mesh.tris,
			surfaces = mesh.surfaces,
			solids = options.solids or {},
			movers = options.movers or {},
			zones = options.zones or {},
		},
		path = path,
	}
	if options.change then
		options.change(hole)
	end
	return hole
end

return HoleMap
