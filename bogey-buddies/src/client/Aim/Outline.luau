--!strict
--[[
	A bright edge around the own ball that shines through everything, for the moments when the ball is hidden or far away.
]]

local Tint = require(script.Parent.Tint)

local Outline = {}

local highlight: Highlight? = nil
local shown = 0

-- Call every frame with what the ball looks like, or nil when it does not need help.
function Outline.update(dt: number, model: Instance?)
	local light = highlight
	if not light then
		if not model then
			return
		end
		light = Instance.new("Highlight")
		light.Name = "BallOutline"
		light.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		light.FillTransparency = 1
		light.OutlineColor = Tint.PAPER
		light.OutlineTransparency = 1
		light.Enabled = false
		light.Parent = workspace
		highlight = light
	end
	local edge = light :: Highlight
	if model and edge.Adornee ~= model then
		edge.Adornee = model
	end
	local before = shown
	shown = math.clamp(shown + (if model then dt else -dt) * 5, 0, 1)
	if shown ~= before then
		edge.Enabled = shown > 0
		edge.OutlineTransparency = 1 - 0.85 * shown
	end
	if shown == 0 and edge.Adornee then
		edge.Adornee = nil
	end
end

return Outline
