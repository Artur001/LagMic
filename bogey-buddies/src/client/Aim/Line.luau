--!strict
--[[
	The aim line: a row of thick stitches on the floor, thinner and fainter with the distance, that wander towards the
	target. The parts are made once and moved, they are never destroyed.
]]

local Preview = require(script.Parent.Preview)
local Tint = require(script.Parent.Tint)

type Stitch = { thread: Part, edge: Part, shown: number }

type Data = {
	folder: Folder,
	stitches: { Stitch },
	parts: { BasePart },
	frames: { CFrame },
	visible: number, -- 0 to 1, fades
	phase: number,
	tint: number,
	inUse: number, -- stitches that are not completely see-through
}

local Line = {}
Line.__index = Line

export type Line = typeof(setmetatable({} :: Data, Line))

local START = 1.2 -- studs from the centre of the ball
local COUNT = 30
local TIGHT, WIDE = 1.5, 3.2 -- studs from stitch to stitch
local WANDER = 2.6 -- studs/s
local FADE_STEPS = 14
local HIDDEN = CFrame.new(0, 9000, 0)

local cross, normalize, magnitude = vector.cross, vector.normalize, vector.magnitude

local function piece(size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Size = size
	part.Color = color
	part.Material = material
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.CFrame = HIDDEN
	local mesh = Instance.new("SpecialMesh") -- the only way to a stretched ball without an upload
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

function Line.new(): Line
	local folder = Instance.new("Folder")
	folder.Name = "AimLine"
	local self = setmetatable(
		{
			folder = folder,
			stitches = {},
			parts = {},
			frames = table.create(COUNT * 2, HIDDEN),
			visible = 0,
			phase = 0,
			tint = -1,
			inUse = 0,
		} :: Data,
		Line
	)
	for i = 1, COUNT do
		local t = (i - 1) / (COUNT - 1)
		local width, length = 0.4 - 0.16 * t, 0.95 + 0.25 * t
		local thread = piece(Vector3.new(width, 0.14, length), Tint.PAPER, Enum.Material.Neon)
		local edge =
			piece(Vector3.new(width + 0.2, 0.1, length + 0.22), Tint.EDGE, Enum.Material.SmoothPlastic)
		thread.Parent, edge.Parent = folder, folder
		self.stitches[i] = { thread = thread, edge = edge, shown = 0 }
		self.parts[i * 2 - 1], self.parts[i * 2] = thread, edge
	end
	folder.Parent = workspace
	return self
end

local function show(self: Line, stitch: Stitch, amount: number)
	local step = math.floor(amount * FADE_STEPS + 0.5)
	if stitch.shown ~= step then
		self.inUse += (if step > 0 then 1 else 0) - (if stitch.shown > 0 then 1 else 0)
		stitch.shown = step
		local solid = step / FADE_STEPS
		stitch.thread.Transparency = 1 - solid
		stitch.edge.Transparency = 1 - solid * 0.55
	end
end

--[[
	Call every frame. `path` nil fades the line out. The path is turned around the ball from the direction it was
	worked out for to `yaw`.
]]
function Line.update(
	self: Line,
	dt: number,
	path: Preview.Path?,
	origin: Vector3,
	yaw: number,
	power: number,
	calm: boolean,
	eye: Vector3 -- the camera; a stitch right in front of it would fill the screen
)
	local wanted = path ~= nil and path.count > 1
	local speed = if wanted then 14 else 9
	self.visible += ((if wanted then 1 else 0) - self.visible) * (1 - math.exp(-speed * dt))
	if not wanted then
		if self.inUse > 0 then
			local fade = if self.visible < 0.04 then 0 else self.visible
			for _, stitch in self.stitches do
				if stitch.shown > 0 then
					show(self, stitch, math.min(stitch.shown / FADE_STEPS, fade))
				end
			end
		end
		return
	end
	local line = path :: Preview.Path

	local tint = math.floor(power * 24 + 0.5)
	if tint ~= self.tint then
		self.tint = tint
		local color = Tint.of(tint / 24)
		for _, stitch in self.stitches do
			stitch.thread.Color = color
		end
	end

	local points, normals, lengths, count = line.points, line.normals, line.lengths, line.count
	local total = line.total
	local gap = math.clamp((total - START) / COUNT, TIGHT, WIDE)
	if not calm then
		self.phase = (self.phase + dt * WANDER / gap) % 1
	end
	local angle = yaw - line.yaw
	local sin, cos = math.sin(angle), math.cos(angle)
	local centre = points[1]
	local shift = origin + centre
	local turned = math.abs(angle) > 1e-5
	local segment = 1
	local frames = self.frames
	for i, stitch in self.stitches do
		local at = START + (i - 1 + self.phase) * gap
		if at >= total then
			show(self, stitch, 0)
			frames[i * 2 - 1], frames[i * 2] = HIDDEN, HIDDEN
			continue
		end
		while segment < count - 1 and lengths[segment + 1] < at do
			segment += 1
		end
		local from, to = points[segment], points[segment + 1]
		local step = lengths[segment + 1] - lengths[segment]
		local t = if step > 1e-6 then (at - lengths[segment]) / step else 0
		local way = to - from
		local place = from + way * t - centre
		local up = normals[segment + 1]
		if turned then
			place = Vector3.new(place.X * cos + place.Z * sin, place.Y, place.Z * cos - place.X * sin)
			way = Vector3.new(way.X * cos + way.Z * sin, way.Y, way.Z * cos - way.X * sin)
			up = Vector3.new(up.X * cos + up.Z * sin, up.Y, up.Z * cos - up.X * sin)
		end
		local right = cross(way, up)
		if magnitude(right) < 1e-5 then
			right = Vector3.xAxis
		end
		right = normalize(right)
		local back = normalize(cross(right, up))
		local frame = CFrame.fromMatrix(shift + place, right, up, back)
		frames[i * 2 - 1] = frame
		frames[i * 2] = frame - up * 0.03
		-- Grows out of the ball, ends softly.
		local far = math.clamp((at / total - 0.3) / 0.7, 0, 1)
		local near = math.clamp((at - START + 0.4) / 0.9, 0, 1)
		local clear = math.clamp((magnitude(shift + place - eye) - 5) / 5, 0, 1)
		show(self, stitch, self.visible * near * clear * (1 - far * math.sqrt(far) * 0.94))
	end
	workspace:BulkMoveTo(self.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

return Line
