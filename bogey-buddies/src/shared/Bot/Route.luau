--!native
--!strict
--[[
	The way from the tee to the cup as the course designer drew it (`path` in the hole file).
	Bots and the solver use it to say how far along a ball is and where to aim next.

	Where the way leads through a portal or a cannon it jumps. Such a stretch counts as one stud and does not attract balls
	that happen to lie below it.
]]

local HoleData = require(script.Parent.Parent.Physics.HoleData)
local World = require(script.Parent.Parent.Physics.World)

export type Route = {
	points: { Vector3 },
	along: { number }, -- studs from the tee to each point, measured on the way
	jumps: { boolean }, -- the stretch after this point is a jump
	length: number,
}

-- Heights count more than distances on the floor, so a ball on a bridge is not taken for one under it.
local HEIGHT_WEIGHT = 2.5
-- Designers set a point every 3 to 5 studs; anything much longer that starts at a portal or cannon is a jump.
local JUMP_LENGTH = 9
local JUMP_REACH = 6

local dot, magnitude = vector.dot, vector.magnitude

local Route = {}

local function startsJump(world: World.World, point: Vector3): boolean
	for _, zone in world.zones do
		if zone.kind == HoleData.ZONE_PORTAL or zone.kind == HoleData.ZONE_CANNON then
			if magnitude(zone.pos - point) < JUMP_REACH then
				return true
			end
		end
	end
	return false
end

-- A hole without a path gets a straight line from the tee to the cup.
function Route.new(world: World.World, path: { { number } }?): Route
	local points: { Vector3 } = {}
	for _, p in path or {} do
		table.insert(points, Vector3.new(p[1], p[2], p[3]))
	end
	if #points < 2 then
		points = { world.data.tee, world.cupPos }
	end

	local along, jumps = { 0 }, {}
	for i = 1, #points - 1 do
		local length = magnitude(points[i + 1] - points[i])
		jumps[i] = length > JUMP_LENGTH and startsJump(world, points[i])
		along[i + 1] = along[i] + if jumps[i] then 1 else length
	end
	return { points = points, along = along, jumps = jumps, length = along[#along] }
end

-- How many studs of the way lie behind a ball here, and how far off the way it is.
function Route.locate(route: Route, pos: Vector3): (number, number)
	local points, along, jumps = route.points, route.along, route.jumps
	local best, bestAlong = math.huge, 0
	for i = 1, #points - 1 do
		local a = points[i]
		local ab = points[i + 1] - a
		local ap = pos - a
		local lengthSq = dot(ab, ab)
		local t = if lengthSq > 0 and not jumps[i] then math.clamp(dot(ap, ab) / lengthSq, 0, 1) else 0
		local off = ap - ab * t
		local height = off.Y * HEIGHT_WEIGHT
		local sq = off.X * off.X + off.Z * off.Z + height * height
		if sq < best then
			best = sq
			bestAlong = along[i] + (along[i + 1] - along[i]) * t
		end
	end
	local last = pos - points[#points]
	if dot(last, last) < best then
		return route.length, magnitude(last)
	end
	return bestAlong, math.sqrt(best)
end

-- Studs still to go from here.
function Route.remaining(route: Route, pos: Vector3): number
	local along, off = Route.locate(route, pos)
	return route.length - along + off * 0.5
end

-- The point of the way that lies this many studs from the tee.
function Route.point(route: Route, distance: number): Vector3
	local along, points = route.along, route.points
	for i = 1, #points - 1 do
		if distance <= along[i + 1] then
			if route.jumps[i] then
				return points[i]
			end
			local t = (distance - along[i]) / math.max(along[i + 1] - along[i], 1e-6)
			return points[i] + (points[i + 1] - points[i]) * math.max(t, 0)
		end
	end
	return points[#points]
end

-- The point this many studs further on, but never beyond the next portal or cannon: first one has to get into that.
function Route.ahead(route: Route, from: number, studs: number): Vector3
	local along = route.along
	for i, jump in route.jumps do
		if jump and along[i + 1] > from and along[i] < from + studs then
			return route.points[i]
		end
	end
	return Route.point(route, from + studs)
end

return Route
