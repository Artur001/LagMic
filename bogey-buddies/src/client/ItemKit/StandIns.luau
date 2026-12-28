--!strict
--[[
	Simple versions of the item props in the format of a prop file (docs/CONTENT_FORMAT.md): used until the artist's prop
	with the same name exists, and for the small bits that never need a sculpted one.
	Rows are: shape, position, three angles, size, number of the paint.
]]

local ArtTypes = require(script.Parent.Parent.World.ArtTypes)

type Row = { any }

local function art(paints: { { any } }, rows: { Row }): ArtTypes.Art
	return {
		paints = paints,
		pieces = { { name = "item", look = "painted", color = paints[1][1], tint = true, parts = rows } },
	}
end

local function box(): ArtTypes.Art
	local rows: { Row } = {
		{ "B", 0, 0, 0, 0, 0, 0, 1.5, 1.5, 1.5, 1 },
		-- felt patches
		{ "B", 0, 0, 0, 0, 0, 0, 1.58, 1.14, 1.14, 2 },
		{ "B", 0, 0, 0, 0, 0, 0, 1.14, 1.58, 1.14, 2 },
		{ "B", 0, 0, 0, 0, 0, 0, 1.14, 1.14, 1.58, 2 },
		-- ribbon, both ways
		{ "B", 0, 0, 0, 0, 0, 0, 1.66, 1.66, 0.3, 3 },
		{ "B", 0, 0, 0, 0, 0, 0, 0.3, 1.66, 1.66, 3 },
		-- a slightly lopsided bow
		{ "S", -0.36, 1.02, 0.02, 0, 0, 28, 0.78, 0.36, 0.42, 3 },
		{ "S", 0.38, 1.05, -0.02, 0, 0, -34, 0.82, 0.38, 0.42, 3 },
		{ "S", 0, 0.92, 0, 0, 0, 0, 0.34, 0.34, 0.34, 4 },
	}
	for turn = 0, 3 do
		local angle = turn * math.pi / 2
		local x, z = math.sin(angle), math.cos(angle)
		table.insert(rows, { "C", x * 0.82, -0.02, z * 0.82, 0, turn * 90 + 90, 0, 0.16, 0.62, 0.62, 4 })
	end
	return art({
		{ "F4EBD9", "SmoothPlastic" },
		{ "FFCA3A", "Fabric" },
		{ "2E8296", "Fabric" },
		{ "C8446C", "SmoothPlastic" },
	}, rows)
end

local function goo(): ArtTypes.Art
	return art({
		{ "8CE05A", "SmoothPlastic", 0.08, 0.06 },
		{ "6DBE3F", "SmoothPlastic", 0, 0.06 },
		{ "C9F58F", "SmoothPlastic", 0.15, 0.1 },
	}, {
		{ "S", 0, 0, 0, 0, 0, 0, 2.3, 0.3, 2.1, 1 },
		{ "S", 0.95, 0, 0.35, 0, 20, 0, 1.25, 0.24, 1.05, 1 },
		{ "S", -0.8, 0, 0.7, 0, -40, 0, 1.3, 0.26, 1, 1 },
		{ "S", -0.75, 0, -0.75, 0, 35, 0, 1.15, 0.24, 1.05, 1 },
		{ "S", 0.55, 0, -0.95, 0, 70, 0, 1.1, 0.26, 1, 1 },
		{ "S", 0.05, 0.05, -0.05, 0, 15, 0, 1.5, 0.28, 1.25, 2 },
		{ "S", 0.42, 0.13, 0.3, 0, 0, 0, 0.34, 0.26, 0.34, 3 },
		{ "S", -0.38, 0.12, -0.22, 0, 0, 0, 0.24, 0.2, 0.24, 3 },
		{ "S", 1.6, 0, -0.5, 0, 30, 0, 0.42, 0.2, 0.34, 1 },
	})
end

local function spring(): ArtTypes.Art
	return art({
		{ "FFCA3A", "SmoothPlastic" },
		{ "C9D2F0", "Metal", 0, 0.15 },
		{ "E4572E", "SmoothPlastic" },
	}, {
		{ "C", 0, 0.07, 0, 0, 0, 90, 0.14, 1, 1, 1 },
		{ "C", 0, 0.24, 0, 0, 0, 102, 0.1, 0.72, 0.72, 2 },
		{ "C", 0, 0.42, 0, 0, 0, 78, 0.1, 0.72, 0.72, 2 },
		{ "C", 0, 0.6, 0, 0, 0, 102, 0.1, 0.72, 0.72, 2 },
		{ "C", 0, 0.78, 0, 0, 0, 78, 0.1, 0.72, 0.72, 2 },
		{ "C", 0, 0.5, 0, 0, 0, 90, 0.7, 0.4, 0.4, 3 },
		{ "C", 0, 0.94, 0, 0, 0, 90, 0.12, 1, 1, 1 },
	})
end

-- One dash of a ray that runs into the cup.
local function ray(): ArtTypes.Art
	return art({ { "FF5D5D", "SmoothPlastic" }, { "F8F8F8", "SmoothPlastic" } }, {
		{ "B", 0, 0, 0.14, 0, 0, 0, 0.24, 0.09, 0.62, 1 },
		{ "B", 0, 0, -0.32, 0, 0, 0, 0.24, 0.09, 0.3, 2 },
	})
end

local function chip(): ArtTypes.Art
	return art({ { "FFFFFF", "SmoothPlastic" } }, { { "B", 0, 0, 0, 0, 0, 0, 0.3, 0.3, 0.12, 1 } })
end

local MAKERS: { [string]: () -> ArtTypes.Art } = {
	item_box = box,
	goo_puddle = goo,
	item_spring = spring,
	magnet_ray = ray,
	chip = chip,
}

local StandIns = {}

function StandIns.get(name: string): ArtTypes.Art
	return MAKERS[name]()
end

return StandIns
