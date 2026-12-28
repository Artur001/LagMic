--!strict
-- Short light in the scenery: a few point lights without shadows that come and fade. Weak devices do without.

local Quality = require(script.Parent.Parent.Quality)

type Lamp = { at: Attachment, light: PointLight, strength: number, age: number, seconds: number }

local LAMPS = 4
local Glow = {}

local lamps: { Lamp } = {}

local function build(): Lamp
	local at = Instance.new("Attachment")
	at.Name = "Glow"
	local light = Instance.new("PointLight")
	light.Shadows = false
	light.Enabled = false
	light.Parent = at
	at.Parent = workspace.Terrain
	return { at = at, light = light, strength = 0, age = 0, seconds = 0 }
end

function Glow.flash(position: Vector3, colour: Color3, range: number, brightness: number, seconds: number)
	if Quality.level == 1 then
		return
	end
	local lamp: Lamp? = nil
	for _, one in lamps do
		if one.age >= one.seconds then
			lamp = one
			break
		end
	end
	if not lamp then
		if #lamps >= LAMPS then
			return
		end
		lamp = build()
		table.insert(lamps, lamp :: Lamp)
	end
	local used = lamp :: Lamp
	used.at.WorldPosition = position
	used.light.Color, used.light.Range = colour, range
	used.light.Brightness = 0
	used.light.Enabled = true
	used.strength, used.age, used.seconds = brightness, 0, seconds
end

function Glow.update(dt: number)
	for _, lamp in lamps do
		if lamp.age < lamp.seconds then
			lamp.age += dt
			local left = 1 - lamp.age / lamp.seconds
			if left <= 0 then
				lamp.light.Enabled = false
			else
				-- Swells for a moment instead of flashing.
				lamp.light.Brightness = lamp.strength * math.min((1 - left) * 8, 1) * left
			end
		end
	end
end

return Glow
