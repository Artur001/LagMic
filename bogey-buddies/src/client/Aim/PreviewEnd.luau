--!strict
--[[
	What stands at the end of the aim line. With the whole line it is a ghost of the ball with a face: it smiles when the
	shot goes in, looks calm when the ball just stops there, and looks surprised, with a drop beside it, when the ball would
	get lost. With the short line for people who want no help it is the point of an arrow.
]]

local Draw = require(script.Parent.Draw)
local Preview = require(script.Parent.Preview)
local Tint = require(script.Parent.Tint)

type Data = {
	carrier: Part,
	sign: BillboardGui,
	scale: UIScale,
	body: Frame,
	smile: Frame,
	flat: Frame,
	round: Frame,
	drop: Frame,
	wings: { BasePart }, -- of the arrow
	frames: { CFrame },
	ending: Preview.Ending?,
	shown: number, -- 0 to 1
	arrow: boolean,
	time: number,
}

local PreviewEnd = {}
PreviewEnd.__index = PreviewEnd

export type PreviewEnd = typeof(setmetatable({} :: Data, PreviewEnd))

local FACE = 100 -- the drawing is made on a square of this size
local BODY = { Sink = "FFE14D", Rest = "FFF8EA", Lost = "BFE6FF", Cut = "FFF8EA" }
local HIDDEN = CFrame.new(0, 9000, 0)
local JUMP_TIME = 0.8

local function part(name: string): Part
	local new = Instance.new("Part")
	new.Name = name
	new.Anchored = true
	new.CanCollide = false
	new.CanTouch = false
	new.CanQuery = false
	new.CastShadow = false
	new.CFrame = HIDDEN
	return new
end

local function at(x: number, y: number): UDim2
	return UDim2.fromScale(x / FACE, y / FACE)
end

function PreviewEnd.new(parent: Instance): PreviewEnd
	local carrier = part("GhostBall")
	carrier.Transparency = 1
	carrier.Size = Vector3.one
	local sign = Instance.new("BillboardGui")
	sign.Name = "Face"
	-- As large as the ball, and never so small that nobody can see the face.
	sign.Size = UDim2.new(1.25, 16, 1.25, 16)
	sign.AlwaysOnTop = true
	sign.LightInfluence = 0
	sign.Enabled = false
	sign.Adornee = carrier
	local holder = Draw.frame(sign, { clear = true })
	local scale = Instance.new("UIScale")
	scale.Parent = holder
	local body = Draw.frame(holder, { size = at(82, 82), round = math.huge, layer = 1 })
	body.Name = "Body"
	body.BackgroundTransparency = 0.18
	Draw.stroke(body, Tint.EDGE, 2.5)
	for side = -1, 1, 2 do
		Draw.frame(holder, {
			at = at(50 + side * 14, 43),
			size = at(9, 15),
			round = math.huge,
			color = Tint.EDGE,
			layer = 3,
		})
	end
	-- The lower half of a disc is a laughing mouth.
	local smile = Draw.frame(holder, { clear = true, at = at(50, 65), size = at(38, 19), layer = 3 })
	smile.Name = "Smile"
	smile.ClipsDescendants = true
	Draw.frame(smile, {
		at = UDim2.fromScale(0.5, 0),
		size = UDim2.fromScale(1, 2),
		round = math.huge,
		color = Tint.EDGE,
	})
	local flat = Draw.frame(
		holder,
		{ at = at(50, 63), size = at(22, 6), round = math.huge, color = Tint.EDGE, layer = 3 }
	)
	flat.Name = "Calm"
	local round = Draw.frame(
		holder,
		{ at = at(50, 66), size = at(13, 16), round = math.huge, color = Tint.EDGE, layer = 3 }
	)
	round.Name = "Oh"
	local drop = Draw.frame(holder, { clear = true, at = at(90, 20), size = at(34, 34), layer = 4 })
	drop.Name = "Drop"
	local tip = Draw.frame(drop, {
		at = UDim2.fromScale(0.5, 0.36),
		size = UDim2.fromScale(0.5, 0.5),
		rotation = 45,
		color = Color3.fromHex("2F9BE0"),
	})
	Draw.stroke(tip, Tint.EDGE, 2)
	local belly = Draw.frame(drop, {
		at = UDim2.fromScale(0.5, 0.58),
		size = UDim2.fromScale(0.74, 0.74),
		round = math.huge,
		color = Color3.fromHex("2F9BE0"),
		layer = 2,
	})
	Draw.stroke(belly, Tint.EDGE, 2)
	sign.Parent = carrier
	carrier.Parent = parent

	local wings: { BasePart } = {}
	for index = 1, 2 do
		local wing = part("ArrowTip")
		wing.Size = Vector3.new(0.4, 0.14, 1.5)
		wing.Material = Enum.Material.Neon
		wing.Transparency = 1
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = wing
		wing.Parent = parent
		wings[index] = wing
	end
	return setmetatable(
		{
			carrier = carrier,
			sign = sign,
			scale = scale,
			body = body,
			smile = smile,
			flat = flat,
			round = round,
			drop = drop,
			wings = wings,
			frames = { HIDDEN, HIDDEN },
			ending = nil,
			shown = 0,
			arrow = false,
			time = 0,
		} :: Data,
		PreviewEnd
	)
