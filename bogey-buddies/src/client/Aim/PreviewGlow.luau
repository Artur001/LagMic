--!strict
--[[
	A soft row of lights on the power ring, on both sides, around the power that brings the ball to the cup
	(PreviewPower). When the player pulls that far, the lights swell: size says it, not only colour.
]]

local Draw = require(script.Parent.Draw)
local Tint = require(script.Parent.Tint)

type Data = {
	holder: Frame,
	lights: { Frame }, -- right, left, right, left ...
	strokes: { UIStroke },
	shown: number, -- 0 to 1
	written: number,
	power: number,
	radius: number,
	swell: number,
	time: number,
}

local PreviewGlow = {}
PreviewGlow.__index = PreviewGlow

export type PreviewGlow = typeof(setmetatable({} :: Data, PreviewGlow))

local STEPS = { -0.07, -0.035, 0, 0.035, 0.07 } -- of the power, from light to light
local SIZES = { 7, 10, 13, 10, 7 }
local CLEAR = { 0.55, 0.3, 0.05, 0.3, 0.55 }
local REACHED = 0.05
local LIGHT = Color3.fromHex("FFF3B0")
local BREATH = 1.6 -- seconds, slow enough to be calm

function PreviewGlow.new(parent: Instance): PreviewGlow
	local holder = Draw.frame(parent, { clear = true, size = UDim2.fromOffset(0, 0), layer = 3 })
	holder.Name = "PowerGlow"
	holder.Visible = false
	local lights, strokes = {}, {}
	for index = 1, #STEPS * 2 do
		local size = SIZES[(index + 1) // 2]
		local light = Draw.frame(
			holder,
			{ size = UDim2.fromOffset(size, size), round = math.huge, color = LIGHT, layer = 1 }
		)
		lights[index] = light
		strokes[index] = Draw.stroke(light, Tint.EDGE, 1.5, 0.5)
	end
	return setmetatable(
		{
			holder = holder,
			lights = lights,
			strokes = strokes,
			shown = 0,
			written = 0,
			power = -1,
			radius = 0,
			swell = -1,
			time = 0,
		} :: Data,
		PreviewGlow
	)
end

--[[
	Call every frame. `goal`: the power that is needed, nil hides the lights. `x`, `y`, `radius`: the ring.
]]
function PreviewGlow.update(
	self: PreviewGlow,
	dt: number,
	goal: number?,
	power: number,
	x: number,
	y: number,
	radius: number,
	calm: boolean
)
	local shown = math.clamp(self.shown + (if goal then dt else -dt) * 5, 0, 1)
	if shown == 0 and self.shown == 0 then
		return
	end
	self.shown = shown
	self.holder.Visible = shown > 0
	self.holder.Position = UDim2.fromOffset(x, y)
	if goal and (math.abs(goal - self.power) > 0.002 or radius ~= self.radius) then
		self.power, self.radius = goal, radius
		for index, light in self.lights do
			local angle = math.pi * math.clamp(goal + STEPS[(index + 1) // 2], 0, 1)
			local side = if index % 2 == 1 then 1 else -1
			light.Position = UDim2.fromOffset(math.sin(angle) * side * radius, math.cos(angle) * radius)
		end
	end
	local reached = goal ~= nil and math.abs(power - goal) < REACHED
	self.time = if reached or calm then 0 else (self.time + dt) % BREATH
	local breath = 0.5 - 0.5 * math.cos(self.time / BREATH * 2 * math.pi)
	-- Written in small steps, so that a light that does not change costs nothing.
	local swell = math.floor((if reached then 1.45 else 1 + 0.18 * breath) * 25 + 0.5) / 25
	local faded = math.floor(shown * 10 + 0.5) / 10
	if swell == self.swell and faded == self.written then
		return
	end
	self.swell, self.written = swell, faded
	for index, light in self.lights do
		local place = (index + 1) // 2
		local size = SIZES[place] * swell
		light.Size = UDim2.fromOffset(size, size)
		light.BackgroundTransparency = 1 - (1 - (if reached then 0 else CLEAR[place])) * faded
		self.strokes[index].Transparency = 1 - (if reached then 0.9 else 0.5) * faded
	end
end

return PreviewGlow
