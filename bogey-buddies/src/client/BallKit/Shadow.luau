--!strict
--[[
	The soft dark spot on the lane right below a ball in the air. It tells how high the ball flies and where it will come
	down, also on devices that draw no real shadows.
]]

local Art = require(script.Parent.Parent.Art)
local Values = require(script.Parent.Parent.World.Values)

export type Shadow = { parts: { Part }, decal: Decal?, shown: number, width: number }

local LIFT = 0.04
local HIGHEST = 14 -- studs: from here on it stays as faint as it is
local STEPS = 20
local WIDTHS = { 0.62, 0.86, 1.1, 1.34 } -- without our picture a stack of thin discs makes the soft edge

local Shadow = {}

local function disc(parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = "Shadow"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.new(0, 0, 0)
	part.Transparency = 1
	part.Parent = parent
	return part
end

function Shadow.new(parent: Instance): Shadow
	local picture = Art.get():image("sprite_dot")
	if picture then
		local part = disc(parent)
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.Texture = picture
		decal.Color3 = Color3.new(0, 0, 0)
		decal.Transparency = 1
		decal.Parent = part
		return { parts = { part }, decal = decal, shown = 0, width = 0 }
	end
	local parts = {}
	for index in WIDTHS do
		local part = disc(parent)
		part.Shape = Enum.PartType.Cylinder
		parts[index] = part
	end
	return { parts = parts, decal = nil, shown = 0, width = 0 }
end

function Shadow.destroy(shadow: Shadow)
	for _, part in shadow.parts do
		part:Destroy()
	end
end

local function setStrength(shadow: Shadow, step: number)
	if shadow.shown == step then
		return
	end
	shadow.shown = step
	local strength = step / STEPS
	local decal = shadow.decal
	if decal then
		decal.Transparency = 1 - strength
	else
		-- All discs together are as dark as the picture in the middle.
		local clear = (1 - strength) ^ (1 / #shadow.parts)
		for _, part in shadow.parts do
			part.Transparency = clear
		end
	end
end

function Shadow.hide(shadow: Shadow)
	setStrength(shadow, 0)
end

-- `height`: from the floor to the lowest point of the ball. Returns the new number of entries of the two lists.
function Shadow.show(
	shadow: Shadow,
	floor: Vector3,
	normal: Vector3,
	height: number,
	radius: number,
	parts: { BasePart },
	frames: { CFrame },
	count: number
): number
	local far = math.clamp(height / HIGHEST, 0, 1)
	-- Close to the ground it fades in with the first centimetres, so that a rolling ball shows no edge.
	local strength = (0.75 - 0.5 * far) * math.clamp(height / 0.3, 0, 1)
	setStrength(shadow, math.floor(strength * STEPS + 0.5))
	local width = math.floor((radius * 2 * (1 + far)) * 20 + 0.5) / 20
	local resize = width ~= shadow.width
	shadow.width = width
	local place = Values.standing(floor + normal * LIFT, normal, Vector3.zAxis)
	if shadow.decal then
		local part = shadow.parts[1]
		if resize then
			part.Size = Vector3.new(width * 1.6, 0.05, width * 1.6)
		end
		count += 1
		parts[count], frames[count] = part, place
		return count
	end
	for index, part in shadow.parts do
		if resize then
			part.Size = Vector3.new(0.05, width * WIDTHS[index], width * WIDTHS[index])
		end
		count += 1
		parts[count] = part
		frames[count] = place * CFrame.new(0, index * -0.012, 0) * CFrame.Angles(0, 0, math.pi / 2)
	end
	return count
end

return Shadow
