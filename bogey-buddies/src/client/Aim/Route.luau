--!strict
--[[
	Reads the lines that come with a hole: the best way from tee to cup, and the flight over the hole.
]]

local Route = {}

function Route.points(rows: { { number } }): { Vector3 }
	local points = {}
	for index, row in rows do
		points[index] = Vector3.new(row[1], row[2], row[3])
	end
	return points
end

--[[
	Where the hole goes on from a place: a point `reach` studs further along the way. Close to the end that is the cup.
	Height counts double, so that a bridge above the ball is not taken for its own lane.
]]
function Route.ahead(points: { Vector3 }, from: Vector3, reach: number): Vector3
	local best, bestIndex, bestT = math.huge, 1, 0
	for i = 1, #points - 1 do
		local a, along = points[i], points[i + 1] - points[i]
		local length = vector.dot(along, along)
		local t = if length > 1e-6 then math.clamp(vector.dot(from - a, along) / length, 0, 1) else 0
		local gap = from - (a + along * t)
		local distance = gap.X * gap.X + 4 * gap.Y * gap.Y + gap.Z * gap.Z
		if distance < best then
			best, bestIndex, bestT = distance, i, t
		end
	end
	local at = points[bestIndex] + (points[bestIndex + 1] - points[bestIndex]) * bestT
	local left = reach
	for i = bestIndex + 1, #points do
		local step = points[i] - at
		local length = vector.magnitude(step)
		if length >= left then
			return at + step * (left / length)
		end
		left -= length
		at = points[i]
	end
	return points[#points]
end

-- A smooth curve through the points, u from 0 to 1.
function Route.curve(points: { Vector3 }, u: number): Vector3
	local count = #points
	if count == 1 then
		return points[1]
	end
	local at = math.clamp(u, 0, 1) * (count - 1)
	local i = math.min(math.floor(at) + 1, count - 1)
	local t = at - (i - 1)
	local b, c = points[i], points[i + 1]
	local a = points[i - 1] or b * 2 - c
	local d = points[i + 2] or c * 2 - b
	return (
		b * 2
		+ (c - a) * t
		+ (a * 2 - b * 5 + c * 4 - d) * (t * t)
		+ (b * 3 - a - c * 3 + d) * (t * t * t)
	) / 2
end

return Route
