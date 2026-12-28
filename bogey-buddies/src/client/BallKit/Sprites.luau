--!strict
--[[
	The pictures of small flying things: our own when the art was imported, otherwise the closest of the few that come
	with Roblox (research notes in docs/RESEARCH.md).
]]

local Art = require(script.Parent.Parent.Art)

local DOT = "rbxasset://textures/particles/explosion01_implosion_main.dds"
local STAR = "rbxasset://textures/particles/sparkles_main.dds"
local PUFF = "rbxasset://textures/explosion.png"
local RING = "rbxasset://textures/ui/Input/Ring_padded.png"
local PAPER = "rbxasset://textures/particles/SquareParticle.png"

-- picture, how much larger than ours it has to be shown to look equally big, how much light it needs to look clean
type BuiltIn = { texture: string, size: number, emission: number }
local BUILT_IN: { [string]: BuiltIn } = {
	dot = { texture = DOT, size = 1, emission = 0 },
	star = { texture = STAR, size = 2, emission = 1 },
	spark = { texture = STAR, size = 2, emission = 1 },
	bubble = { texture = RING, size = 1, emission = 0 },
	confetti = { texture = PAPER, size = 1.6, emission = 0 },
	petal = { texture = PAPER, size = 1.1, emission = 0 },
	flake = { texture = DOT, size = 0.6, emission = 0 },
	heart = { texture = DOT, size = 0.8, emission = 0 },
	note = { texture = DOT, size = 0.7, emission = 0 },
	flame = { texture = PUFF, size = 1, emission = 0.8 },
	swirl = { texture = PUFF, size = 1, emission = 0 },
	lightning = { texture = STAR, size = 1.6, emission = 1 },
}

local Sprites = {}

-- Texture, factor for the size, least LightEmission.
function Sprites.get(name: string): (string, number, number)
	local own = Art.get():image(`sprite_{name}`)
	if own then
		return own, 1, 0
	end
	local builtIn = BUILT_IN[name] or BUILT_IN.dot
	return builtIn.texture, builtIn.size, builtIn.emission
end

return Sprites
