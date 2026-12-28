--!strict
--[[
	Effects that go on all the time: what the markers of holes and props ask for by name (docs/CONTENT_FORMAT.md), and the
	air of each course. Plain data like Recipes.luau; layers are explained in Emitters.luau.

	Sizes fit a marker of scale 1. Scenery must never draw the eye away from the ball: few, slow, soft.
]]

export type Stream = {
	box: { number }?, -- width, height, depth of the space it fills; without one it comes out of a point
	front: boolean?, -- blows along the front of the marker (-Z) instead of up
	layers: { any },
}

local FLUTTER = { 0, -0.6, 0.3, -0.9, 0.2, -0.6, 0 }
local BREATHE = { { 0, 1 }, { 0.2, 0.15 }, { 0.75, 0.15 }, { 1, 1 } }
local BLINK = { 1, 0.05, 0.75, 0.05, 0.7, 0.1, 1 }

local function flying(colour: string, rate: number): any
	return {
		sprite = "confetti",
		rate = rate,
		life = { 2.4, 3.6 },
		speed = { 0.6, 1.6 },
		spread = 60,
		up = -1.6,
		size = { 0.42 },
		clear = BREATHE,
		colours = { colour },
		lit = 0.4,
		spin = { -140, 140 },
		stretch = FLUTTER,
	}
end

local Scenery = {}

