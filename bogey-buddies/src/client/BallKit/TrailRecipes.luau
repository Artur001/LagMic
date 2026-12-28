--!strict
--[[
	What the trails of the catalog are made of. Three building blocks, played by Trails.luau:

	- bands: Roblox trails that hang on the ball
	- flocks: particles, given off by the way rolled, so that a trail looks the same at every speed and ends by itself
	- stamps: small things laid on the lane behind the ball, one after the other; the oldest sinks into the ground

	Colours are numbers of the catalog's colours; the first one is the racer's colour if the catalog says so.
]]

export type Band = {
	colours: { number }, -- from the ball to the end
	width: number,
	life: number, -- seconds
	longest: number?, -- studs
	flat: boolean?, -- lies on the ground instead of turning towards the camera
	stands: boolean?, -- stands upright like a curtain
	x: number?, -- to the side
	y: number?, -- up from the middle of the ball
	clear: number?, -- transparency at the ball
	glow: number?,
	taper: number?, -- share of the width that is left at the end
	move: ("Wave" | "Twist" | "Jump")?,
	phase: number?, -- of the movement, 0 to 1
}

export type Flock = {
	sprite: string,
	colours: { number }, -- one after the other
	perStud: number,
	life: { number },
	speed: { number },
	size: { number }, -- at birth, at the end
	up: number, -- acceleration
	spread: number?, -- degrees around straight up, default all directions
	y: number?,
	turn: number?, -- fastest rotation, degrees per second
	upright: boolean?, -- starts without a random rotation
	flutter: boolean?, -- turns over like paper
	clear: number?,
	glow: number?,
	drag: number?,
}

export type Stamp = {
	every: number, -- studs
	life: number,
	count: number, -- so many at a time
	parts: { { any } }, -- shape, x, y, z, length, height, width, colour number (0 = changes with every stamp)
	side: number?, -- left and right of the way in turns
	loose: boolean?, -- turned at random and a little larger or smaller
	gloss: number?,
}

export type Recipe = { bands: { Band }?, flocks: { Flock }?, stamp: Stamp? }

local function stripe(number: number): Band
	return {
		colours = { number },
		width = 0.18,
		life = 0.9,
		longest = 26,
		flat = true,
		x = (number - 3.5) * 0.17,
		y = -0.28,
		clear = 0.1,
	}
end

-- One curtain of light is woven from four bands above each other that wave together.
local function curtain(number: number, colours: { number }): Band
	return {
		colours = colours,
		width = 0.5,
		life = 1,
		longest = 26,
		stands = true,
		y = (number - 1) * 0.5 - 0.1,
		clear = 0.1 + number * 0.15,
		glow = 1,
		move = "Wave",
	}
end

