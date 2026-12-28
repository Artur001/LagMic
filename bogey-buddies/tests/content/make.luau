-- Writes the small, plain courses that the game tests play on, so that tests do not depend on the real ones.
-- Run from the project root: rosim tests/content/make.luau
local OUT = "tests/content"
local COURSES = { "clover", "frost", "cove", "manor" }

local function box(surface, x, y, z, sx, sy, sz, extra)
	local solid = {
		shape = "Box",
		surface = surface,
		pos = { x, y, z },
		right = { 1, 0, 0 },
		up = { 0, 1, 0 },
		half = { sx / 2, sy / 2, sz / 2 },
	}
	for key, value in extra or {} do
		solid[key] = value
	end
	return solid
end

local function part(paint, x, y, z, sx, sy, sz)
	return { "B", x, y, z, 0, 0, 0, sx, sy, sz, paint }
end

-- A straight lane towards -Z. Some have water beside the green, some a gate that slides across.
local function hole(course, index)
	local length = 18 + index * 4
	local cupZ = -length + 5
	local middle = 3 - length / 2
	local solids = {
		box("Turf", 0, -0.5, middle, 10, 1, length),
		box("Wall", -5.5, 0.5, middle, 1, 3, length),
		box("Wall", 5.5, 0.5, middle, 1, 3, length),
		box("Wall", 0, 0.5, 3.5, 12, 3, 1),
		box("Wall", 0, 0.5, 2.5 - length, 12, 3, 1),
	}
	local movers, zones, pieces = {}, {}, {}
	if index % 3 == 0 then
		movers[1] = { kind = "Slide", pivot = { -3, 0.7, middle }, axis = { 6, 0, 0 }, period = 4 }
		table.insert(solids, box("Wood", -3, 0.7, middle, 3, 1.4, 0.8, { mover = 1 }))
		table.insert(
			pieces,
			{ name = "gate", look = "painted", mover = 1, parts = { part(3, -3, 0.7, middle, 3, 1.4, 0.8) } }
		)
	end
	if index % 4 == 0 then
		table.insert(zones, {
			kind = "Water",
			pos = { 3, 0.1, cupZ - 1 },
			right = { 1, 0, 0 },
			up = { 0, 1, 0 },
			half = { 1.5, 0.3, 2 },
			power = 1,
		})
	end
	table.insert(
		pieces,
		{ name = "lane", look = "painted", parts = { part(1, 0, -0.5, middle, 10, 1, length) } }
	)
	table.insert(pieces, {
		name = "rails",
		look = "painted",
		parts = {
			part(2, -5.5, 0.5, middle, 1, 3, length),
			part(2, 5.5, 0.5, middle, 1, 3, length),
			part(2, 0, 0.5, 3.5, 12, 3, 1),
			part(2, 0, 0.5, 2.5 - length, 12, 3, 1),
		},
	})
	local path = {}
	for z = 0, cupZ, -4 do
		table.insert(path, { 0, 0, z })
	end
	table.insert(path, { 0, 0, cupZ })
	return {
		format = 1,
		id = `{course}_{index}`,
		course = course,
		index = index,
		name = `Test {index}`,
		par = if index > 6 then 3 else 2,
		physics = {
			tee = { 0, 0, 0 },
			look = { 0, 0, -1 },
			cup = { 0, 0, cupZ },
			cupUp = { 0, 1, 0 },
			killY = -30,
			boundsMin = { -80, -60, -length - 80 },
			boundsMax = { 80, 160, 80 },
			verts = {},
			tris = {},
			surfaces = {},
			solids = solids,
			movers = movers,
			zones = zones,
		},
		path = path,
		gallery = { 18, 0, middle, 0, 90, 0, 16, 8 },
		flyover = {
			{ 0, 14, cupZ - 12, 0, 0, cupZ },
			{ 12, 10, middle, 0, 0, middle },
			{ 0, 7, 14, 0, 0, -4 },
		},
		art = {
			paints = { { "6DBE4F", "Fabric" }, { "F4EBD9", "WoodPlanks" }, { "E4572E", "Wood" } },
			movers = {},
			pieces = pieces,
			props = {},
			lights = {},
			effects = {},
			sounds = {},
		},
	}
