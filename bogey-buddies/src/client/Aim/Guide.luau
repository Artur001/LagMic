--!strict
--[[
	Shows a newcomer once how to shoot: a hand (or a mouse) that takes the ball, pulls back and lets go, over and over,
	while the real aim line and ring answer. `power` is what the line should show meanwhile.
]]

local Draw = require(script.Parent.Draw)
local Tint = require(script.Parent.Tint)

export type Device = "Touch" | "Mouse" | "Keys" | "Gamepad"

type Data = {
	holder: Frame,
	hand: Frame,
	mouse: Frame,
	pad: Frame,
	space: Frame,
	cap: Frame,
	stick: Frame,
	scales: { UIScale },
	sign: TextLabel,
	device: Device?,
	time: number,
	power: number, -- 0 to 1
	running: boolean,
}

local Guide = {}
Guide.__index = Guide

export type Guide = typeof(setmetatable({} :: Data, Guide))

local WORDS: { [Device]: string } = {
	Touch = "Touch the ball, pull back, let go!",
	Mouse = "Hold the button, pull back, let go!",
	Keys = "Hold the space bar, let go to hit!",
	Gamepad = "Hold the button, pull the stick back, let go of the button!",
}
-- Seconds of one round: come, take, pull, wait, let go, pause.
local COME, TAKE, PULL, WAIT, LEAVE, LOOP = 0.35, 0.6, 1.5, 2, 2.25, 3.1
local STRENGTH = 0.55
local GLOVE, SHADE = Color3.fromHex("FFFFFF"), Color3.fromHex("DDE6F2")

-- A soft glove that points up; the tip of the finger is at the middle of its holder.
local function buildHand(parent: Instance): Frame
	local holder =
		Draw.frame(parent, { clear = true, size = UDim2.fromOffset(10, 10), rotation = -14, layer = 5 })
	local function shape(
		x: number,
		y: number,
		width: number,
		height: number,
		round: number,
		turn: number,
		layer: number
	)
		local at, size = UDim2.new(0.5, x, 0.5, y), UDim2.fromOffset(width, height)
		-- The outlines lie below all shapes, so that together they look like one.
		Draw.frame(holder, {
			at = at,
			size = size + UDim2.fromOffset(7, 7),
			round = round + 3,
			rotation = turn,
			color = Tint.EDGE,
			layer = 1,
		})
		Draw.frame(
			holder,
			{ at = at, size = size, round = round, rotation = turn, color = GLOVE, layer = layer }
		)
	end
	shape(0, 24, 18, 56, 9, 0, 2) -- pointing finger
	shape(17, 45, 16, 26, 8, 4, 2)
	shape(32, 49, 15, 24, 7, 8, 2)
	shape(-16, 62, 17, 38, 8, -38, 2) -- thumb
	shape(14, 70, 48, 44, 15, 0, 3) -- back of the hand
	Draw.frame(holder, {
		at = UDim2.new(0.5, 14, 0.5, 98),
		size = UDim2.fromOffset(50, 18),
		round = 7,
		color = Tint.EDGE,
		layer = 3,
	})
	Draw.frame(holder, {
		at = UDim2.new(0.5, 14, 0.5, 98),
		size = UDim2.fromOffset(43, 11),
		round = 5,
		color = Color3.fromHex("FF7A59"),
		layer = 4,
	})
	for _, x in { 10, 21 } do
		Draw.frame(holder, {
			at = UDim2.new(0.5, x, 0.5, 64),
			size = UDim2.fromOffset(3, 15),
			round = 1,
			color = SHADE,
			layer = 4,
		})
	end
	return holder
end

local function buildMouse(parent: Instance): Frame
	local holder = Draw.frame(parent, { clear = true, size = UDim2.fromOffset(46, 66), layer = 5 })
	local body = Draw.frame(holder, { round = 22, color = GLOVE, layer = 1 })
	Draw.stroke(body, Tint.EDGE, 3.5)
	Draw.frame(holder, {
		size = UDim2.fromOffset(17, 22),
		at = UDim2.new(0.5, -10, 0, 17),
		round = 8,
		color = Color3.fromHex("FF7A59"),
		layer = 2,
	})
	Draw.frame(
		holder,
		{ size = UDim2.fromOffset(3, 28), at = UDim2.new(0.5, 0, 0, 15), color = Tint.EDGE, layer = 2 }
	)
	Draw.frame(
		holder,
		{ size = UDim2.fromOffset(42, 3), at = UDim2.new(0.5, 0, 0, 30), color = Tint.EDGE, layer = 2 }
	)
	return holder
end

-- A stick that is pulled down while the lowest button is held. Returns the sign and the part that moves.
local function buildPad(parent: Instance): (Frame, Frame)
	local holder = Draw.frame(parent, { clear = true, size = UDim2.fromOffset(120, 64), layer = 5 })
	local base = Draw.frame(holder, {
		size = UDim2.fromOffset(58, 58),
		at = UDim2.new(0, 30, 0.5, 0),
		round = math.huge,
		color = Tint.EDGE,
	})
	Draw.stroke(base, GLOVE, 3)
	local stick = Draw.frame(holder, {
		size = UDim2.fromOffset(38, 38),
		at = UDim2.new(0, 30, 0.5, 0),
		round = math.huge,
		color = GLOVE,
		layer = 2,
	})
	Draw.stroke(stick, SHADE, 3)
	for index, spot in { { 0, 17 }, { 17, 0 }, { 0, -17 }, { -17, 0 } } do
		local dot = Draw.frame(holder, {
			size = UDim2.fromOffset(18, 18),
			at = UDim2.new(1, -30 + spot[1], 0.5, spot[2]),
			round = math.huge,
			color = if index == 1 then Color3.fromHex("6DD96A") else GLOVE,
		})
		Draw.stroke(dot, Tint.EDGE, 3)
	end
	return holder, stick
