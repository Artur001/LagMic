--!strict
-- Small helpers for the few shapes that are drawn around the ball while aiming.

local Tint = require(script.Parent.Tint)

local Draw = {}

export type Look = {
	size: UDim2?,
	at: UDim2?,
	anchor: Vector2?,
	color: Color3?,
	round: number?, -- corner radius in px, math.huge for a pill or circle
	rotation: number?,
	layer: number?,
	clear: boolean?, -- only a holder for other things
}

function Draw.frame(parent: Instance, look: Look): Frame
	local frame = Instance.new("Frame")
	frame.BorderSizePixel = 0
	frame.Size = look.size or UDim2.fromScale(1, 1)
	frame.Position = look.at or UDim2.fromScale(0.5, 0.5)
	frame.AnchorPoint = look.anchor or Vector2.new(0.5, 0.5)
	frame.BackgroundColor3 = look.color or Tint.PAPER
	frame.BackgroundTransparency = if look.clear then 1 else 0
	frame.Rotation = look.rotation or 0
	frame.ZIndex = look.layer or 1
	local round = look.round
	if round then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = if round == math.huge then UDim.new(0.5, 0) else UDim.new(0, round)
		corner.Parent = frame
	end
	frame.Parent = parent
	return frame
end

function Draw.stroke(parent: GuiObject, color: Color3, thickness: number, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

function Draw.text(parent: Instance, text: string, size: number, look: Look): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
	label.Text = text
	label.TextSize = size
	label.TextColor3 = look.color or Tint.PAPER
	label.Size = look.size or UDim2.fromOffset(120, size + 6)
	label.Position = look.at or UDim2.fromScale(0.5, 0.5)
	label.AnchorPoint = look.anchor or Vector2.new(0.5, 0.5)
	label.ZIndex = look.layer or 1
	label.Parent = parent
	return label
end

-- A dark edge around letters, so that they can be read on any background.
function Draw.outline(label: TextLabel, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Tint.EDGE
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label
end

return Draw
