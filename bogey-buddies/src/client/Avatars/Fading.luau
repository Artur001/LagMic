--!strict
--[[
	Friends on the platform must not stand in the picture: whoever is between the camera and the ball it looks at becomes
	nearly see-through, for this player only.
]]

local Fading = {}

export type Body = { character: Model, parts: { BasePart }, shown: number, written: number }

local FAINT = 0.12 -- how much of somebody in the way is left
local WIDE = 3 -- studs beside the line of sight that have to be free
local TALL = 3.5 -- from the middle of the body up and down
local SPEED = 5

local function partsOf(character: Model): { BasePart }
	local parts = {}
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			table.insert(parts, part)
		end
	end
	return parts
end

function Fading.new(character: Model): Body
	return { character = character, parts = {}, shown = 1, written = 1 }
end

local function inTheWay(at: Vector3, eye: Vector3, ball: Vector3): boolean
	local line = ball - eye
	local flat = line.X * line.X + line.Z * line.Z
	if flat < 1 then
		return false
	end
	local t = math.clamp(((at.X - eye.X) * line.X + (at.Z - eye.Z) * line.Z) / flat, 0, 0.97)
	local point = eye + line * t
	local x, z = at.X - point.X, at.Z - point.Z
	return x * x + z * z < WIDE * WIDE and math.abs(at.Y - point.Y) < TALL
end

-- `ball` nil: nothing to look at, everybody is shown.
function Fading.step(body: Body, at: Vector3, eye: Vector3, ball: Vector3?, dt: number)
	local wanted = if ball and inTheWay(at, eye, ball) then FAINT else 1
	if body.shown == wanted then
		return
	elseif body.shown == 1 then
		body.parts = partsOf(body.character) -- only now: hats and hair may come seconds after the head
	end
	body.shown += math.clamp(wanted - body.shown, -SPEED * dt, SPEED * dt)
	local step = math.round(body.shown * 20) / 20
	if step ~= body.written or body.shown == wanted then
		body.written = step
		for _, part in body.parts do
			part.LocalTransparencyModifier = 1 - body.shown
		end
	end
end

return Fading
