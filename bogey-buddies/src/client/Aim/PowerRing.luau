--!strict
--[[
	The ring around the ball that fills with power from both sides until it closes at the front, the number beside it,
	two small marks for the power of the last shot, and two golden notches for the power of the bold line (Aim/BoldLine).
	Coordinates are pixels of the whole screen.
]]

local Draw = require(script.Parent.Draw)
local Tint = require(script.Parent.Tint)

type Data = {
	holder: Frame,
	track: UIStroke,
	fills: { UIStroke }, -- right, left
	sweeps: { UIGradient },
	marks: { Frame },
	notches: { Frame }, -- right, left
	label: TextLabel,
	ping: Frame,
	pingStroke: UIStroke,
	pinged: number, -- seconds since the ping, math.huge = over
	shown: boolean,
	x: number,
	y: number,
	radius: number,
	step: number,
	ready: boolean,
	last: number?,
	bold: number?, -- power of the notches
	reached: boolean, -- the power is right for them
}

local PowerRing = {}
PowerRing.__index = PowerRing

export type PowerRing = typeof(setmetatable({} :: Data, PowerRing))

local ROOM = 14 -- px around the circle for its thick line
local PING_TIME = 0.55
local STEPS = 200
local SMALLEST, LARGEST = 34, 96
-- A notch lies across the ring. It swells while the pull is this close to it.
local NOTCH, SWOLLEN = UDim2.fromOffset(25, 9), UDim2.fromOffset(33, 12)
local CLOSE = 0.025

local HALF = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.499, 0),
	NumberSequenceKeypoint.new(0.501, 1),
	NumberSequenceKeypoint.new(1, 1),
})

function PowerRing.new(parent: Instance): PowerRing
	local holder = Draw.frame(parent, { clear = true, layer = 2 })
	holder.Name = "PowerRing"
	holder.Visible = false
	local track =
		Draw.frame(holder, { clear = true, round = math.huge, size = UDim2.new(1, -2 * ROOM, 1, -2 * ROOM) })
	local trackStroke = Draw.stroke(track, Tint.EDGE, 12, 0.35)
	trackStroke.BorderStrokePosition = Enum.BorderStrokePosition.Center

	-- Each half is a window onto a whole circle whose line is half see-through; turning that turns the end of the bar.
	local fills: { UIStroke }, sweeps: { UIGradient }, marks: { Frame } = {}, {}, {}
	local notches: { Frame } = {}
	for side = 1, 2 do
		local window = Draw.frame(holder, {
			clear = true,
			layer = 2,
			size = UDim2.fromScale(0.5, 1),
			at = UDim2.fromScale(if side == 1 then 0.75 else 0.25, 0.5),
		})
		window.ClipsDescendants = true
		local circle = Draw.frame(window, {
			clear = true,
			round = math.huge,
			size = UDim2.new(2, -2 * ROOM, 1, -2 * ROOM),
			at = UDim2.fromScale(if side == 1 then 0 else 1, 0.5),
		})
		local stroke = Draw.stroke(circle, Color3.new(1, 1, 1), 7)
		stroke.BorderStrokePosition = Enum.BorderStrokePosition.Center
		local sweep = Instance.new("UIGradient")
		sweep.Transparency = HALF
		sweep.Rotation = if side == 1 then 0 else 180
		sweep.Parent = stroke
		fills[side], sweeps[side] = stroke, sweep
		local mark = Draw.frame(holder, { round = 2, size = UDim2.fromOffset(18, 5), layer = 3 })
		Draw.stroke(mark, Tint.EDGE, 1.5)
		mark.Visible = false
		marks[side] = mark
		local notch = Draw.frame(holder, { round = 4, size = NOTCH, color = Tint.GOLD, layer = 4 })
		notch.Name = "Notch"
		Draw.stroke(notch, Tint.EDGE, 2.5)
		notch.Visible = false
		notches[side] = notch
	end

	local label = Draw.text(holder, "", 30, {
		size = UDim2.fromOffset(90, 36),
		at = UDim2.new(1, 4, 0.5, 0),
		anchor = Vector2.new(0, 0.5),
		layer = 3,
	})
	label.TextXAlignment = Enum.TextXAlignment.Left
	Draw.outline(label, 3)

	local ping = Draw.frame(parent, { clear = true, round = math.huge })
	ping.Name = "BallPing"
	ping.Visible = false
	return setmetatable(
		{
			holder = holder,
			track = trackStroke,
			fills = fills,
			sweeps = sweeps,
			marks = marks,
			notches = notches,
			label = label,
			ping = ping,
			pingStroke = Draw.stroke(ping, Tint.PAPER, 3),
			pinged = math.huge,
			shown = false,
			x = 0,
			y = 0,
			radius = 0,
			step = -1,
			ready = true,
			last = nil,
			bold = nil,
			reached = false,
		} :: Data,
		PowerRing
	)