end

local function wear(self: PreviewEnd, ending: Preview.Ending)
	if self.ending ~= ending then
		self.ending = ending
		self.time = 0
		self.body.BackgroundColor3 = Color3.fromHex(BODY[ending])
		self.smile.Visible = ending == "Sink"
		self.flat.Visible = ending == "Rest" or ending == "Cut"
		self.round.Visible = ending == "Lost"
		self.drop.Visible = ending == "Lost"
	end
end

local function turned(point: Vector3, centre: Vector3, angle: number): Vector3
	local offset = point - centre
	local sin, cos = math.sin(angle), math.cos(angle)
	return centre + Vector3.new(offset.X * cos + offset.Z * sin, offset.Y, offset.Z * cos - offset.X * sin)
end

local function pointArrow(
	self: PreviewEnd,
	path: Preview.Path,
	origin: Vector3,
	angle: number,
	colour: Color3
)
	local count = path.count
	local tip = turned(path.points[count], path.points[1], angle)
	local before = turned(path.points[count - 1], path.points[1], angle)
	local up = path.normals[count]
	local way = tip - before
	local frame = CFrame.lookAt(origin + tip, origin + tip + way, up)
	for index, wing in self.wings do
		local side = if index == 1 then 1 else -1
		self.frames[index] = frame * CFrame.Angles(0, side * math.rad(38), 0) * CFrame.new(0, 0, 0.6)
		wing.Color = colour
	end
	workspace:BulkMoveTo(self.wings, self.frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function showArrow(self: PreviewEnd, on: boolean)
	if self.arrow ~= on then
		self.arrow = on
		for _, wing in self.wings do
			wing.Transparency = if on then 0 else 1
		end
	end
end

--[[
	Call every frame. `path` nil hides everything. `whole`: the path goes on until the ball stops. The path is turned from
	the direction it was worked out for to `yaw`, as the line is.
]]
function PreviewEnd.update(
	self: PreviewEnd,
	dt: number,
	path: Preview.Path?,
	whole: boolean,
	short: boolean,
	origin: Vector3,
	yaw: number,
	power: number,
	calm: boolean
)
	local ready = path ~= nil and path.count > 1
	showArrow(self, ready and short)
	if ready and short then
		local arrow = path :: Preview.Path
		pointArrow(self, arrow, origin, yaw - arrow.yaw, Tint.of(power))
	end
	local ghost = ready and whole
	local shown = math.clamp(self.shown + (if ghost then dt else -dt) * 7, 0, 1)
	if shown ~= self.shown then
		self.shown = shown
		self.sign.Enabled = shown > 0
		self.scale.Scale = math.max(shown, 0.01)
	end
	if not ghost then
		return
	end
	local line = path :: Preview.Path
	wear(self, line.ending)
	self.time += dt
	local lift = 0
	if line.ending == "Sink" then
		-- Hops above the cup: happy, and the flag does not cover it.
		lift = 1 + if calm then 0 else 0.7 * math.abs(math.sin(self.time / JUMP_TIME * math.pi))
	end
	self.carrier.CFrame =
		CFrame.new(origin + turned(line.stop, line.points[1], yaw - line.yaw) + Vector3.new(0, lift, 0))
end

return PreviewEnd
