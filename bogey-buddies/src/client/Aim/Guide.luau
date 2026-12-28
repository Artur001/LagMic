--!strict
--[[
	Shows a newcomer once how to shoot: a hand (or a mouse) that takes the ball, pulls back and lets go, over and over,
	while the real aim line and ring answer. `power` is what the line should show meanwhile.

	The sentence looks for a place where neither the hand nor a button of the game lies over it, in one line if there is
	room for that.
]]

local Client = script.Parent.Parent
local Device = require(Client.Device)
local Draw = require(script.Parent.Draw)
local Overlay = require(script.Parent.Overlay)
local Room = require(script.Parent.Room)
local Tint = require(script.Parent.Tint)

-- "PadButton": a gamepad with the right hand alone, see Controls.
export type Device = "Touch" | "Mouse" | "Keys" | "Gamepad" | "PadButton"
type Box = { left: number, top: number, right: number, bottom: number }

type Pad = {
	holder: Frame,
	stick: Frame,
	button: Frame, -- the lowest of the four
	trigger: Frame, -- of the left hand
	triggerName: TextLabel,
}

type Data = {
	overlay: Overlay.Overlay,
	holder: Frame,
	hand: Frame,
	mouse: Frame,
	pad: Pad,
	space: Frame,
	cap: Frame,
	scales: { UIScale },
	sign: TextLabel,
	limit: UISizeConstraint, -- how wide the sentence may get
	length: number, -- of the sentence in one line, 0 = not measured yet
	wait: number, -- seconds until its place is checked again
	device: Device?,
	time: number,
	power: number, -- 0 to 1
	running: boolean,
}

local Guide = {
	LOOP = 3.1, -- seconds of one round
}
Guide.__index = Guide

export type Guide = typeof(setmetatable({} :: Data, Guide))

local WORDS: { [Device]: string } = {
	Touch = "Touch the ball, pull back, let go!",
	Mouse = "Hold the mouse button, pull back, let go!",
	Keys = "Hold the space bar, let go to hit!",
}
-- The times of one round: come, take, pull, wait, let go; then a pause.
local COME, TAKE, PULL, WAIT, LEAVE, LOOP = 0.35, 0.6, 1.5, 2, 2.25, Guide.LOOP
local HEIGHT, LINE = 44, 23 -- of the sentence in one line, and for every further line
local PADDING = 20
-- The sentence gets this much of its full length, in one, two or three lines.
local WIDTHS = { 1, 0.62, 0.46 }
local CHECK = 0.25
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

-- A stick that is pulled down while the lowest button is held, or the one above the stick with the same hand.
local GREEN = Color3.fromHex("6DD96A")
local BUTTON, TRIGGER = 20, UDim2.fromOffset(50, 22)

local function buildPad(parent: Instance): Pad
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
	local dots: { Frame } = {}
	for index, spot in { { 0, 17 }, { 17, 0 }, { 0, -17 }, { -17, 0 } } do
		local dot = Draw.frame(holder, {
			size = UDim2.fromOffset(18, 18),
			at = UDim2.new(1, -30 + spot[1], 0.5, spot[2]),
			round = math.huge,
			color = if index == 1 then GREEN else GLOVE,
			layer = if index == 1 then 2 else 1,
		})
		Draw.stroke(dot, Tint.EDGE, 3)
		dots[index] = dot
	end
	local trigger = Draw.frame(holder, {
		size = TRIGGER,
		at = UDim2.fromOffset(30, -22),
		round = 9,
		color = GREEN,
	})
	Draw.stroke(trigger, Tint.EDGE, 3)
	local name = Draw.text(trigger, "", 14, { size = UDim2.fromScale(1, 1), color = Tint.EDGE, layer = 2 })
	return { holder = holder, stick = stick, button = dots[1], trigger = trigger, triggerName = name }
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