local markers: { [string]: Stream } = {
	torch = {
		layers = {
			{
				sprite = "flame",
				rate = 11,
				life = { 0.45, 0.7 },
				speed = { 1.6, 2.8 },
				spread = 9,
				up = 1.5,
				size = { 0.75, 1, 0.15 },
				clear = { 0, 0, 0.5 },
				colours = { "FFE27A", "FF9A2F", "F2542F" },
				glow = 0.25,
				face = "upright",
				turn = { -12, 12 },
				spin = { -30, 30 },
			},
			{
				sprite = "dot",
				rate = 2,
				life = { 0.8, 1.1 },
				size = { 2.6, 3, 2.6 },
				clear = { 1, 0.72, 1 },
				colours = { "FFB35C" },
				glow = 0.9,
				locked = true,
			},
			{
				sprite = "spark",
				rate = 2,
				life = { 0.6, 1.1 },
				speed = { 2, 4 },
				spread = 22,
				up = 1,
				size = { 0.35, 0.3, 0 },
				colours = { "FFE27A", "FF7A2F" },
				glow = 0.6,
			},
		},
	},
	candle = {
		layers = {
			{
				sprite = "flame",
				rate = 7,
				life = { 0.4, 0.55 },
				speed = { 0.5, 0.9 },
				spread = 5,
				size = { 0.3, 0.42, 0.1 },
				clear = { 0, 0, 0.4 },
				colours = { "FFF0A8", "FFB347" },
				glow = 0.25,
				face = "upright",
				turn = { -6, 6 },
			},
			{
				sprite = "dot",
				rate = 1.5,
				life = { 1, 1.4 },
				size = { 1.3, 1.6, 1.3 },
				clear = { 1, 0.7, 1 },
				colours = { "FFC66B" },
				glow = 0.9,
				locked = true,
			},
		},
	},
	chimney_smoke = {
		layers = {
			{
				sprite = "puff",
				rate = 1.7,
				life = { 3, 4 },
				speed = { 1.8, 2.4 },
				spread = 7,
				size = { 0.5, 1.4, 2.1, 2.4 },
				clear = { 0.1, 0.25, 0.55, 1 },
				colours = { "FFFFFF", "EEF0F6" },
				lit = 0.6,
				spin = { -16, 16 },
			},
		},
	},
	steam = {
		layers = {
			{
				sprite = "puff",
				rate = 4,
				life = { 0.9, 1.5 },
				speed = { 1.6, 2.8 },
				spread = 12,
				size = { 0.3, 1, 1.4 },
				clear = { 0.25, 0.45, 1 },
				colours = { "FFFFFF" },
				lit = 0.4,
				spin = { -40, 40 },
			},
		},
	},
	sparks = {
		layers = {
			{
				sprite = "spark",
				rate = 9,
				life = { 0.25, 0.55 },
				speed = { 5, 11 },
				spread = 55,
				up = -24,
				size = { 0.65, 0.4, 0 },
				colours = { "FFF7D6", "FFC44D", "FF8A2F" },
				glow = 0.55,
			},
		},
	},
	embers = {
		box = { 2.4, 0.4, 2.4 },
		layers = {
			{
				sprite = "dot",
				rate = 6,
				life = { 1.4, 2.6 },
				speed = { 1.4, 3 },
				spread = 20,
				up = 0.6,
				size = { 0.34, 0.3, 0 },
				colours = { "FFD65C", "FF7A2F", "C23A1F" },
				glow = 0.5,
			},
		},
	},
	fireflies = {
		box = { 12, 4, 12 },
		layers = {
			{
				sprite = "dot",
				rate = 2.4,
				life = { 3.5, 5.5 },
				speed = { 0.4, 1 },
				spread = 180,
				size = { 0.55, 0.75, 0.55 },
				clear = BLINK,
				colours = { "E8FFA0", "B6F25C" },
				glow = 0.75,
			},
		},
	},
	pollen = {
		box = { 12, 4, 12 },
		layers = {
			{
				sprite = "dot",
				rate = 3,
				life = { 4, 6 },
				speed = { 0.3, 0.9 },
				spread = 180,
				size = { 0.3 },
				clear = BREATHE,
				colours = { "FFF6C8" },
				glow = 0.3,
			},
		},
	},
	leaves = {
		box = { 8, 1, 8 },
		layers = {
			{
				sprite = "leaf",
				rate = 1.5,
				life = { 3.4, 4.6 },
				speed = { 0.4, 1.2 },
				spread = 90,
				up = -0.75,
				size = { 0.55 },
				clear = BREATHE,
				colours = { "8CC95A", "E8A93D" },
				lit = 0.7,
				spin = { -110, 110 },
				stretch = FLUTTER,
			},
		},
	},
	bubbles = {
		box = { 2, 0.4, 2 },
		layers = {
			{
				sprite = "bubble",
				rate = 2.6,
				life = { 2, 3.4 },
				speed = { 1.2, 2.2 },
				spread = 14,
				size = { 0.15, 0.5, 0.6 },
				clear = { 0.1, 0.1, 0.1, 0.9 },
				colours = { "FFFFFF", "C4F0FF" },
				turn = { -15, 15 },
			},
		},
	},
	mist = {
		box = { 14, 0.6, 14 },
		layers = {
			{
				sprite = "dot",
				rate = 2.2,
				life = { 5, 7 },
				speed = { 0.3, 0.8 },
				spread = 85,
				size = { 5, 7.5, 8 },
				clear = { 1, 0.74, 0.8, 1 },
				colours = { "EAF2FF" },
				lit = 0.5,
			},
		},
	},
	splash_idle = {
		layers = {
			{
				sprite = "droplet",
				rate = 13,
				life = { 0.5, 0.75 },
				speed = { 7, 11 },
				spread = 16,
				up = -30,
				size = { 0.45, 0.4, 0.15 },
				clear = { 0, 0.05, 0.4 },
				colours = { "FFFFFF", "A8E6F5" },
				face = "along",
			},
			{
				sprite = "ring",
				rate = 1.6,
				life = { 1, 1.3 },
				size = { 0.6, 3 },
				clear = { 0.3, 1 },
				colours = { "FFFFFF" },
				face = "flat",
			},
		},
	},
	snow_gust = {
		box = { 5, 3, 1 },
		front = true,
		layers = {
			{
				sprite = "flake",
				rate = 7,
				life = { 1.2, 2 },
				speed = { 6, 10 },
				spread = 9,
				up = -1.5,
				size = { 0.2, 0.42, 0.3 },
				clear = { 0.3, 0, 1 },
				colours = { "FFFFFF", "D3EEFF" },
				spin = { -200, 200 },
			},
			{
				sprite = "puff",
				rate = 2,
				life = { 1, 1.6 },
				speed = { 5, 8 },
				spread = 7,
				size = { 0.8, 2.2 },
				clear = { 0.6, 1 },
				colours = { "FFFFFF" },
				lit = 0.5,
			},
		},
	},
	ice_glitter = {
		box = { 6, 0.3, 6 },
		layers = {
			{
				sprite = "spark",
				rate = 3,
				life = { 0.5, 0.9 },
				size = { 0, 0.85, 0 },
				colours = { "FFFFFF", "BFE9FF" },
				glow = 0.4,
				turn = { 0, 45 },
				spin = { 20, 60 },
			},
		},
	},
	magic_dust = {
		box = { 2.4, 0.4, 2.4 },
		layers = {
			{
				sprite = "star",
				rate = 4,
				life = { 1.4, 2.2 },
				speed = { 1, 2.4 },
				spread = 24,
				size = { 0, 0.42, 0.3, 0 },
				colours = { "pale", "tint" },
				glow = 0.25,
				spin = { -110, 110 },
			},
			{
				sprite = "dot",
				rate = 4,
				life = { 1.2, 2 },
				speed = { 0.8, 2 },
				spread = 30,
				size = { 0.3, 0.25, 0 },
				colours = { "tint" },
				glow = 0.6,
			},
		},
	},
	-- In the opening of a portal, which is 3 studs wide and looks along the front of the marker.
	portal = {
		front = true,
		layers = {
			{
				sprite = "swirl",
				rate = 1.4,
				life = { 1.5, 1.8 },
				size = { 3, 2.4, 1 },
				clear = { 1, 0.2, 0.2, 1 },
				colours = { "tint", "FFFFFF" },
				glow = 0.35,
				face = "flat",
				turn = { 0, 360 },
				spin = { 150, 210 },
				locked = true,
			},
			{
				sprite = "star",
				rate = 2.4,
				life = { 0.9, 1.4 },
				speed = { 1.2, 2.4 },
				spread = 50,
				size = { 0, 0.4, 0 },
				colours = { "pale", "tint" },
				glow = 0.25,
				spin = { -140, 140 },
			},
		},
	},
	wind = {
		box = { 2.2, 2.2, 0.4 },
		front = true,
		layers = {
			{
				sprite = "dot",
				rate = 7,
				life = { 0.6, 1 },
				speed = { 11, 17 },
				spread = 5,
				size = { 0.8, 1.2, 0.6 },
				clear = { 1, 0.2, 1 },
				colours = { "FFFFFF" },
				glow = 0.15,
				face = "along",
				stretch = { 3 },
			},
			{
				sprite = "swirl",
				rate = 1,
				life = { 0.9, 1.3 },
				speed = { 8, 12 },
				spread = 8,
				size = { 0.6, 1.5, 1.8 },
				clear = { 0.7, 0.4, 1 },
				colours = { "FFFFFF" },
				spin = { 200, 280 },
			},
		},
	},
	-- A cannon that waits only smokes a little. Effects.luau lights the fuse when a ball gets in.
	cannon_fuse = {
		layers = {
			{
				sprite = "puff",
				rate = 0.9,
				life = { 1.2, 1.7 },
				speed = { 0.8, 1.4 },
				spread = 10,
				size = { 0.15, 0.5, 0.75 },
				clear = { 0.3, 0.55, 1 },
				colours = { "FFFFFF", "DDE0EA" },
				lit = 0.6,
			},
		},
	},
	stardust = {
		box = { 3, 4, 3 },
		layers = {
			{
				sprite = "spark",
				rate = 3.5,
				life = { 1, 1.8 },
				speed = { 0.4, 1.2 },
				spread = 40,
				size = { 0, 0.6, 0 },
				colours = { "FFFFFF", "tint" },
				glow = 0.45,
				turn = { 0, 45 },
			},
		},
	},
	ghost_wisp = {
		box = { 3, 1.5, 3 },
		layers = {
			{
				sprite = "puff",
				rate = 1.1,
				life = { 2.4, 3.4 },
				speed = { 0.7, 1.4 },
				spread = 26,
				size = { 0.4, 0.95, 0.5 },
				clear = { 1, 0.3, 0.45, 1 },
				colours = { "pale", "tint" },
				glow = 0.3,
				stretch = { 0.2, 0.9 },
				turn = { -10, 10 },
			},
			{
				sprite = "dot",
				rate = 1.4,
				life = { 1.6, 2.6 },
				speed = { 0.6, 1.4 },
				spread = 40,
				size = { 0.2, 0.45, 0 },
				colours = { "tint" },
				glow = 0.7,
			},
		},
	},
	confetti_idle = {
		box = { 8, 1, 8 },
		layers = {
			flying("FF5D5D", 0.6),
			flying("FFD629", 0.6),
			flying("6DD66B", 0.6),
			flying("4C8DFF", 0.6),
			flying("C8A0FF", 0.6),
		},
	},
}

