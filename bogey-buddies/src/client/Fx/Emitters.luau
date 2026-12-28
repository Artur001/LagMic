--!strict
--[[
	Turns a layer of a recipe (plain data) into a ParticleEmitter.

	A recipe is a list of layers. Sizes are in studs and speeds in studs per second for an effect of scale 1, where a ball
	is 1 stud wide. +Y of whatever the emitter sits on is the way it blows. Curves are lists over the life of a particle:
	numbers spread evenly, or { time, value } pairs when the times matter.
]]

local Pictures = require(script.Parent.Pictures)

export type Curve = { number } | { { number } }

export type Layer = {
	sprite: string,
	count: number?, -- of a burst
	rate: number?, -- of a steady stream, per second
	life: { number },
	speed: { number }?,
	spread: number?, -- degrees to each side
	drag: number?,
	up: number?, -- acceleration
	size: Curve,
	clear: Curve?, -- transparency
	-- "RRGGBB", or one of the colours that whoever plays the effect hands over: "tint", "pale" (a light version of it)
	-- and "deep" (a dark one). One after the other over the life of a particle.
	colours: { string },
	glow: number?, -- 1 adds light, 0 covers what is behind
	lit: number?, -- 1 is as dark as its surroundings
	near: number?, -- drawn so many studs closer to the camera
	face: ("flat" | "along" | "upright")?, -- lies on the ground, points where it flies, stands; otherwise free
	turn: { number }?, -- rotation at birth, default anything
	spin: { number }?, -- degrees per second
	stretch: Curve?, -- > 0 long, < 0 wide
	delay: number?, -- seconds after the start of the burst
	gap: number?, -- seconds between the particles of a burst
	flash: boolean?, -- left out for players who want less motion
	locked: boolean?, -- moves with what it sits on
}

export type Recipe = { Layer }

local FACES = {
	flat = Enum.ParticleOrientation.VelocityPerpendicular,
	along = Enum.ParticleOrientation.VelocityParallel,
	upright = Enum.ParticleOrientation.FacingCameraWorldUp,
}
local ANY_TURN = { 0, 360 }
local NO_TURN = { 0, 0 }
local STILL = { 0.01, 0.01 } -- flat pictures need a direction, so they always move a little
local WHITE = Color3.new(1, 1, 1)

local Emitters = {}

local function sequence(curve: Curve, factor: number): NumberSequence
	local keys = {}
	local list = curve :: { any }
	if #list == 1 then
		return NumberSequence.new((list[1] :: number) * factor)
	end
	for index, item in list do
		if type(item) == "table" then
			table.insert(keys, NumberSequenceKeypoint.new(item[1], item[2] * factor))
		else
			table.insert(keys, NumberSequenceKeypoint.new((index - 1) / (#list - 1), item * factor))
		end
	end
	return NumberSequence.new(keys)
end

local function mixed(name: string, tint: Color3): Color3
	if name == "tint" then
		return tint
	elseif name == "pale" then
		return tint:Lerp(WHITE, 0.6)
	elseif name == "deep" then
		return Color3.new(tint.R * 0.62, tint.G * 0.62, tint.B * 0.66)
	end
	return Color3.fromHex(name)
end

local function colours(names: { string }, tint: Color3): ColorSequence
	if #names == 1 then
		return ColorSequence.new(mixed(names[1], tint))
	end
	local keys = {}
	for index, name in names do
		table.insert(keys, ColorSequenceKeypoint.new((index - 1) / (#names - 1), mixed(name, tint)))
	end
	return ColorSequence.new(keys)
end

function Emitters.tinted(layer: Layer): boolean
	for _, name in layer.colours do
		if #name ~= 6 then
			return true
		end
	end
	return false
end

function Emitters.paint(emitter: ParticleEmitter, layer: Layer, tint: Color3)
	emitter.Color = colours(layer.colours, tint)
end

-- An emitter that is switched off and has no parent yet.
function Emitters.new(layer: Layer, scale: number, tint: Color3?): ParticleEmitter
	local texture, larger, light = Pictures.get(layer.sprite)
	local speed, up = layer.speed or STILL, layer.up or 0
	local turn = layer.turn or if layer.face then NO_TURN else ANY_TURN
	local spin = layer.spin or NO_TURN
	local faster = if layer.speed then scale else 1
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Name = layer.sprite
	emitter.Texture = texture
	emitter.Rate = layer.rate or 0
	emitter.Lifetime = NumberRange.new(layer.life[1], layer.life[2])
	emitter.Speed = NumberRange.new(speed[1] * faster, speed[2] * faster)
	emitter.SpreadAngle = Vector2.one * (layer.spread or 0)
	emitter.Drag = layer.drag or 0
	emitter.Acceleration = Vector3.new(0, up * scale, 0)
	emitter.Size = sequence(layer.size, scale * larger)
	emitter.Transparency = sequence(layer.clear or { 0 }, 1)
	emitter.LightEmission = math.max(layer.glow or 0, light)
	emitter.LightInfluence = layer.lit or 0
	emitter.ZOffset = layer.near or 0
	emitter.Rotation = NumberRange.new(turn[1], turn[2])
	emitter.RotSpeed = NumberRange.new(spin[1], spin[2])
	emitter.LockedToPart = layer.locked == true
	if layer.face then
		emitter.Orientation = FACES[layer.face]
	end
	if layer.stretch then
		emitter.Squash = sequence(layer.stretch, 1)
	end
	Emitters.paint(emitter, layer, tint or WHITE)
	return emitter
end

return Emitters