local recipes: { [string]: Recipe } = {
	ribbon = {
		bands = { { colours = { 1, 2 }, width = 0.72, life = 0.5, longest = 16, clear = 0.15, taper = 0.1 } },
	},
	chalk = {
		bands = {
			{ colours = { 1 }, width = 0.34, life = 2.4, longest = 40, flat = true, y = -0.44, clear = 0.2 },
		},
		flocks = {
			{
				sprite = "dot",
				colours = { 1 },
				perStud = 0.5,
				life = { 0.3, 0.6 },
				speed = { 0.5, 1.5 },
				size = { 0.2, 0.5 },
				up = 0.5,
				y = -0.4,
				clear = 0.5,
			},
		},
	},
	stitches = {
		stamp = { every = 0.95, life = 2.2, count = 22, parts = { { "C", 0, 0, 0, 0.56, 0.17, 0.17, 1 } } },
	},
	paint = {
		stamp = {
			every = 1.7,
			life = 2.5,
			count = 12,
			loose = true,
			gloss = 0.12,
			parts = {
				{ "D", 0, 0.005, 0, 0.8, 0.05, 0.8, 0 },
				{ "D", 0.42, 0.005, 0.2, 0.34, 0.05, 0.34, 0 },
				{ "D", -0.3, 0.005, -0.48, 0.22, 0.05, 0.22, 0 },
			},
		},
	},
	bubbles = {
		flocks = {
			{
				sprite = "bubble",
				colours = { 1, 2 },
				perStud = 0.45,
				life = { 0.9, 1.7 },
				speed = { 0.8, 2 },
				size = { 0.25, 0.62 },
				up = 1.4,
				spread = 70,
				clear = 0.1,
				glow = 0.3,
				drag = 0.8,
			},
		},
	},
	petals = {
		flocks = {
			{
				sprite = "petal",
				colours = { 1, 2 },
				perStud = 0.55,
				life = { 1, 1.8 },
				speed = { 1, 2.5 },
				size = { 0.42, 0.36 },
				up = -2.2,
				spread = 80,
				y = 0.3,
				turn = 140,
				flutter = true,
				drag = 1,
			},
		},
	},
	footprints = {
		stamp = {
			every = 0.9,
			life = 2.4,
			count = 14,
			side = 0.24,
			parts = {
				{ "D", 0, 0.005, 0.05, 0.3, 0.04, 0.3, 1 },
				{ "D", -0.13, 0.005, -0.17, 0.12, 0.04, 0.12, 1 },
				{ "D", 0, 0.005, -0.22, 0.13, 0.04, 0.13, 1 },
				{ "D", 0.13, 0.005, -0.17, 0.12, 0.04, 0.12, 1 },
			},
		},
	},
	snow = {
		flocks = {
			{
				sprite = "flake",
				colours = { 1, 2 },
				perStud = 0.9,
				life = { 0.9, 1.6 },
				speed = { 0.4, 1.4 },
				size = { 0.34, 0.26 },
				up = -2,
				y = 1.1,
				turn = 90,
				glow = 0.2,
			},
		},
	},
	stars = {
		flocks = {
			{
				sprite = "star",
				colours = { 1, 2 },
				perStud = 0.6,
				life = { 0.6, 1.1 },
				speed = { 0.8, 2.6 },
				size = { 0.6, 0.1 },
				up = -1,
				turn = 160,
				glow = 0.3,
				drag = 1,
			},
		},
	},
	notes = {
		flocks = {
			{
				sprite = "note",
				colours = { 1, 2, 3 },
				perStud = 0.26,
				life = { 0.9, 1.5 },
				speed = { 1.5, 3 },
				size = { 0.5, 0.75 },
				up = 1,
				spread = 35,
				y = 0.4,
				turn = 30,
				upright = true,
				drag = 1,
			},
		},
	},
	sparks = {
		bands = {
			{ colours = { 1, 2 }, width = 0.22, life = 0.25, longest = 8, clear = 0, glow = 1, taper = 0 },
		},
		flocks = {
			{
				sprite = "spark",
				colours = { 1, 2 },
				perStud = 1.5,
				life = { 0.22, 0.5 },
				speed = { 5, 13 },
				size = { 0.42, 0 },
				up = -38,
				spread = 70,
				glow = 1,
			},
		},
	},
	rainbow = { bands = { stripe(1), stripe(2), stripe(3), stripe(4), stripe(5), stripe(6) } },
	static = {
		bands = {
			{
				colours = { 1, 2 },
				width = 0.2,
				life = 0.22,
				longest = 9,
				clear = 0,
				glow = 1,
				taper = 0.3,
				move = "Jump",
			},
			{
				colours = { 2, 1 },
				width = 0.13,
				life = 0.3,
				longest = 12,
				clear = 0.1,
				glow = 1,
				taper = 0,
				move = "Jump",
			},
		},
		flocks = {
			{
				sprite = "lightning",
				colours = { 1 },
				perStud = 0.35,
				life = { 0.12, 0.25 },
				speed = { 1, 4 },
				size = { 0.8, 0.3 },
				up = 0,
				glow = 1,
			},
		},
	},
	comet = {
		bands = {
			{
				colours = { 1, 2, 3 },
				width = 1.05,
				life = 0.55,
				longest = 18,
				clear = 0.1,
				glow = 0.9,
				taper = 0,
			},
			{ colours = { 1 }, width = 0.45, life = 0.3, longest = 10, clear = 0, glow = 1, taper = 0 },
		},
		flocks = {
			{
				sprite = "flame",
				colours = { 2, 3 },
				perStud = 0.7,
				life = { 0.4, 0.9 },
				speed = { 0.5, 3 },
				size = { 0.4, 0.05 },
				up = 2.5,
				turn = 120,
				glow = 0.8,
				drag = 1,
			},
		},
	},
	gilded = {
		bands = {
			{
				colours = { 1, 2 },
				width = 0.3,
				life = 0.8,
				longest = 16,
				clear = 0.05,
				glow = 0.8,
				taper = 0.2,
			},
		},
		flocks = {
			{
				sprite = "star",
				colours = { 1, 2 },
				perStud = 0.5,
				life = { 0.5, 1.1 },
				speed = { 0.3, 1.2 },
				size = { 0.34, 0.05 },
				up = 0.8,
				turn = 60,
				glow = 0.9,
			},
		},
	},
	aurora = {
		bands = { curtain(1, { 1 }), curtain(2, { 1, 2 }), curtain(3, { 2, 3 }), curtain(4, { 3 }) },
		flocks = {
			{
				sprite = "star",
				colours = { 1, 3 },
				perStud = 0.3,
				life = { 0.7, 1.4 },
				speed = { 0.2, 1 },
				size = { 0.1, 0.38 },
				up = 0.6,
				y = 0.9,
				turn = 60,
				glow = 1,
			},
		},
	},
	confetti = {
		flocks = {
			{
				sprite = "confetti",
				colours = { 1, 2, 3, 4 },
				perStud = 0.8,
				life = { 0.9, 1.6 },
				speed = { 1.5, 4 },
				size = { 0.34, 0.3 },
				up = -4,
				spread = 60,
				turn = 300,
				flutter = true,
				drag = 1.2,
			},
		},
	},
	ghost = {
		bands = {
			{
				colours = { 1, 2 },
				width = 0.6,
				life = 0.6,
				longest = 14,
				clear = 0.55,
				glow = 0.6,
				taper = 0,
			},
		},
		flocks = {
			{
				sprite = "swirl",
				colours = { 1, 2 },
				perStud = 0.32,
				life = { 0.8, 1.4 },
				speed = { 1, 2.2 },
				size = { 0.45, 0.95 },
				up = 1.6,
				spread = 30,
				y = 0.2,
				turn = 110,
				clear = 0.35,
				glow = 0.6,
				drag = 0.6,
			},
		},
	},
	duo = {
		bands = {
			{
				colours = { 1 },
				width = 0.3,
				life = 0.75,
				longest = 22,
				clear = 0.05,
				taper = 0.4,
				move = "Twist",
			},
			{
				colours = { 2 },
				width = 0.3,
				life = 0.75,
				longest = 22,
				clear = 0.05,
				taper = 0.4,
				move = "Twist",
				phase = 0.5,
			},
		},
		flocks = {
			{
				sprite = "heart",
				colours = { 2 },
				perStud = 0.2,
				life = { 0.7, 1.1 },
				speed = { 1, 1.8 },
				size = { 0.35, 0.6 },
				up = 1,
				spread = 25,
				y = 0.4,
				turn = 20,
				upright = true,
				glow = 0.2,
			},
		},
	},
}

return recipes