end

-- Where the ring closes for this power, seen from its middle: 0 is at the bottom, 1 at the top.
local function around(power: number, side: number): (number, number)
	local angle = math.pi * power
	return math.sin(angle) * (if side == 1 then 1 else -1), math.cos(angle)
end

-- Lays a pair of marks across the ring where it closes for this power; nil hides them.
local function lie(self: PowerRing, pair: { Frame }, power: number?)
	for side, mark in pair do
		mark.Visible = power ~= nil
		if power then
			local x, y = around(power, side)
			mark.Position = UDim2.new(0.5, x * self.radius, 0.5, y * self.radius)
			mark.Rotation = math.deg(math.atan2(y, x))
		end
	end
end

-- Marks the power of the last shot, or nothing.
function PowerRing.mark(self: PowerRing, power: number?)
	if self.last ~= power then
		self.last = power
		lie(self, self.marks, power)
	end
end

-- Golden notches at the power of the bold line, or none.
function PowerRing.notch(self: PowerRing, power: number?)
	if self.bold ~= power then
		self.bold = power
		lie(self, self.notches, power)
	end
end

function PowerRing.place(self: PowerRing, x: number, y: number, ballRadius: number)
	local atX, atY = math.floor(x + 0.5), math.floor(y + 0.5)
	local radius = math.floor(math.clamp(ballRadius * 1.9, SMALLEST, LARGEST) + 0.5)
	if atX ~= self.x or atY ~= self.y then
		self.x, self.y = atX, atY
		self.holder.Position = UDim2.fromOffset(atX, atY)
	end
	if radius ~= self.radius then
		self.radius = radius
		self.holder.Size = UDim2.fromOffset(2 * (radius + ROOM), 2 * (radius + ROOM))
		lie(self, self.marks, self.last)
		lie(self, self.notches, self.bold)
	end
end

-- `ready` false: the ball cannot be hit yet, the ring stays pale.
function PowerRing.show(self: PowerRing, power: number, ready: boolean)
	if not self.shown then
		self.shown = true
		self.holder.Visible = true
	end
	local bold = self.bold
	local reached = bold ~= nil and math.abs(power - bold) < CLOSE
	if reached ~= self.reached then
		self.reached = reached
		for _, notch in self.notches do
			notch.Size = if reached then SWOLLEN else NOTCH
		end
	end
	local step = math.floor(power * STEPS + 0.5)
	if step == self.step and ready == self.ready then
		return
	end
	self.step, self.ready = step, ready
	local amount = step / STEPS
	local color = if ready then Tint.of(amount) else Tint.PAPER
	for side, stroke in self.fills do
		stroke.Color = color
		stroke.Enabled = step > 0
		self.sweeps[side].Rotation = if side == 1 then -180 * amount else 180 + 180 * amount
	end
	self.track.Transparency = if ready then 0.35 else 0.65
	self.label.TextColor3 = color
	local text = if power > 0 then `{math.max(math.floor(power * 100 + 0.5), 1)}%` else ""
	if self.label.Text ~= text then
		self.label.Text = text
	end
end

function PowerRing.hide(self: PowerRing)
	if self.shown then
		self.shown = false
		self.holder.Visible = false
	end
end

-- "Your turn": a ring runs out from the ball once.
function PowerRing.callOut(self: PowerRing)
	self.pinged = 0
	self.ping.Visible = true
end

function PowerRing.update(self: PowerRing, dt: number)
	if self.pinged < PING_TIME then
		self.pinged += dt
		local t = math.min(self.pinged / PING_TIME, 1)
		local out = 1 - (1 - t) ^ 3
		local size = 2 * self.radius * (0.55 + 1.05 * out)
		self.ping.Position = UDim2.fromOffset(self.x, self.y)
		self.ping.Size = UDim2.fromOffset(size, size)
		self.pingStroke.Transparency = 0.1 + 0.9 * t * t
		self.ping.Visible = t < 1
	end
end

return PowerRing