end

-- A long key that goes down. Returns the sign and the part that moves.
local function buildSpace(parent: Instance): (Frame, Frame)
	local holder = Draw.frame(parent, { clear = true, size = UDim2.fromOffset(170, 48), layer = 5 })
	Draw.stroke(Draw.frame(holder, { round = 12, color = SHADE }), Tint.EDGE, 3.5)
	local cap = Draw.frame(holder, { round = 12, color = GLOVE, layer = 2 })
	Draw.stroke(cap, Tint.EDGE, 3.5)
	Draw.frame(cap, {
		size = UDim2.fromOffset(74, 7),
		at = UDim2.fromScale(0.5, 0.6),
		round = 3,
		color = Color3.fromHex("FF7A59"),
		layer = 3,
	})
	return holder, cap
end

function Guide.new(parent: Instance): Guide
	local holder = Draw.frame(parent, { clear = true, layer = 4 })
	holder.Name = "Guide"
	holder.Visible = false
	local hand, mouse = buildHand(holder), buildMouse(holder)
	local pad, stick = buildPad(holder)
	local space, cap = buildSpace(holder)
	local scales = {}
	for index, thing in { hand, mouse } do
		local scale = Instance.new("UIScale")
		scale.Parent = thing
		scales[index] = scale
	end

	local sign = Draw.text(holder, "", 21, { size = UDim2.fromOffset(0, 44), color = Tint.EDGE })
	sign.Name = "Sign"
	sign.AutomaticSize = Enum.AutomaticSize.X
	sign.BackgroundColor3 = Tint.PAPER
	sign.BackgroundTransparency = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = sign
	Draw.stroke(sign, Tint.EDGE, 3)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 20), UDim.new(0, 20)
	padding.Parent = sign
	return setmetatable(
		{
			holder = holder,
			hand = hand,
			mouse = mouse,
			pad = pad,
			space = space,
			cap = cap,
			stick = stick,
			scales = scales,
			sign = sign,
			device = nil,
			time = 0,
			power = 0,
			running = false,
		} :: Data,
		Guide
	)
end

local function smooth(from: number, to: number, time: number): number
	local t = math.clamp((time - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)
end

function Guide.stop(self: Guide)
	if self.running then
		self.running = false
		self.power = 0
		self.holder.Visible = false
	end
end

-- Call every frame while help is wanted. x, y: the ball on the whole screen; `pull`: px of a full pull.
function Guide.update(
	self: Guide,
	dt: number,
	device: Device,
	x: number,
	y: number,
	pull: number,
	invert: boolean
)
	if not self.running or device ~= self.device then
		self.running, self.device, self.time = true, device, 0
		self.sign.Text = WORDS[device]
		-- The hand needs the middle of the screen for itself.
		local touch = device == "Touch"
		self.sign.AnchorPoint = Vector2.new(if touch then 0 else 0.5, 0.5)
		self.sign.Position = UDim2.fromScale(if touch then 0.08 else 0.5, if touch then 0.68 else 0.84)
		self.hand.Visible = device == "Touch"
		self.mouse.Visible = device == "Mouse"
		self.pad.Visible = device == "Gamepad"
		self.space.Visible = device == "Keys"
		self.holder.Visible = true
	end
	self.time = (self.time + dt) % LOOP
	local time = self.time
	local amount = smooth(TAKE, PULL, time)
	self.power = if time < TAKE or time > WAIT then 0 else amount * STRENGTH
	if device == "Keys" then
		local down = smooth(COME, TAKE, time) - smooth(WAIT, LEAVE, time)
		self.space.Position = UDim2.fromOffset(x + 170, y + 40)
		self.cap.Position = UDim2.new(0.5, 0, 0.5, -11 * (1 - down))
		return
	elseif device == "Gamepad" then
		local back = if time < WAIT then amount else 1 - smooth(WAIT, LEAVE, time)
		self.pad.Position = UDim2.fromOffset(x + 130, y + 70)
		self.stick.Position = UDim2.new(0, 30, 0.5, back * (if invert then -14 else 14))
		return
	end
	local down = amount * pull * STRENGTH * (if invert then -1 else 1)
	local come = 1 - smooth(0, COME, time)
	-- A mouse may be anywhere; beside the ball it hides nothing.
	local aside = if device == "Mouse" then 120 else 0
	local place = UDim2.fromOffset(x + aside + come * 26, y + down + come * 28)
	local press = smooth(COME, TAKE, time) - smooth(WAIT, LEAVE, time)
	local size = (1.12 - 0.12 * press) * (1 - come) * (1 - smooth(WAIT + 0.1, LEAVE + 0.15, time))
	local thing, scale = self.hand, self.scales[1]
	if device == "Mouse" then
		thing, scale = self.mouse, self.scales[2]
	end
	thing.Position = place
	scale.Scale = math.max(size, 0.01)
	local visible = size > 0.02
	if thing.Visible ~= visible then
		thing.Visible = visible
	end
end

return Guide
