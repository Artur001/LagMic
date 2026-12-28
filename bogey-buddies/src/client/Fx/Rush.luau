--!strict
--[[
	Speed one can see: thin streaks of air on both sides of the ball when it is really fast. They stay away from the line
	that the ball takes.
]]

local Emitters = require(script.Parent.Emitters)

local FROM, FULL = 60, 95 -- studs per second
local ASIDE = 5.5 -- studs from the ball
local BOX = Vector3.new(4, 4.5, 16)

local LAYER: Emitters.Layer = {
	sprite = "dot",
	rate = 20,
	life = { 0.25, 0.45 },
	speed = { 34, 60 },
	spread = 1,
	size = { 0.5, 0.9, 0.5 },
	clear = { 1, 0.45, 1 },
	colours = { "FFFFFF" },
	glow = 0.2,
	face = "along",
	stretch = { 3 },
}

local Rush = {}

local sides: { { part: Part, emitter: ParticleEmitter, aside: number } } = {}
local running = false

local function build()
	for _, aside in { ASIDE, -ASIDE } do
		local part = Instance.new("Part")
		part.Name = "Rush"
		part.Size = BOX
		part.Transparency = 1
		part.Anchored = true
		part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
		local emitter = Emitters.new(LAYER, 1)
		emitter.EmissionDirection = Enum.NormalId.Back
		emitter.Parent = part
		part.Parent = workspace.Terrain
		table.insert(sides, { part = part, emitter = emitter, aside = aside })
	end
end

-- It is built with the picture of now when it is needed the next time.
function Rush.changePictures()
	for _, side in sides do
		side.part:Destroy()
	end
	table.clear(sides)
	running = false
end

-- Every frame with the ball that the camera follows, or nil. `share`: how many streaks, by quality.
function Rush.update(position: Vector3?, velocity: Vector3, share: number)
	local speed = velocity.Magnitude
	local wanted = position ~= nil and share > 0 and speed > FROM
	if wanted and #sides == 0 then
		build()
	end
	if wanted then
		local frame = CFrame.lookAlong(position :: Vector3, velocity)
		for _, side in sides do
			side.part.CFrame = frame * CFrame.new(side.aside, 1.6, -4)
		end
	end
	if wanted ~= running then
		running = wanted
		for _, side in sides do
			side.emitter.Rate = LAYER.rate :: number * share * math.clamp((speed - 30) / (FULL - 30), 0.4, 1)
			side.emitter.Enabled = wanted
		end
	end
end

return Rush
