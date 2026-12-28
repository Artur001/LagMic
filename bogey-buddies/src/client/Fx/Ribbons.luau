--!strict
--[[
	Ribbons of light and paper that something draws behind itself through the air: a Trail between two attachments that are
	moved every frame. When a ribbon is given back, what was drawn fades out before it is used again.
]]

export type Ribbon = {
	trail: Trail,
	top: Attachment,
	bottom: Attachment,
	free: number, -- when it may be used again
}

local MOST = 24
local Ribbons = {}

local all: { Ribbon } = {}

local function build(): Ribbon
	local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
	top.Name, bottom.Name = "RibbonTop", "RibbonBottom"
	local trail = Instance.new("Trail")
	trail.Name = "Ribbon"
	trail.Enabled = false
	trail.FaceCamera = true
	trail.MinLength = 0.08
	trail.Attachment0, trail.Attachment1 = top, bottom
	trail.LightInfluence = 0
	top.Parent, bottom.Parent = workspace.Terrain, workspace.Terrain
	trail.Parent = top
	return { trail = trail, top = top, bottom = bottom, free = 0 }
end

-- Nil when too many are in use. `from` and `to` are the colours at the front and at the end.
function Ribbons.take(from: Color3, to: Color3, life: number, clear: number, glow: number): Ribbon?
	local now = os.clock()
	local ribbon: Ribbon? = nil
	for _, one in all do
		if one.free <= now then
			ribbon = one
			break
		end
	end
	if not ribbon then
		if #all >= MOST then
			return nil
		end
		ribbon = build()
		table.insert(all, ribbon :: Ribbon)
	end
	local taken = ribbon :: Ribbon
	taken.free = math.huge
	local trail = taken.trail
	trail.Color = ColorSequence.new(from, to)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, clear),
		NumberSequenceKeypoint.new(0.6, clear + (1 - clear) * 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new(1, 0.25)
	trail.Lifetime = life
	trail.LightEmission = glow
	return taken
end

function Ribbons.move(ribbon: Ribbon, position: Vector3, width: number)
	local half = Vector3.new(0, width / 2, 0)
	ribbon.top.WorldPosition = position + half
	ribbon.bottom.WorldPosition = position - half
	if not ribbon.trail.Enabled then
		ribbon.trail:Clear() -- it was somewhere else before
		ribbon.trail.Enabled = true
	end
end

function Ribbons.give(ribbon: Ribbon)
	ribbon.trail.Enabled = false
	ribbon.free = os.clock() + ribbon.trail.Lifetime
end

function Ribbons.used(): number
	local number = 0
	for _, ribbon in all do
		if ribbon.free == math.huge then
			number += 1
		end
	end
	return number
end

return Ribbons
