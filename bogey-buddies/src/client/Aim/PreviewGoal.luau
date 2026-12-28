--!strict
--[[
	"There it goes": a round sign with a flag that hops above the cup and points at it. For newcomers and for players with
	a lot of help, so that nobody has to read or ask where the ball belongs.

	Where the interface lies over the place above the cup, the sign goes to the side or below, its nose always at the cup.
	In a headset nothing lies over the picture, there it is a sign in the world.
]]

local Device = require(script.Parent.Parent.Device)
local Draw = require(script.Parent.Draw)
local Overlay = require(script.Parent.Overlay)
local Room = require(script.Parent.Room)
local Tint = require(script.Parent.Tint)
local View = require(script.Parent.View)

type Data = {
	overlay: Overlay.Overlay,
	sign: Frame, -- its middle is the middle of the round plate
	nose: Frame,
	dots: { Frame }, -- lead from the nose to the cup when the sign has to stand further away
	carrier: Part?, -- in a headset
	billboard: BillboardGui?,
	shown: boolean,
	time: number,
	choice: number, -- which of PLACES
	extra: number, -- units further away from the cup than usual
	angle: number, -- where the sign is seen from the cup, glides to the chosen place
	reach: number,
}

local PreviewGoal = {}
PreviewGoal.__index = PreviewGoal

export type PreviewGoal = typeof(setmetatable({} :: Data, PreviewGoal))

local PLATE, NOSE = 42, 19 -- the plate, and how far from its middle the nose is
local TIP = 37 -- from the middle of the plate to the point of the nose
local HALF = PLATE / 2 + 3 -- with the edge
local GAP = 7 -- units between the cup and the nose
local HOP, HOP_TIME = 13, 0.9
-- Tried one after the other: above, to the sides, below; radians clockwise from the right.
local UP = -math.pi / 2
local PLACES = { UP, UP + 0.75, UP - 0.75, 0, math.pi, 0.8, math.pi - 0.8, math.pi / 2 }
-- When the cup itself lies behind the interface, the sign has to go further away.
local EXTRAS = { 0, 20, 40, 60, 80 }
local DOT, DOT_EVERY = 9, 15
local GLIDE = 9
-- In a headset, in studs.
local ABOVE, HOP_STUDS = 3.2, 0.9
local BILLBOARD = Vector2.new(PLATE + 8, 62)

local function draw(parent: Instance): (Frame, Frame)
	local sign = Draw.frame(parent, { clear = true, size = UDim2.fromOffset(PLATE, PLATE), layer = 3 })
	sign.Name = "GoalSign"
	local nose = Draw.frame(sign, { size = UDim2.fromOffset(22, 22), round = 5, rotation = 45, layer = 1 })
	Draw.stroke(nose, Tint.EDGE, 3)
	local plate = Draw.frame(sign, { round = math.huge, layer = 2 })
	Draw.stroke(plate, Tint.EDGE, 3)
	Draw.frame(plate, {
		size = UDim2.fromOffset(4, 24),
		at = UDim2.new(0.5, -6, 0.5, 0),
		color = Tint.EDGE,
		round = 2,
		layer = 3,
	})
	Draw.frame(plate, {
		size = UDim2.fromOffset(17, 12),
		at = UDim2.new(0.5, 3, 0.5, -6),
		color = Color3.fromHex("E4572E"),
		round = 3,
		layer = 3,
	})
	return sign, nose
end

