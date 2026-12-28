--!strict
--[[
	Scenery that stands between the camera and the ball becomes see-through, gently, and comes back afterwards.

	Scenery takes no part in raycasts, so this looks at the boxes of everything big enough to hide a ball, a third of
	them each frame. A prop always fades as a whole; half a windmill looks broken. The lane never does: the camera stays
	above it (SightLine), and a ball on nothing cannot be aimed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.Content)
local HoleBuilder = require(script.Parent.Parent.World.HoleBuilder)
local Quality = require(script.Parent.Parent.Quality)

-- A round room that is open to the front (-Z): only the back half has a wall. Whoever looks in or is in it sees it all.
type Cave = { middle: CFrame, radii: Vector3 }

type Group = {
	parts: { BasePart },
	small: boolean, -- a prop: fades even while the ball is inside its box, for example in a tunnel
	cave: Cave?,
	hit: boolean,
	seen: number, -- when it was in the way last
	target: number,
	amount: number,
	written: number,
}

type Entry = { part: BasePart, group: Group, half: Vector3, radius: number }

type Data = {
	built: HoleBuilder.BuiltHole,
	entries: { Entry },
	groups: { Group },
	rails: Group,
	known: { [BasePart]: boolean },
	cursor: number,
	looked: number, -- when the hole was searched for parts last
	complete: boolean,
	hidden: boolean, -- something was in the way in the last round
}

local SeeThrough = {}
SeeThrough.__index = SeeThrough

export type SeeThrough = typeof(setmetatable({} :: Data, SeeThrough))

local FADE, RAIL_FADE = 0.78, 0.6
-- Out of the way at once, and back without haste: along a row of posts, or a rail that winds, nothing must blink.
local AWAY, BACK = 9, 5
local LINGER = 0.5 -- seconds that something stays see-through after it was in the way
-- Only things at least this big hide a ball.
local LARGE, WIDE = 2, 0.9
-- Wider things stand around the whole hole, like the rim of the bath tub: camera and ball are always in their box.
local AROUND = 120
-- Boxes are bigger than what is in them.
local MESH_SHARE, ROUND_SHARE = 0.8, 0.85
local CAVE_EDGE = -0.2 -- the wall of a cave reaches a little further to the front than half way round
local SEARCH_EVERY = 1
local CROWD_REACH, CROWD_STEP = 26, 6 -- studs around the place, and between the lines to it
-- Something this close to the camera, up to about 55 degrees beside the middle, fills much of the picture.
local CROWD_CLOSE, CROWD_ASIDE, CROWD_LOOM = 8, 0.57, 5

local dot, magnitude, abs = vector.dot, vector.magnitude, vector.abs

local function newGroup(small: boolean, cave: Cave?): Group
	return {
		parts = {},
		small = small,
		cave = cave,
		hit = false,
		seen = -math.huge,
		target = 0,
		amount = 0,
		written = 0,
	}
end

local function caveOf(marker: HoleBuilder.PropMarker): Cave?
	local cave = Content.prop(marker.prop).cave
	return if cave
		then {
			middle = marker.cframe * CFrame.new(cave[1], cave[2], cave[3]),
			radii = Vector3.new(cave[4], cave[5], cave[6]),
		}
		else nil
end

function SeeThrough.new(built: HoleBuilder.BuiltHole): SeeThrough
	return setmetatable(
		{
			built = built,
			entries = {},
			groups = {},
			rails = newGroup(false),
			known = {},
			cursor = 0,
			looked = -math.huge,
			complete = false,
			hidden = false,
		} :: Data,
		SeeThrough
	)
end

function SeeThrough._add(self: SeeThrough, part: BasePart, group: Group)
	if self.known[part] or part.Transparency > 0.8 then
		return
	end
	self.known[part] = true
	table.insert(group.parts, part)
	local size = part.Size
	local largest = math.max(size.X, size.Y, size.Z)
	local middle = size.X + size.Y + size.Z - largest - math.min(size.X, size.Y, size.Z)
	if largest < LARGE or middle < WIDE or middle > AROUND then
		return -- fades with its prop, but hides nothing
	end
	local share = 1
	if part:IsA("MeshPart") then
		share = MESH_SHARE
	elseif part:IsA("Part") and part.Shape ~= Enum.PartType.Block then
		share = ROUND_SHARE
	end
	local half = size * (share / 2)
	table.insert(self.entries, { part = part, group = group, half = half, radius = magnitude(half) })
end

-- Finds the parts of the hole that are there by now. It is built bit by bit while people play already.
function SeeThrough._search(self: SeeThrough)
	local built = self.built
	self.complete = built.done
	for _, marker in built.props do
		local group: Group? = nil
		for _, part in marker.model:GetDescendants() do
			if part:IsA("BasePart") and not self.known[part] then
				if not group then
					group = newGroup(true, caveOf(marker))
					table.insert(self.groups, group :: Group)
				end
				self:_add(part, group :: Group)
			end
		end
	end
	for _, batch in built.model:GetChildren() do
		for _, part in batch:GetChildren() do
			if part:IsA("BasePart") and not self.known[part] then
				if part:IsA("MeshPart") and string.find(part.Name, "rail") then
					self.known[part] = true
					table.insert(self.rails.parts, part)
				elseif string.find(part.Name, "deck%d") or string.find(part.Name, "inlay") then
					self.known[part] = true
				else
					local group = newGroup(false)
					self:_add(part, group)
					if #group.parts > 0 then
						table.insert(self.groups, group)
					end
				end
			end
		end
	end
end

-- Does the line cut the box? `inside` counts lines that start in it.
local function cuts(frame: CFrame, half: Vector3, from: Vector3, to: Vector3, inside: boolean): boolean
	local a, b = frame:PointToObjectSpace(from), frame:PointToObjectSpace(to)
	if not inside then
		local over = abs(a) - half
		if over.X <= 0 and over.Y <= 0 and over.Z <= 0 then
			return false
		end
	end
	local way = b - a
	local first, last = 0, 1
	for axis = 1, 3 do
		local start, step, reach
		if axis == 1 then
			start, step, reach = a.X, way.X, half.X
		elseif axis == 2 then
			start, step, reach = a.Y, way.Y, half.Y
		else
			start, step, reach = a.Z, way.Z, half.Z
		end
		if math.abs(step) < 1e-6 then
			if math.abs(start) > reach then
				return false
			end
		else
			local enter, leave = (-reach - start) / step, (reach - start) / step
			if enter > leave then
				enter, leave = leave, enter
			end
			first, last = math.max(first, enter), math.min(last, leave)
			if first > last then
				return false
			end
		end
	end
	return true
end

-- Does the line go through the wall of the cave?
local function cutsWall(cave: Cave, from: Vector3, to: Vector3): boolean
	local a = cave.middle:PointToObjectSpace(from) / cave.radii
	local way = cave.middle:PointToObjectSpace(to) / cave.radii - a
	local square, along = dot(way, way), dot(a, way)
	local root = along * along - square * (dot(a, a) - 1)
	if square < 1e-6 or root <= 0 then
		return false
	end
	for side = -1, 1, 2 do
		local share = (side * math.sqrt(root) - along) / square -- of the line, where it meets the round shape
		if share > 0 and share < 1 and a.Z + way.Z * share > CAVE_EDGE then
			return true
		end
	end
	return false
end

-- Is this thing, which stands at `frame`, between the two places? `inside` as for `cuts`.
local function between(entry: Entry, frame: CFrame, from: Vector3, to: Vector3, inside: boolean): boolean
	local way, away = to - from, frame.Position - from
	local near = math.clamp(dot(away, way) / math.max(dot(way, way), 1e-6), 0, 1)
	if magnitude(away - way * near) >= entry.radius then
		return false
	end
	local cave = entry.group.cave
	return if cave then cutsWall(cave, from, to) else cuts(frame, entry.half, from, to, inside)
end

local function show(group: Group, dt: number)
	local target = group.target
	if group.written == target then
		return
	end
	local speed = if target > group.amount then AWAY else BACK
	local amount = group.amount + (target - group.amount) * (1 - math.exp(-speed * dt))
	if math.abs(target - amount) < 0.02 then
		amount = target
	end
	group.amount = amount
	if amount == target or math.abs(amount - group.written) > 0.03 then
		group.written = amount
		for _, part in group.parts do
			part.LocalTransparencyModifier = amount
		end
	end
end

-- How much a thing right in front of the lens fills the picture of a camera that looks this way, up to CROWD_LOOM.
local function looms(entry: Entry, frame: CFrame, eye: Vector3, look: Vector3): number
	if entry.group.cave or magnitude(frame.Position - eye) > CROWD_CLOSE + entry.radius then
		return 0
	end
	local at = frame:PointToObjectSpace(eye)
	local way = at:Max(-entry.half):Min(entry.half) - at -- to its closest point
	local distance = magnitude(way)
	if distance >= CROWD_CLOSE then
		return 0
	elseif distance > 0.01 and dot(frame:VectorToWorldSpace(way), look) < CROWD_ASIDE * distance then
		return 0
	end
	return CROWD_LOOM * (1 - distance / CROWD_CLOSE)
end

--[[
	Returns a function that tells how much is in the picture before `star`, over its whole width, while a camera that shows it
	goes along a way, a way being a few places of the camera. That takes a moment: ask for a few ways in a frame, not for all.
]]
function SeeThrough.crowdAround(self: SeeThrough, star: Vector3): (way: { Vector3 }) -> number
	local near: { { entry: Entry, frame: CFrame } } = {}
	for _, entry in self.entries do
		local frame = entry.part.CFrame
		if magnitude(frame.Position - star) < CROWD_REACH + entry.radius then
			table.insert(near, { entry = entry, frame = frame })
		end
	end
	return function(way)
		local count = 0
		for _, eye in way do
			local look = (star - eye).Unit
			local side = look:Cross(Vector3.yAxis).Unit * CROWD_STEP
			for _, thing in near do
				count += looms(thing.entry, thing.frame, eye, look)
			end
			for across = -2, 2 do
				local to = star + side * across
				for _, thing in near do
					if between(thing.entry, thing.frame, eye, to, true) then
						count += 1
					end
				end
			end
		end
		return count
	end
end

--[[
	Call every frame with the line from the ball to the camera, or without one when no ball has to be seen.
	`rail`: a low rail hides the ball (SightLine knows that).
]]
function SeeThrough.update(self: SeeThrough, dt: number, ball: Vector3?, camera: Vector3, rail: boolean)
	local time = os.clock()
	if not self.complete and time - self.looked > SEARCH_EVERY then
		self.looked = time
		self:_search()
	end
	local entries, groups = self.entries, self.groups
	if ball and #entries > 0 then
		local share = if Quality.level == 1 then 6 else 3
		local last = math.min(self.cursor + math.ceil(#entries / share), #entries)
		for i = self.cursor + 1, last do
			local entry = entries[i]
			local group = entry.group
			if not group.hit and between(entry, entry.part.CFrame, ball, camera, group.small) then
				group.hit = true
			end
		end
		self.cursor = last
		if last >= #entries then
			self.cursor = 0
			self.hidden = false
			for _, group in groups do
				if group.hit then
					self.hidden = true
					group.seen = time
				end
				group.target = if time - group.seen < LINGER then FADE else 0
				group.hit = false
			end
		end
	elseif not ball then
		self.hidden = false
		for _, group in groups do
			group.target = 0
		end
	end
	for _, group in groups do
		show(group, dt)
	end
	local rails = self.rails
	if rail and ball then
		rails.seen = time
	end
	rails.target = if ball and time - rails.seen < LINGER then RAIL_FADE else 0
	show(rails, dt)
end

return SeeThrough
