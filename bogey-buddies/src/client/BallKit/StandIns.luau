--!strict
--[[
	Simple balls and hats for everything in the catalog that the artist has not made yet, in the format of a prop file
	(docs/CONTENT_FORMAT.md). Once a prop ball_<id> or hat_<id> exists, its stand-in is not used any more.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArtTypes = require(script.Parent.Parent.World.ArtTypes)
local Catalog = require(ReplicatedStorage.Shared.Catalog)

type Row = { any }

local StandIns = {}

local RING_STRIPS, RING_RADIUS = 12, 0.72

-- A disc through the middle of the ball shows as a band. Angles say which way its axis points.
local function band(width: number, ry: number, rz: number, paint: number): Row
	return { "C", 0, 0, 0, 0, ry, rz, width, 1.02, 1.02, paint }
end

-- A smaller ball that looks out of the big one shows as a round spot. A longer `size` makes a wider spot.
local function spot(x: number, y: number, z: number, size: number, paint: number): Row
	local out = (0.525 - size / 2) / math.sqrt(x * x + y * y + z * z)
	return { "S", x * out, y * out, z * out, 0, 0, 0, size, size, size, paint }
end

local BODY: Row = { "S", 0, 0, 0, 0, 0, 0, 1, 1, 1, 1 }

local PATTERNS: { [string]: { Row } } = {
	band = { BODY, band(0.26, 0, 90, 2) },
	cross = { BODY, band(0.12, 0, 0, 2), band(0.12, 90, 0, 2) },
	stripes = { BODY, band(0.1, 0, 0, 2), band(0.1, 60, 0, 2), band(0.1, 120, 0, 2), spot(0, 1, 0, 0.5, 2) },
	poles = { BODY, spot(0, 1, 0, 0.72, 2), spot(0, -1, 0, 0.72, 2), band(0.05, 0, 90, 2) },
	spots = {
		BODY,
		spot(1, 0.4, 0, 0.4, 2),
		spot(-1, -0.3, 0.3, 0.46, 2),
		spot(0, 1, 0.5, 0.42, 2),
		spot(0.2, -1, -0.4, 0.44, 2),
		spot(0.3, 0.2, 1, 0.38, 2),
		spot(-0.4, 0.3, -1, 0.4, 2),
	},
}

-- pattern, material of the ball, material of the pattern
local SKINS: { [string]: { string } } = {
	felt = { "cross", "Fabric", "Fabric" },
	pinwheel = { "stripes", "Metal", "Metal" },
	wood = { "poles", "Wood", "Wood" },
	beach = { "stripes", "SmoothPlastic", "SmoothPlastic" },
	clay = { "poles", "SmoothPlastic", "SmoothPlastic" },
	yarn = { "cross", "Fabric", "Fabric" },
	melon = { "stripes", "SmoothPlastic", "SmoothPlastic" },
	cookie = { "spots", "Sand", "SmoothPlastic" },
	sock = { "cross", "Fabric", "Fabric" },
	button = { "spots", "SmoothPlastic", "SmoothPlastic" },
	candy = { "stripes", "SmoothPlastic", "SmoothPlastic" },
	ladybird = { "spots", "SmoothPlastic", "SmoothPlastic" },
	moon = { "spots", "Slate", "Slate" },
	marble = { "cross", "Glass", "SmoothPlastic" },
	chess = { "cross", "Wood", "Wood" },
	cactus = { "stripes", "Fabric", "Fabric" },
	hedgehog = { "poles", "Fabric", "Fabric" },
	tin = { "band", "Metal", "Metal" },
	peeper = { "spots", "SmoothPlastic", "SmoothPlastic" },
	lava = { "cross", "Basalt", "Neon" },
	disco = { "stripes", "Foil", "Foil" },
	geode = { "spots", "Slate", "Neon" },
	snowglobe = { "band", "Glass", "SmoothPlastic" },
	friendship = { "stripes", "Fabric", "Fabric" },
	galaxy = { "cross", "SmoothPlastic", "Neon" },
	dragon = { "spots", "SmoothPlastic", "Metal" },
	clockwork = { "stripes", "Metal", "SmoothPlastic" },
	gold = { "band", "Metal", "Metal" },
}

-- An upright cylinder, as wide as `width`, from `y` upwards.
local function tier(y: number, width: number, height: number, paint: number): Row
	return { "C", 0, y + height / 2, 0, 0, 0, 90, height, width, width, paint }
end

local function bobble(y: number, size: number, paint: number): Row
	return { "S", 0, y + size / 2, 0, 0, 0, 0, size, size, size, paint }
end

local SHAPES: { [string]: { Row } } = {
	cone = {
		tier(-0.06, 0.56, 0.18, 1),
		tier(0.12, 0.42, 0.18, 2),
		tier(0.3, 0.28, 0.18, 1),
		tier(0.48, 0.15, 0.16, 2),
		bobble(0.6, 0.18, 1),
	},
	brim = { tier(-0.06, 0.84, 0.09, 1), tier(0.03, 0.52, 0.14, 2), tier(0.17, 0.52, 0.34, 1) },
	cap = {
		tier(-0.12, 0.74, 0.16, 2),
		{ "S", 0, 0.02, 0, 0, 0, 0, 0.68, 0.46, 0.68, 1 },
		bobble(0.2, 0.18, 2),
	},
	flat = { tier(-0.05, 0.8, 0.12, 1), { "S", 0, 0.06, 0, 0, 0, 0, 0.36, 0.22, 0.36, 2 } },
	nest = { tier(-0.08, 0.72, 0.2, 1), bobble(0.02, 0.42, 2) },
	float = { tier(0.34, 0.66, 0.1, 1), tier(-0.05, 0.08, 0.4, 2) },
}

local HATS: { [string]: string } = {
	party = "cone",
	cone = "cone",
	wizard = "cone",
	tophat = "brim",
	chef = "brim",
	pirate = "brim",
	crown = "brim",
	carousel = "brim",
	beanie = "cap",
	propeller = "cap",
	birdie = "nest",
	duck = "nest",
	halo = "float",
	umbrella = "float",
	antenna = "float",
}

local function piece(rows: { Row }, usual: string, tint: boolean): ArtTypes.Piece
	return { name = "standin", look = "painted", color = usual, tint = tint, parts = rows }
end

function StandIns.skin(entry: Catalog.Entry): ArtTypes.Art
	local style = SKINS[entry.id] or { "band", "SmoothPlastic", "SmoothPlastic" }
	local main, second = entry.colours[1], entry.colours[2]
	local body, pattern = {}, {}
	for index, row in PATTERNS[style[1]] do
		table.insert(if index == 1 then body else pattern, row)
	end
	return {
		paints = {
			{ main, style[2], if style[2] == "Glass" then 0.35 else 0 },
			{ second, style[3] },
		},
		pieces = { piece(body, main, true), piece(pattern, second, false) },
	}
end

function StandIns.hat(entry: Catalog.Entry): ArtTypes.Art
	local main, second = entry.colours[1], entry.colours[2]
	local art: ArtTypes.Art = {
		paints = { { main, "SmoothPlastic" }, { second, "SmoothPlastic" } },
		pieces = { piece(SHAPES[HATS[entry.id] or "flat"], main, false) },
	}
	if entry.id == "propeller" then
		local blade = piece({ { "B", 0, 0.42, 0, 0, 0, 8, 0.8, 0.06, 0.14, 2 } }, second, false)
		blade.decor = 1
		table.insert(art.pieces :: { ArtTypes.Piece }, blade)
		art.movers = { { kind = "Spin", pivot = { 0, 0.42, 0 }, axis = { 0, 1, 0 }, period = 0.8 } }
	end
	return art
end

-- A ring of paper strips, like a paper chain, for the ball that is only for practice. It stands off the ball so that it
-- never touches the pattern, and high enough to be seen from behind and above.
local function paperRing(): { Row }
	local rows = {}
	local width = 2 * RING_RADIUS * math.tan(math.pi / RING_STRIPS) + 0.03
	for index = 1, RING_STRIPS do
		local angle = (index - 1) * 2 * math.pi / RING_STRIPS
		rows[index] = {
			"B",
			RING_RADIUS * math.sin(angle),
			0,
			RING_RADIUS * math.cos(angle),
			0,
			math.deg(angle),
			0,
			width,
			0.24,
			0.05,
			index % 2 + 1,
		}
	end
	return rows
end

-- What wraps a ball: ice, a bubble, the paper ring, or the odd shape that Shape Swap turns it into.
function StandIns.wrap(name: string): ArtTypes.Art
	local paint: Row, rows: { Row }
	if name == "ice_shell" then
		paint = { "BFE6FF", "Glass", 0.45, 0.1 }
		rows = {
			{ "B", 0, 0, 0, 0, 0, 0, 0.98, 0.98, 0.98, 1 },
			{ "B", 0, 0, 0, 45, 35, 0, 0.94, 0.94, 0.94, 1 },
		}
	elseif name == "bubble_shell" then
		paint = { "D7F3FF", "Glass", 0.7, 0.15 }
		rows = { { "S", 0, 0, 0, 0, 0, 0, 1.24, 1.24, 1.24, 1 } }
	elseif name == "paper_ring" then
		return {
			paints = { { "FFFDF6", "SmoothPlastic" }, { "57B8FF", "SmoothPlastic" } },
			pieces = { piece(paperRing(), "FFFDF6", false) },
		}
	elseif name == "shape_egg" then
		paint = { "FFF6E0", "SmoothPlastic" }
		rows =
			{ { "S", 0, 0, 0, 0, 0, 0, 0.92, 1.24, 0.92, 1 }, { "S", 0, 0.24, 0, 0, 0, 0, 0.8, 0.6, 0.8, 2 } }
	elseif name == "shape_star" then
		paint = { "FFD629", "SmoothPlastic" }
		rows = {
			{ "B", 0, 0, 0, 0, 0, 0, 1.1, 0.4, 0.4, 1 },
			{ "B", 0, 0, 0, 0, 0, 72, 1.1, 0.4, 0.4, 1 },
			{ "B", 0, 0, 0, 0, 0, 144, 1.1, 0.4, 0.4, 1 },
			{ "S", 0, 0, 0, 0, 0, 0, 0.7, 0.7, 0.62, 2 },
		}
	else
		paint = { "8CE05A", "SmoothPlastic" }
		rows = { { "B", 0, 0, 0, 0, 0, 0, 0.9, 0.9, 0.9, 1 }, { "B", 0, 0, 0, 0, 0, 0, 0.93, 0.5, 0.5, 2 } }
	end
	return {
		paints = { paint, { "FF8A5C", "SmoothPlastic" } },
		pieces = { piece(rows, paint[1] :: string, false) },
	}
end

return StandIns
