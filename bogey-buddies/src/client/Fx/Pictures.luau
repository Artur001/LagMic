--!strict
--[[
	The pictures of particles: our own sprites when the art was imported, otherwise the closest of the few that come with
	Roblox (the list in docs/RESEARCH.md). BallKit/Sprites knows some, the others are here.
]]

local Art = require(script.Parent.Parent.Art)
local Sprites = require(script.Parent.Parent.BallKit.Sprites)

type BuiltIn = { texture: string, size: number, emission: number }

local BUILT_IN: { [string]: BuiltIn } = {
	puff = { texture = "rbxasset://textures/explosion.png", size = 1, emission = 0 },
	ring = { texture = "rbxasset://textures/ui/Input/Ring_padded.png", size = 1, emission = 0 },
	swirl = { texture = "rbxasset://textures/particles/forcefield_vortex_main.dds", size = 1, emission = 0.5 },
	leaf = { texture = "rbxasset://textures/particles/SquareParticle.png", size = 1, emission = 0 },
	feather = { texture = "rbxasset://textures/particles/SquareParticle.png", size = 1, emission = 0 },
	droplet = {
		texture = "rbxasset://textures/particles/explosion01_implosion_main.dds",
		size = 0.7,
		emission = 0,
	},
	goo = { texture = "rbxasset://textures/explosion.png", size = 0.9, emission = 0 },
}

local Pictures = {}

-- Texture, factor for the size, least LightEmission.
function Pictures.get(name: string): (string, number, number)
	local builtIn = BUILT_IN[name]
	local own = if builtIn then Art.get():image(`sprite_{name}`) else nil
	if builtIn and not own then
		return builtIn.texture, builtIn.size, builtIn.emission
	end
	return Sprites.get(name)
end

return Pictures