end

local function prop(name, size, parts, paints)
	return {
		format = 1,
		name = name,
		size = size,
		paints = paints,
		movers = {},
		pieces = { { name = "body", look = "painted", parts = parts } },
		lights = {},
		effects = {},
		sounds = {},
	}
end

local function write(path, value)
	host.writeFile(`{OUT}/{path}`, host.jsonEncode(value) .. "\n")
end

for order, course in COURSES do
	local ids = {}
	for index = 1, 9 do
		local doc = hole(course, index)
		table.insert(ids, doc.id)
		write(`holes/{doc.id}.json`, doc)
	end
	write(`courses/{course}.json`, {
		format = 1,
		id = course,
		name = `Test {course}`,
		tagline = "For tests only",
		difficulty = order,
		holes = ids,
		music = `music_{course}`,
		ambience = "meadow",
		air = "pollen",
		cover = `cover_{course}`,
		flag = "FF6B6B",
		accent = "FFCA3A",
		titleFont = "FredokaOne",
		lighting = { Lighting = { ClockTime = 12, Brightness = 2 } },
		terrainColors = { Grass = "6FA84F" },
	})
end

write("holes/clubhouse.json", {
	format = 1,
	id = "clubhouse",
	course = "clubhouse",
	index = 0,
	name = "Clubhouse",
	par = 0,
	walk = { { "B", 0, -0.5, 0, 0, 0, 0, 60, 1, 60 } },
	spots = {
		spawn = { { -8, 0, 12, 0, 0, 0 }, { 0, 0, 12, 0, 0, 0 }, { 8, 0, 12, 0, 0, 0 } },
		podium = { { 0, 3, -10, 0, 180, 0 }, { -4, 2, -10, 0, 180, 0 }, { 4, 1, -10, 0, 180, 0 } },
		beside = { { -8, 1, -9, 0, 180, 0 }, { 8, 1, -9, 0, 180, 0 } },
		board = { 16, 6, -12, 0, 200, 0 },
	},
	art = {
		paints = { { "B27C48", "WoodPlanks" } },
		movers = {},
		pieces = { { name = "floor", look = "painted", parts = { part(1, 0, -0.5, 0, 60, 1, 60) } } },
		props = {},
		lights = {},
		effects = {},
		sounds = {},
	},
})

local white = { { "FFFFFF", "SmoothPlastic" } }
write(
	"props/cup.json",
	prop("cup", { 2.6, 0.2, 2.6 }, { { "C", 0, 0.02, 0, 0, 0, 90, 0.04, 2.6, 2.6, 1 } }, white)
)
write("props/tee_marker.json", prop("tee_marker", { 5, 0.05, 5 }, { part(1, 0, 0.02, 0, 5, 0.04, 5) }, white))
write("props/gallery.json", prop("gallery", { 16, 3, 8 }, { part(1, 0, -0.25, 0, 16, 0.5, 8) }, white))
local flag = prop("flag", { 2, 7, 0.3 }, { { "C", 0, 3.5, 0, 0, 0, 90, 7, 0.2, 0.2, 1 } }, white)
flag.pieces[1].name = "pole"
table.insert(
	flag.pieces,
	{ name = "cloth", look = "painted", tint = true, parts = { part(1, 1, 6.2, 0, 2, 1.4, 0.1) } }
)
write("props/flag.json", flag)
write(
	"looks.json",
	{ painted = { material = "SmoothPlastic", studs = 1, transparency = 0, reflectance = 0 } }
)
write("art/index/test.json", { format = 1, files = {}, meshes = {}, looks = {}, images = {} })
print("test courses written")
