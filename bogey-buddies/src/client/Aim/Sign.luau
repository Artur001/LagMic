--!strict
--[[
	The power of the shot as a sign that floats above the ball, for headsets, where the ring around the ball cannot be
	drawn. Its size is in studs. The same sign tells a newcomer how to shoot, and has the golden notch of the bold line.
]]

local Draw = require(script.Parent.Draw)
local Tint = require(script.Parent.Tint)

type Data = {
	gui: BillboardGui,
	holder: Attachment,
	label: TextLabel,
	bar: Frame,
	fill: Frame,
	notch: Frame,
	bold: number?,
	step: number,
	words: string?,
}

local Sign = {}
Sign.__index = Sign

export type Sign = typeof(setmetatable({} :: Data, Sign))

local STEPS = 100

function Sign.new(): Sign
	local holder = Instance.new("Attachment")
	holder.Name = "PowerSign"
	holder.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "PowerSign"
	gui.Adornee = holder
	gui.Size = UDim2.fromScale(9, 3)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 5.2, 0) -- above the names of balls
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Enabled = false
	gui.Parent = holder

	local label = Draw.text(gui, "", 40, { size = UDim2.fromScale(1, 0.62), at = UDim2.fromScale(0.5, 0.31) })
	label.TextScaled = true
	label.TextWrapped = true
	Draw.outline(label, 4)
	local bar = Draw.frame(gui, {
		size = UDim2.fromScale(0.62, 0.24),
		at = UDim2.fromScale(0.5, 0.84),
		color = Tint.EDGE,
		round = math.huge,
	})
	local fill = Draw.frame(bar, {
		size = UDim2.fromScale(0, 1),
		at = UDim2.fromScale(0, 0.5),
		anchor = Vector2.new(0, 0.5),
		round = math.huge,
		layer = 2,
	})
	local notch =
		Draw.frame(bar, { size = UDim2.fromScale(0.045, 1.7), color = Tint.GOLD, round = 8, layer = 3 })
	notch.Name = "Notch"
	notch.Visible = false
	Draw.stroke(notch, Tint.EDGE, 3)
	return setmetatable(
		{
			gui = gui,
			holder = holder,
			label = label,
			bar = bar,
			fill = fill,
			notch = notch,
			bold = nil,
			step = -1,
			words = nil,
		} :: Data,
		Sign
	)
end

-- A golden notch at the power of the bold line, or none.
function Sign.mark(self: Sign, power: number?)
	if self.bold ~= power then
		self.bold = power
		self.notch.Visible = power ~= nil
		self.notch.Position = UDim2.fromScale(power or 0, 0.5)
	end
end

-- `at`: the ball in the world. `words` replace the number, for example an explanation.
function Sign.show(self: Sign, at: Vector3, power: number, words: string?)
	self.holder.WorldPosition = at
	self.gui.Enabled = true
	local step = math.floor(power * STEPS + 0.5)
	if step == self.step and words == self.words then
		return
	end
	self.step, self.words = step, words
	local color = Tint.of(power)
	self.label.Text = words or `{math.max(step, 1)}%`
	self.label.TextColor3 = if words then Tint.PAPER else color
	self.fill.BackgroundColor3 = color
	self.fill.Size = UDim2.fromScale(power, 1)
end

function Sign.hide(self: Sign)
	if self.gui.Enabled then
		self.gui.Enabled = false
	end
end

return Sign
