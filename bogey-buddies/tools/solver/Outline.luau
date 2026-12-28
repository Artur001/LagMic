--[[
	The outline of everything a ball can roll on: the edges where one floor triangle has no neighbour. That is where rails
	have to be, so the safety check walks along it.
]]

local PhysicsConfig = shared("Physics/PhysicsConfig")
local Sight = shared("Bot/Sight")
local Surfaces = shared("Physics/Surfaces")

local RADIUS = PhysicsConfig.BALL_RADIUS
-- Balls are started this far inside the edge.
local INSET = 0.7
-- Tops of rails are floor too. Whatever is not at least this deep, or this wide to one side, is not a lane.
local LANE_DEPTH, LANE_WIDTH = 1.7, 1.3

local Outline = {}

-- Edges with exactly one floor triangle, as { a, b (vertex numbers), out }.
local function openEdges(data)
	local vertices, triangles = data.vertices, data.triangles
	local edges = {}
	for i = 1, #triangles, 4 do
		local corners = { triangles[i], triangles[i + 1], triangles[i + 2] }
		local a, b, c = vertices[corners[1]], vertices[corners[2]], vertices[corners[3]]
		local across = (b - a):Cross(c - a)
		local isFloor = across.Magnitude > 1e-5 and across.Unit.Y > PhysicsConfig.GROUND_NORMAL_Y
		if isFloor and not Surfaces.get(triangles[i + 3]).hazard then
			for k = 1, 3 do
				local from, to = corners[k], corners[k % 3 + 1]
				local key = math.min(from, to) * 1e6 + math.max(from, to)
				if edges[key] then
					edges[key].single = false
				else
					edges[key] =
						{ a = from, b = to, inside = vertices[corners[(k + 1) % 3 + 1]], single = true }
				end
			end
		end
	end

	local list = {}
	for _, edge in edges do
		if edge.single then
			local a, b = vertices[edge.a], vertices[edge.b]
			local along = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			if along.Magnitude > 1e-3 then
				local out = along.Unit:Cross(Vector3.yAxis)
				edge.out = if out:Dot(edge.inside - a) > 0 then -out else out
				table.insert(list, edge)
			end
		end
	end
	-- Tables have no fixed order, results must have one.
	table.sort(list, function(a, b)
		return if a.a ~= b.a then a.a < b.a else a.b < b.b
	end)
	return list
end

--[[
	Points along the outline, about `spacing` studs apart, in chains: neighbours in a chain are neighbours on the outline.
	Each is { pos (on the edge), out (away from the lane), start (ball centre a little inside), length }.
	Edges without a lane behind them are left out, which also ends the chain.
]]
function Outline.walk(hole, spacing)
	local data, world = hole.data, hole.world
	local vertices = data.vertices
	local edges = openEdges(data)
	local byVertex = {}
	for _, edge in edges do
		for _, vertex in { edge.a, edge.b } do
			byVertex[vertex] = byVertex[vertex] or {}
			table.insert(byVertex[vertex], edge)
		end
	end

	local function floorAt(point)
		local height = Sight.floor(world, point.X, point.Y + 0.9, point.Z)
		return if height and height > point.Y - 0.9 then height else nil
	end
	local function isLane(pos, out)
		local side = out:Cross(Vector3.yAxis) * LANE_WIDTH
		return floorAt(pos - out * LANE_DEPTH) and (floorAt(pos - out + side) or floorAt(pos - out - side))
	end
	local function addPoints(chain, edge, from, to)
		local a, b = vertices[from], vertices[to]
		local count = math.max(1, math.round((b - a).Magnitude / spacing))
		for i = 1, count do
			local pos = a:Lerp(b, (i - 0.5) / count)
			local inside = pos - edge.out * INSET
			local height = floorAt(inside)
			table.insert(chain, {
				pos = pos,
				out = edge.out,
				length = (b - a).Magnitude / count,
				start = if height and isLane(pos, edge.out)
					then Vector3.new(inside.X, height + RADIUS + 0.01, inside.Z)
					else nil,
			})
		end
	end

	local chains, used = {}, {}
	for _, first in edges do
		if used[first] then
			continue
		end
		-- Follow the outline in one direction until it closes or ends, then in the other.
		local chain = {}
		used[first] = true
		addPoints(chain, first, first.a, first.b)
		local closed = false
		for direction = 1, 2 do
			local back = {}
			local vertex = if direction == 1 then first.b else first.a
			while true do
				local following
				for _, edge in byVertex[vertex] do
					if not used[edge] then
						following = edge
						break
					end
				end
				if not following then
					break
				end
				used[following] = true
				local other = if following.a == vertex then following.b else following.a
				addPoints(if direction == 1 then chain else back, following, vertex, other)
				vertex = other
			end
			if direction == 1 then
				closed = vertex == first.a
			end
			for _, point in back do
				table.insert(chain, 1, point)
			end
		end
		table.insert(chains, { points = chain, closed = closed })
	end
	return chains
end

return Outline