function Guide.new(overlay: Overlay.Overlay): Guide
	local holder = Draw.frame(overlay.root, { clear = true, layer = 4 })
	holder.Name = "Guide"
	holder.Visible = false
	local hand, mouse = buildHand(holder), buildMouse(holder)
	local pad = buildPad(holder)
	local space, cap = buildSpace(holder)
	local scales = {}
	for index, thing in { hand, mouse } do
		local scale = Instance.new("UIScale")
		scale.Parent = thing
		scales[index] = scale
	end

	local sign =
		Draw.text(holder, "", 21, { size = UDim2.fromOffset(0, HEIGHT), color = Tint.EDGE, layer = 6 })
	sign.Name = "Sign"
	sign.AutomaticSize = Enum.AutomaticSize.XY
	sign.TextWrapped = true
	local limit = Instance.new("UISizeConstraint")
	limit.Parent = sign
	sign.BackgroundColor3 = Tint.PAPER
	sign.BackgroundTransparency = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = sign
	Draw.stroke(sign, Tint.EDGE, 3)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, PADDING), UDim.new(0, PADDING)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 9), UDim.new(0, 9)
	padding.Parent = sign
	return setmetatable(
		{
			overlay = overlay,
			holder = holder,
			hand = hand,
			mouse = mouse,
			pad = pad,
			space = space,
			cap = cap,
			scales = scales,
			sign = sign,
			limit = limit,
			length = 0,
			wait = 0,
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

local function wordsFor(device: Device): string
	local a = Device.nameOf(Enum.KeyCode.ButtonA)
	return if device == "Gamepad"
		then `Hold {a} or {Device.nameOf(Enum.KeyCode.ButtonL2)}, pull the stick back, let go!`
		elseif device == "PadButton" then `Turn with the right stick, hold {a}, let go to hit!`
		else WORDS[device]
end

-- What the moving picture covers in the course of a round, with the ball.
local function busyBox(device: Device, x: number, y: number, pull: number, invert: boolean): Box
	local reach = pull * STRENGTH
	if device == "Touch" then
		local top, bottom = if invert then y - reach else y, if invert then y else y + reach
		return { left = x - 48, top = math.min(top, y - 40), right = x + 66, bottom = bottom + 122 }
	elseif device == "Mouse" then
		local top, bottom = if invert then y - reach else y, if invert then y else y + reach
		return { left = x - 48, top = top - 44, right = x + 172, bottom = bottom + 66 }
	elseif device == "Keys" then
		return { left = x - 48, top = y - 48, right = x + 262, bottom = y + 72 }
	end
	return { left = x - 48, top = y - 48, right = x + 198, bottom = y + 118 }
end

-- Whether the sentence may lie here; x, y is its middle.
local function fits(busy: Box, x: number, y: number, width: number, height: number): boolean
	local left, top, right, bottom = x - width / 2, y - height / 2, x + width / 2, y + height / 2
	local covers = left < busy.right and right > busy.left and top < busy.bottom and bottom > busy.top
	return not covers and Room.free(left, top, right, bottom)
end

-- Low in the middle if possible, else beside the ball, else above it.
local function placeSign(self: Guide, busy: Box, y: number)
	Room.look(self.overlay)
	local root = self.overlay.root
	local size = root.AbsoluteSize / self.overlay.scale
	local bestX, bestY, bestWidth = size.X / 2, size.Y * 0.84, self.length
	local found = false
	for place = 1, 4 do
		for lines, share in WIDTHS do
			local width = self.length * share
			local height = HEIGHT + LINE * (lines - 1)
			local atX, atY = size.X / 2, size.Y * 0.84
			if place == 2 then
				atX, atY = busy.left - width / 2, y
			elseif place == 3 then
				atX, atY = busy.right + width / 2, y
			elseif place == 4 then
				atY = busy.top - 12 - height / 2
			end
			if fits(busy, atX, atY, width, height) then
				bestX, bestY, bestWidth, found = atX, atY, width, true
				break
			end
		end
		if found then
			break
		end
	end
	self.limit.MaxSize = Vector2.new(math.ceil(bestWidth), math.huge)
	self.sign.Position = UDim2.fromOffset(math.round(bestX), math.round(bestY))
end

local function begin(self: Guide, device: Device)
	self.running, self.device, self.time = true, device, 0
	-- How long the sentence is can be read one frame later. Until then nobody sees it.
	self.length, self.wait = 0, 0
	self.sign.Text = wordsFor(device)
	self.sign.Position = UDim2.fromOffset(-2000, -2000)
	self.limit.MaxSize = Vector2.new(math.huge, math.huge)
	self.hand.Visible = device == "Touch"
	self.mouse.Visible = device == "Mouse"
	local pad = device == "Gamepad" or device == "PadButton"
	self.pad.holder.Visible = pad
	self.pad.trigger.Visible = device == "Gamepad"
	if pad then
		self.pad.triggerName.Text = Device.nameOf(Enum.KeyCode.ButtonL2)
	end
	self.space.Visible = device == "Keys"
	self.holder.Visible = true
end

-- Both hands, or the left one alone: the stick is pulled back while a button is held. The right one alone: the stick
-- turns the view, then the button loads.
local function movePad(self: Guide, x: number, y: number, amount: number, invert: boolean)
	local time, pad = self.time, self.pad
	local pressed = time > TAKE - 0.1 and time < WAIT + 0.05
	local back = if time < WAIT then amount else 1 - smooth(WAIT, LEAVE, time)
	pad.holder.Position = UDim2.fromOffset(x + 130, y + 80)
	pad.stick.Position = if self.device == "Gamepad"
		then UDim2.new(0, 30, 0.5, back * (if invert then -14 else 14))
		else UDim2.new(0, 30 + 13 * math.sin(math.clamp(time / TAKE, 0, 1) * 2 * math.pi), 0.5, 0)
	local size = if pressed then BUTTON - 6 else BUTTON
	pad.button.Size = UDim2.fromOffset(size, size)
	pad.trigger.Position = UDim2.fromOffset(30, if pressed then -18 else -22)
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
		begin(self, device)
	else
		self.wait -= dt
		if self.wait <= 0 then
			self.wait = CHECK
			if self.length == 0 then
				self.length = self.sign.AbsoluteSize.X / self.overlay.scale + 2
			end
			placeSign(self, busyBox(device, x, y, pull, invert), y)
		end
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
	elseif device == "Gamepad" or device == "PadButton" then
		movePad(self, x, y, amount, invert)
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