-- `parent`: where things of the world go.
function PreviewGoal.new(overlay: Overlay.Overlay, parent: Instance): PreviewGoal
	local carrier: Part?, billboard: BillboardGui? = nil, nil
	local place: Instance = overlay.root
	if Device.vr then
		local part = Instance.new("Part")
		part.Name = "Goal"
		part.Anchored = true
		part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
		part.Transparency = 1
		part.Size = Vector3.one
		local gui = Instance.new("BillboardGui")
		gui.Name = "Sign"
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.Enabled = false
		gui.Adornee = part
		gui.Parent = part
		part.Parent = parent
		carrier, billboard, place = part, gui, gui
	end
	local sign, nose = draw(place)
	local dots: { Frame } = {}
	for index = 1, if billboard then 0 else EXTRAS[#EXTRAS] // DOT_EVERY do
		local dot =
			Draw.frame(overlay.root, { size = UDim2.fromOffset(DOT, DOT), round = math.huge, layer = 2 })
		dot.Name = "GoalDot"
		dot.Visible = false
		Draw.stroke(dot, Tint.EDGE, 2.5)
		dots[index] = dot
	end
	if billboard then
		sign.Position = UDim2.new(0.5, 0, 0, PLATE / 2 + 3)
		nose.Position = UDim2.new(0.5, 0, 0.5, NOSE)
	else
		sign.Visible = false
	end
	return setmetatable(
		{
			overlay = overlay,
			sign = sign,
			nose = nose,
			dots = dots,
			carrier = carrier,
			billboard = billboard,
			shown = false,
			time = 0,
			choice = 0,
			extra = 0,
			angle = UP,
			reach = 0,
		} :: Data,
		PreviewGoal
	)
end

-- From the cup to the middle of the plate. The cup is seen from the side, so it is wider than high.
local function distance(angle: number, cupWidth: number, extra: number): number
	return GAP + TIP + cupWidth * math.abs(math.cos(angle)) + extra
end

-- Whether the sign has room at this place, from its nose to the highest point of its hop.
local function fits(x: number, y: number, angle: number, cupWidth: number, extra: number): boolean
	local near = distance(angle, cupWidth, extra)
	local cos, sin = math.cos(angle), math.sin(angle)
	local tipX, tipY = (near - TIP) * cos, (near - TIP) * sin
	local farX, farY = (near + HOP) * cos, (near + HOP) * sin
	return Room.free(
		x + math.min(tipX, near * cos - HALF, farX - HALF),
		y + math.min(tipY, near * sin - HALF, farY - HALF),
		x + math.max(tipX, near * cos + HALF, farX + HALF),
		y + math.max(tipY, near * sin + HALF, farY + HALF)
	)
end

local function choose(self: PreviewGoal, x: number, y: number, cupWidth: number)
	local current = PLACES[self.choice]
	if current and fits(x, y, current, cupWidth, self.extra) then
		return -- does not jump about while the camera turns
	end
	for _, extra in EXTRAS do
		for choice, angle in PLACES do
			if fits(x, y, angle, cupWidth, extra) then
				self.choice, self.extra = choice, extra
				return
			end
		end
	end
	self.choice, self.extra = #PLACES, 0
end

function PreviewGoal.hide(self: PreviewGoal)
	if self.shown then
		self.shown, self.choice = false, 0
		self.sign.Visible = self.billboard ~= nil
		for _, dot in self.dots do
			dot.Visible = false
		end
		if self.billboard then
			self.billboard.Enabled = false
		end
	end
end

--[[
	Call every frame while the sign is wanted. `cup` is its place in the world; `x`, `y` where it is on the screen and
	`cupWidth` half as wide as it looks there, all three in units of the overlay.
]]
function PreviewGoal.update(
	self: PreviewGoal,
	dt: number,
	cup: Vector3,
	x: number,
	y: number,
	cupWidth: number,
	calm: boolean
)
	local appears = not self.shown
	if appears then
		self.shown, self.time = true, 0
	elseif not calm then
		self.time = (self.time + dt) % HOP_TIME
	end
	local hop = if calm then 0 else math.sin(math.pi * self.time / HOP_TIME)
	local carrier, billboard = self.carrier, self.billboard
	if carrier and billboard then
		if appears then
			local scale = self.overlay.scale
			billboard.Size = UDim2.fromOffset(BILLBOARD.X * scale, BILLBOARD.Y * scale)
			billboard.Enabled = true
		end
		if appears or not calm then
			carrier.CFrame = CFrame.new(cup + Vector3.new(0, ABOVE + HOP_STUDS * hop, 0))
		end
		return
	end

	Room.look(self.overlay)
	choose(self, x, y, cupWidth)
	local wanted = PLACES[self.choice]
	local reach = distance(wanted, cupWidth, self.extra)
	if appears or calm then
		self.angle, self.reach = wanted, reach
		self.sign.Visible = true
	else
		local step = 1 - math.exp(-GLIDE * dt)
		self.angle += View.turn(self.angle, wanted) * step
		self.reach += (reach - self.reach) * step
	end
	local cos, sin = math.cos(self.angle), math.sin(self.angle)
	local away = self.reach + HOP * hop
	self.sign.Position = UDim2.fromOffset(math.round(x + cos * away), math.round(y + sin * away))
	self.nose.Position = UDim2.new(0.5, -cos * NOSE, 0.5, -sin * NOSE)
	self.nose.Rotation = math.deg(self.angle) + 45
	-- They lie still between the cup and the lowest point of the hop.
	local first = distance(self.angle, cupWidth, 0) - TIP
	for index, dot in self.dots do
		local way = first + (index - 1) * DOT_EVERY
		local needed = way + DOT <= self.reach - TIP
		if dot.Visible ~= needed then
			dot.Visible = needed
		end
		if needed then
			dot.Position = UDim2.fromOffset(math.round(x + cos * way), math.round(y + sin * way))
		end
	end
end

return PreviewGoal