-- What "tint" means when a marker has no colour of its own.
local usual: { [string]: string } = {
	magic_dust = "C8A0FF",
	portal = "B071FF",
	stardust = "7DE8FF",
	ghost_wisp = "9FFFD0",
}

-- The box of air around the camera. The rates are for all of it.
local AIR_BOX = { 74, 30, 74 }

local air: { [string]: Stream } = {
	pollen = {
		box = AIR_BOX,
		layers = {
			{
				sprite = "dot",
				rate = 11,
				life = { 5, 8 },
				speed = { 0.5, 1.4 },
				spread = 180,
				size = { 0.3, 0.42, 0.3 },
				clear = BREATHE,
				colours = { "FFF3B8" },
				glow = 0.25,
			},
			{
				sprite = "petal",
				rate = 1.6,
				life = { 6, 8 },
				speed = { 0.8, 2 },
				spread = 120,
				up = -0.35,
				size = { 0.4 },
				clear = BREATHE,
				colours = { "FFFFFF", "FFE3EC" },
				lit = 0.5,
				spin = { -70, 70 },
				stretch = FLUTTER,
			},
		},
	},
	snow = {
		box = AIR_BOX,
		layers = {
			{
				sprite = "dot",
				rate = 26,
				life = { 5, 7 },
				speed = { 0.4, 1.4 },
				spread = 90,
				up = -0.9,
				size = { 0.38 },
				clear = BREATHE,
				colours = { "FFFFFF" },
			},
			{
				sprite = "flake",
				rate = 7,
				life = { 5, 7 },
				speed = { 0.4, 1.6 },
				spread = 90,
				up = -0.8,
				size = { 0.5 },
				clear = BREATHE,
				colours = { "FFFFFF", "DDF2FF" },
				spin = { -50, 50 },
			},
		},
	},
	spray = {
		box = AIR_BOX,
		layers = {
			{
				sprite = "dot",
				rate = 9,
				life = { 3, 5 },
				speed = { 0.8, 2 },
				spread = 100,
				up = -0.4,
				size = { 0.24, 0.32, 0.2 },
				clear = BREATHE,
				colours = { "FFFFFF", "D8F6F2" },
			},
			{
				sprite = "spark",
				rate = 2.4,
				life = { 0.8, 1.3 },
				size = { 0, 0.7, 0 },
				colours = { "FFFFFF", "FFE9B0" },
				glow = 0.35,
				turn = { 0, 45 },
			},
			{
				sprite = "feather",
				rate = 0.35,
				life = { 7, 8 },
				speed = { 0.8, 1.6 },
				spread = 80,
				up = -0.45,
				size = { 0.75 },
				clear = BREATHE,
				colours = { "FFFFFF" },
				lit = 0.4,
				spin = { -40, 40 },
				stretch = FLUTTER,
			},
		},
	},
	fireflies = {
		box = AIR_BOX,
		layers = {
			{
				sprite = "dot",
				rate = 7,
				life = { 4, 7 },
				speed = { 0.8, 1.8 },
				spread = 180,
				size = { 0.55, 0.8, 0.55 },
				clear = BLINK,
				colours = { "E8FFA0", "9FFFD0" },
				glow = 0.8,
			},
			{
				sprite = "dot",
				rate = 1.2,
				life = { 7, 8 },
				speed = { 0.4, 1 },
				spread = 100,
				size = { 7, 9, 8 },
				clear = { 1, 0.9, 0.9, 1 },
				colours = { "8C7BD6" },
			},
		},
	},
	stardust = {
		box = AIR_BOX,
		layers = {
			{
				sprite = "spark",
				rate = 9,
				life = { 2, 3.6 },
				speed = { 0.2, 0.7 },
				spread = 180,
				size = { 0, 0.6, 0.35, 0.6, 0 },
				colours = { "FFFFFF", "9FEFFF" },
				glow = 0.45,
				turn = { 0, 45 },
			},
			{
				sprite = "dot",
				rate = 8,
				life = { 4, 7 },
				speed = { 0.3, 1 },
				spread = 180,
				size = { 0.25 },
				clear = BREATHE,
				colours = { "FF9AE6", "22E3FF" },
				glow = 0.6,
			},
		},
	},
}

Scenery.markers = markers
Scenery.usual = usual
Scenery.air = air

return Scenery
