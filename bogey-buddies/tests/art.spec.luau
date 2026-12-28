--[[
	Tests for showing holes: imported art, the hole builder, moving scenery, terrain and themes.
	Run from the project root: rosim tests/art.spec.luau

	Everything runs in the simulated engine with the real scripts from src/. The art files, holes and props are small
	hand-made ones, written down below, so that every expected position can be worked out on paper.
]]
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Engine = load("sim/lib/engine/init.luau")
local test, check, near, equal = T.test, T.check, T.near, T.equal

-- ------------------------------------------------------------ a place file, written by hand

local function node(className, name, children, props)
	return { c = className, n = name, k = children, p = props }
end

-- A Luau literal, so that content files become ModuleScripts like Rojo makes them.
local function literal(value)
	if type(value) == "string" then
		return string.format("%q", value)
	elseif type(value) ~= "table" then
		return tostring(value)
	end
	local rows = {}
	for key, item in value do
		table.insert(rows, `[{literal(key)}]={literal(item)}`)
	end
	return `\{{table.concat(rows, ",")}}`
end

local function dataModule(name, value)
	return node("ModuleScript", name, nil, { Source = `return {literal(value)}` })
end

local function dataFolder(name, files)
	local children = {}
	for fileName, value in files or {} do
		table.insert(children, dataModule(fileName, value))
	end
	return node("Folder", name, children)
end

local function sourceFolder(path, name)
	local children = {}
	for _, entry in host.listDir(path) do
		local full = `{path}/{entry}`
		if host.isDir(full) then
			table.insert(children, sourceFolder(full, entry))
		else
			local script = string.match(entry, "^(%w+)%.luau$")
			if script then
				table.insert(children, node("ModuleScript", script, nil, { Source = host.readFile(full) }))
			end
		end
	end
	return node("Folder", name, children)
end

-- world: { workspace = nodes, serverStorage = nodes, content = { holes, props, courses, looks, artIndex, icons } }
local function launch(world)
	local content = world.content or {}
	local files = {
		dataFolder("Holes", content.holes),
		dataFolder("Props", content.props),
		dataFolder("Courses", content.courses),
	}
	for name, value in { Looks = content.looks, ArtIndex = content.artIndex, Icons = content.icons } do
		table.insert(files, dataModule(name, value))
	end
	local session = Engine.launch({
		place = {
			k = {
				node("Workspace", "Workspace", world.workspace),
				node("ReplicatedStorage", "ReplicatedStorage", {
					sourceFolder("src/shared", "Shared"),
					node("Folder", "Content", files),
				}),
				node("ServerStorage", "ServerStorage", world.serverStorage),
				node("ServerScriptService", "ServerScriptService", {
					node(
						"Script",
						"ArtImport",
						nil,
						{ Source = host.readFile("src/server/ArtImport.server.luau") }
					),
				}),
				node("StarterPlayer", "StarterPlayer", {
					node("StarterPlayerScripts", "StarterPlayerScripts", {
						node("Folder", "Client", { sourceFolder("src/client/World", "World") }),
					}),
				}),
			},
		},
	})
	local client = session:addClient({ name = "Ana", userId = 101 })
	session:run(1)
	return session, client
end

local function noErrors(session)
	local first = session.errors[1]
	check(first == nil, first and `{first.message}\n{first.trace}`)
end

local function worldModule(env, name)
	return env.require(env.game.Players.LocalPlayer.PlayerScripts.Client.World[name])
end

local function nearVector(actual, expected, tolerance, label)
	if (actual - expected).Magnitude > tolerance then
		error(`{label}: expected {expected}, got {actual}`, 2)
	end
end

-- ------------------------------------------------------------ art files and what Studio makes of them

local CFrame, Vector3, Color3 = host.datatypes.CFrame, host.datatypes.Vector3, host.datatypes.Color3

local PROBES = { o = { 0, 0, 0 }, x = { 10, 0, 0 }, y = { 0, 5, 0 }, z = { 0, 0, 20 } }

local ART_INDEX = {
	format = 1,
	files = {
		core = { root = "bogey_core", probes = PROBES },
		clover = { root = "bogey_clover", probes = PROBES },
	},
	meshes = {
		oak_a_body = { file = "core", at = { 30, 0, 5 }, center = { 0.2, 6, -0.1 }, size = { 9, 12, 8 } },
		lamp_2 = { file = "core", at = { 50, 0, 5 }, center = { 0, 3, 0.4 }, size = { 0.5, 6, 1.3 } },
		clover_1_turf = {
			file = "clover",
			at = { 10, 0, 40 },
			center = { 0, 0.25, -10 },
			size = { 8, 0.5, 28 },
		},
		clover_1_shade = {
			file = "clover",
			at = { 30, 0, 40 },
			center = { 1, 0.02, -10 },
			size = { 8, 0, 28 },
		},
		clover_1_land = {
			file = "clover",
			at = { 100, 0, 90 },
			center = { 0, -9, -10 },
			size = { 60, 18, 76 },
		},
	},
	looks = {
		turf = { file = "core", mesh = "look_turf" },
		shade = { file = "core", mesh = "look_shade" },
	},
	images = {
		icons = { file = "core", mesh = "image_icons" },
		sky_night_bk = { file = "core", mesh = "image_sky_night_bk" },
	},
}

local LOOKS = {
	painted = { material = "SmoothPlastic", studs = 8, transparency = 0, reflectance = 0 },
	glass = { material = "Glass", studs = 8, transparency = 0.45, reflectance = 0.08 },
	turf = { texture = "turf", material = "Grass", studs = 8, transparency = 0, reflectance = 0 },
	shade = { texture = "shade", material = "SmoothPlastic", studs = 1, transparency = 0, reflectance = 0 },
}

local function vector(list)
	return Vector3.new(list[1], list[2], list[3])
end

local function abs(v)
	return Vector3.new(math.abs(v.X), math.abs(v.Y), math.abs(v.Z))
end

-- What "Import 3D" leaves behind for one art file.
--   frame, scale   where the import as a whole ended up
--   baked          a turn that Studio applied to the corners inside the meshes instead of to the parts
--   rename         function(name) -> name of the part, name of a Model around it (or nil)
--   omit, resize   by mesh name: leave it out, or multiply its size
local function import(file, options)
	options = options or {}
	local frame, scale = options.frame or CFrame.new(3, 1, -7), options.scale or 1
	local baked = options.baked or CFrame.identity
	local rename = options.rename or function(name)
		return name
	end
	local root = node("Model", options.name or ART_INDEX.files[file].root, {})

	local function add(name, center, size, children)
		local cframe = CFrame.new(frame * (center * scale)) * frame.Rotation * baked:Inverse()
		local partSize = abs(baked:VectorToWorldSpace(size)) * scale
		-- Roblox keeps sizes between 0.001 and 2048.
		partSize = partSize:Max(Vector3.one * 0.001):Min(Vector3.one * 2048)
		local partName, modelName = rename(name)
		local part = node("MeshPart", partName, children, {
			CFrame = { "CFrame", cframe:GetComponents() },
			Size = { "Vector3", partSize.X, partSize.Y, partSize.Z },
		})
		table.insert(root.k, if modelName then node("Model", modelName, { part }) else part)
	end

	for letter, place in ART_INDEX.files[file].probes do
		add(`probe_{letter}`, vector(place), Vector3.one * 0.5)
	end
	for name, entry in ART_INDEX.meshes do
		if entry.file == file and not (options.omit and options.omit[name]) then
			local factor = if options.resize then options.resize[name] or 1 else 1
			add(name, vector(entry.at) + vector(entry.center), vector(entry.size) * factor)
		end
	end
	for _, group in { ART_INDEX.looks, ART_INDEX.images } do
		for name, entry in group do
			if entry.file == file then
				local surface = node("SurfaceAppearance", "SurfaceAppearance", nil, {
					ColorMapContent = { "Content", `rbxassetid://{name}` },
				})
				add(entry.mesh, Vector3.new(0, 0, -20), Vector3.new(1, 1, 0.1), { surface })
			end
		end
	end
	return root
end

-- Works out where a corner of the original mesh ends up on a MeshPart, given how the import had turned the corners,
-- and compares it with the plain truth: target * (corner * scale).
local function checkClone(part, name, baked, target, scale)
	local entry = ART_INDEX.meshes[name]
	local center, size = vector(entry.center), vector(entry.size)
	for _, sign in
		{ Vector3.new(1, 1, 1), Vector3.new(-1, 1, 1), Vector3.new(1, -1, 1), Vector3.new(1, 1, -1) }
	do
		local corner = center + size * sign / 2
		local inPart = baked * ((corner - center) * scale)
		nearVector(part.CFrame * inPart, target * (corner * scale), 0.002, `corner of {name}`)
	end
	nearVector(part.Size, abs(baked * (size * scale)), 0.002, `size of {name}`)
end

-- Imports both files in some way, clones every mesh and checks where it stands.
local function checkImport(options, expectMissing)
	local place = {
		workspace = { import("core", options), import("clover", options) },
		content = { artIndex = ART_INDEX, looks = LOOKS },
	}
	local session, client = launch(place)
	local target = CFrame.new(5, 20, -30) * CFrame.fromOrientation(0.2, 1.1, -0.4)
	client:exec(function(env)
		local library = worldModule(env, "ArtLibrary").get()
		for name in ART_INDEX.meshes do
			local missing = expectMissing ~= nil and expectMissing[name] == true
			equal(library:has(name), not missing, `has {name}`)
			if not missing then
				for _, scale in { 1, 1.7 } do
					local part = library:clone(name, target, scale)
					checkClone(part, name, options.baked or CFrame.identity, target, scale)
				end
			end
		end
	end)
	noErrors(session)
	return session, client
end

local HALF_TURN = CFrame.fromOrientation(0, math.pi, 0)

test("an import that Studio left as it is", function()
	checkImport({})
end)

test("an import turned by 180 degrees", function()
	checkImport({ frame = CFrame.new(40, 2, 9) * HALF_TURN })
end)

test("an import turned by any angle", function()
	checkImport({ frame = CFrame.new(-80, 30, 400) * CFrame.fromOrientation(0.3, 2.1, -1.2) })
end)

test("an import whose turn is baked into the meshes", function()
	local quarter = CFrame.fromOrientation(0, math.pi / 2, 0)
	local lying = CFrame.fromOrientation(-math.pi / 2, 0, 0)
	for _, baked in { HALF_TURN, quarter, lying, lying * quarter } do
		checkImport({ frame = CFrame.new(1, 2, 3) * HALF_TURN, baked = baked })
	end
end)

test("an import a hundred times too big, or far too small", function()
	checkImport({ scale = 100 }) -- the land is cut down to 2048 studs then
	checkImport({ scale = 0.0254, frame = CFrame.new(0, 5, 0) * HALF_TURN })
end)

test("an import with changed names", function()
	checkImport({
		rename = function(name)
			return name, `{name}_Node`
		end,
	})
	checkImport({
		rename = function(name)
			return "Mesh", name
		end,
	})
	checkImport({
		rename = function(name)
			return `{name}_Node1`
		end,
	})
	checkImport({
		rename = function(name)
			return `{name} (2)`
		end,
		name = "bogey art.glb",
	})
end)

test("missing and damaged meshes are left out", function()
	local session = checkImport({
		omit = { lamp_2 = true },
		resize = { clover_1_turf = 1.1 },
	}, { lamp_2 = true, clover_1_turf = true })
	local line = session.prints[#session.prints].message
	check(string.find(line, "3 meshes are ready") and string.find(line, "clover_1_turf"), line)
end)

test("a stretched or mirrored import is not used at all", function()
	local core = import("core")
	for _, part in core.k do
		local cframe = part.p.CFrame
		cframe[2] *= 1.5 -- only along x
	end
	local mirrored = import("clover")
	for _, part in mirrored.k do
		part.p.CFrame[2] *= -1
	end
	local session, client = launch({
		workspace = { core, mirrored },
		content = { artIndex = ART_INDEX, looks = LOOKS },
	})
	client:exec(function(env)
		local library = worldModule(env, "ArtLibrary").get()
		for name in ART_INDEX.meshes do
			check(not library:has(name), name)
		end
		check(library:hasLook("turf"), "pictures do not depend on the place of their carrier")
	end)
	noErrors(session)
end)

test("the game works with nothing or one file imported", function()
	for _, files in { {}, { "clover" } } do
		local models = {}
		for _, file in files do
			table.insert(models, import(file))
		end
		local session, client =
			launch({ workspace = models, content = { artIndex = ART_INDEX, looks = LOOKS } })
		client:exec(function(env)
			local library = worldModule(env, "ArtLibrary").get()
			equal(library:has("oak_a_body"), false)
			equal(library:has("clover_1_turf"), #files > 0)
			equal(library:hasLook("turf"), false, "the turf picture is in the other file")
			equal(library:hasLook("painted"), true, "needs no picture")
			equal(library:image("sky_night_bk"), nil)
			equal(library:icon("coin"), nil)
		end)
		local line = session.prints[#session.prints].message
		check(
			string.find(line, if #files > 0 then "not imported yet: bogey_core" else "no imported files"),
			line
		)
		noErrors(session)
	end

	local session, client = launch({}) -- not even an art index
	client:exec(function(env)
		check(not worldModule(env, "ArtLibrary").get():has("oak_a_body"))
	end)
	noErrors(session)
end)

test("an old copy next to a new one does no harm", function()
	local old = import("clover", { resize = { clover_1_turf = 1.2 }, frame = CFrame.new(300, 0, 0) })
	for _, models in { { old, import("clover") }, { import("clover"), old } } do
		local _, client = launch({ workspace = models, content = { artIndex = ART_INDEX, looks = LOOKS } })
		client:exec(function(env)
			local library = worldModule(env, "ArtLibrary").get()
			check(library:has("clover_1_turf"))
			checkClone(
				library:clone("clover_1_turf", HALF_TURN),
				"clover_1_turf",
				CFrame.identity,
				HALF_TURN,
				1
			)
			check(not string.find(library:summary(), "do not fit"), library:summary())
		end)
	end
end)

test("the server clears imports out of the world, wherever they are", function()
	local session, client = launch({
		workspace = {
			node("Folder", "my stuff", { node("Model", "Group", { import("core", { name = "Model" }) }) }),
		},
		serverStorage = { import("clover") },
		content = { artIndex = ART_INDEX, looks = LOOKS },
	})
	for _, peer in { session.server, client } do
		peer:exec(function(env)
			equal(#env.workspace["my stuff"]:GetDescendants(), 1, "the empty Group stays")
			local art = env.game.ReplicatedStorage.Art
			equal(art:GetAttribute("Ready"), true)
			equal(#art:GetChildren(), 2)
			for _, part in art:GetDescendants() do
				check(not part:IsA("BasePart") or part.Anchored, "anchored")
			end
		end)
	end
	noErrors(session)
end)

test("materials, tints, pictures and icons", function()
	local session, client = launch({
		workspace = { import("core"), import("clover") },
		content = { artIndex = ART_INDEX, looks = LOOKS, icons = { coin = { 0, 0 }, star = { 3, 2 } } },
	})
	client:exec(function(env)
		local library = worldModule(env, "ArtLibrary").get()
		local here = CFrame.identity
		local red, brown = Color3.fromRGB(255, 0, 0), Color3.fromRGB(128, 77, 26)

		local turf = library:clone("clover_1_turf", here, 1, "turf", red, brown)
		equal(turf.Material, env.Enum.Material.Grass)
		equal(turf.SurfaceAppearance.Color, red)
		equal(turf.SurfaceAppearance.ColorMapContent.Uri, "rbxassetid://turf")
		equal(turf.Color, brown, "shown until the picture has arrived")
		for _, property in { "CanCollide", "CanTouch", "CanQuery" } do
			equal(turf[property], false, property)
		end
		equal(turf.Anchored, true)

		local glass = library:clone("oak_a_body", here, 1, "glass", red)
		equal(glass.Material, env.Enum.Material.Glass)
		near(glass.Transparency, 0.45, 1e-6)
		equal(glass.Color, red)
		equal(glass:FindFirstChildOfClass("SurfaceAppearance"), nil)
		equal(library:clone("oak_a_body", here).Color, Color3.new(1, 1, 1), "vertex colours show unchanged")

		local shade = library:clone("clover_1_shade", here, 1, "shade")
		equal(shade.SurfaceAppearance.AlphaMode, env.Enum.AlphaMode.Transparency)
		check(shade.Transparency >= 0.02, "soft edges need a slightly transparent part")

		equal(library:image("sky_night_bk"), "rbxassetid://sky_night_bk")
		local star = library:icon("star")
		equal(star.image, "rbxassetid://icons")
		equal(star.offset, env.Vector2.new(384, 256))
		equal(star.size, env.Vector2.new(128, 128))
		equal(library:icon("unknown"), nil)
	end)
	noErrors(session)
end)

-- ------------------------------------------------------------ a hole made by hand

local HOLE_PAINTS = {
	{ "63B24B", "Grass" },
	{ "F4EBD9", "WoodPlanks" },
	{ "C97B4A", "Wood", 0, 0.1 },
	{ "AADDFF", "Glass", 0.5 },
}

local HOLE = {
	format = 1,
	id = "clover_1",
	course = "clover",
	index = 1,
	name = "Test",
	par = 2,
	physics = {
		tee = { 0, 0, 0 },
		look = { 0, 0, -1 },
		cup = { 0, 0, -30 },
		cupUp = { 0, 1, 0 },
		movers = {
			{ kind = "Spin", pivot = { 0, 8, -20 }, axis = { 0, 0, 1 }, period = 4 },
			{ kind = "Slide", pivot = { 20, 0, 0 }, axis = { 0, 4, 0 }, period = 4 },
		},
	},
	art = {
		paints = HOLE_PAINTS,
		movers = {
			{ kind = "Swing", pivot = { 10, 0, 0 }, axis = { 0, 1, 0 }, period = 4, amount = math.pi / 2 },
		},
		pieces = {
			{
				name = "turf",
				mesh = "clover_1_turf",
				look = "turf",
				color = "6FBF5A",
				parts = { { "B", 0, 0.25, -10, 0, 0, 0, 8, 0.5, 28, 1 } },
			},
			{ name = "shade", mesh = "clover_1_shade", look = "shade", parts = {} },
			{
				name = "arch",
				look = "painted",
				at = { 6, 0, -12, 0, 90, 0 },
				parts = {
					{ "W", 1, 2, 0, 0, 0, 0, 2, 4, 6, 3 },
					{ "C", 0, 5, 0, 0, 0, 90, 4, 1, 1, 4 },
					{ "S", 0, 7, 0, 0, 0, 0, 2, 2, 2, 2 },
					{ "S", 0, 9, 0, 0, 0, 0, 3, 1, 2, 2 },
					{ "K", 0, 11, 2, 0, 0, 0, 1, 1, 1, 2 },
				},
			},
			{
				name = "blade",
				look = "painted",
				mover = 1,
				parts = { { "B", 3, 8, -20, 0, 0, 0, 6, 1, 0.5, 2 } },
			},
			{
				name = "vane",
				look = "painted",
				mover = 2,
				decor = 1,
				parts = { { "B", 12, 1, 0, 0, 0, 0, 1, 1, 1, 2 } },
			},
		},
		props = {
			{ prop = "lamp", at = { -10, 1, -6, 0, 90, 0 }, scale = 2, tint = "FF8A3D" },
			{ prop = "lamp", at = { 20, 0, 0, 0, 0, 0 }, mover = 2 },
			{ prop = "pebble", at = { 5, 0, 5, 0, 0, 0 }, detail = true },
		},
		lights = { { at = { 0, 9, -20 }, color = "FFB35C", range = 16, brightness = 1.2, mover = 1 } },
		effects = { { at = { 1, 2, 3, 0, 0, 0 }, effect = "torch" } },
		sounds = { { at = { 3, 8, -20 }, sound = "fan", range = 40, mover = 1 } },
	},
}

local function plainProp(name, pieces, extra)
	local prop =
		{ format = 1, name = name, size = { 1, 1, 1 }, paints = HOLE_PAINTS, movers = {}, pieces = pieces }
	for key, value in extra or {} do
		prop[key] = value
	end
	return prop
end

local PROPS = {
	lamp = plainProp("lamp", {
		{
			name = "post",
			mesh = "lamp_2",
			look = "painted",
			parts = { { "B", 0, 3, 0.4, 0, 0, 0, 0.5, 6, 1.3, 3 } },
		},
		{
			name = "hood",
			look = "painted",
			color = "808080",
			tint = true,
			parts = { { "B", 0, 7, 0, 0, 0, 0, 2, 2, 2, 5 }, { "B", 0, 8.5, 0, 0, 0, 0, 1, 1, 1, 6 } },
		},
		{ name = "spinner", look = "painted", decor = 1, parts = { { "B", 1, 5, 0, 0, 0, 0, 2, 1, 1, 2 } } },
	}, {
		paints = { [5] = { "808080" }, [6] = { "404040" }, table.unpack(HOLE_PAINTS) },
		movers = { { kind = "Spin", pivot = { 0, 5, 0 }, axis = { 0, 1, 0 }, period = 8 } },
		lights = { { at = { 0, 6, 0 }, color = "FFFFFF", range = 10, brightness = 2 } },
		sounds = { { at = { 1, 5, 0 }, sound = "whirr", range = 12, decor = 1 } },
		effects = { { at = { 0, 9, 0, 0, 0, 0 }, effect = "candle", scale = 0.5, color = "FF0000" } },
	}),
	pebble = plainProp(
		"pebble",
		{ { name = "stone", look = "painted", parts = { { "S", 0, 0.2, 0, 0, 0, 0, 1, 0.4, 1, 3 } } } }
	),
	cup = plainProp(
		"cup",
		{ { name = "ring", look = "painted", parts = { { "C", 0, 0.02, 0, 0, 0, 90, 0.04, 2.6, 2.6, 2 } } } }
	),
	flag = plainProp("flag", {
		{ name = "pole", look = "painted", parts = { { "C", 0, 3.5, 0, 0, 0, 90, 7, 0.2, 0.2, 2 } } },
		{
			name = "cloth",
			look = "painted",
			color = "F4EBD9",
			tint = true,
			parts = { { "B", 1, 6, 0, 0, 0, 0, 1.8, 1.4, 0.1, 2 } },
		},
	}),
	tee_marker = plainProp(
		"tee_marker",
		{ { name = "mat", look = "painted", parts = { { "B", 0, 0.05, -1, 0, 0, 0, 5, 0.1, 5, 2 } } } }
	),
}

local COURSE = {
	id = "clover",
	name = "Test",
	flag = "FF6B6B",
	accent = "FFCA3A",
	lighting = { Terrain = { WaterColor = "102030" } },
	terrainColors = { Grass = "6FA84F" },
}

local ORIGIN = CFrame.new(2000, 100, 0)

-- A game with the hand-made hole. options: hole, imports (names of art files), extra parts of the world.
local function launchHole(options)
	options = options or {}
	local models = {}
	for _, file in options.imports or {} do
		table.insert(models, import(file))
	end
	return launch({
		workspace = models,
		content = {
			holes = { clover_1 = options.hole or HOLE },
			props = options.props or PROPS,
			courses = { clover = options.course or COURSE },
			looks = LOOKS,
			artIndex = ART_INDEX,
		},
	})
end

-- Builds the hole and waits until it stands. Returns it with the environment for later calls.
local function buildHole(env, options)
	local HoleBuilder = worldModule(env, "HoleBuilder")
	local Content = env.require(env.game.ReplicatedStorage.Shared.Content)
	local settings = { course = Content.course("clover") }
	for key, value in options or {} do
		settings[key] = value
	end
	local built =
		HoleBuilder.build(Content.hole("clover_1"), ORIGIN, worldModule(env, "ArtLibrary").get(), settings)
	check(built:wait(), "the hole was not finished")
	return built
end

local function partsNamed(built, name)
	local list = {}
	for _, instance in built.model:GetDescendants() do
		if instance.Name == name and instance:IsA("BasePart") then
			table.insert(list, instance)
		end
	end
	return list
end

local function standsAt(part, x, y, z, label)
	nearVector(part.Position, Vector3.new(x, y, z), 0.002, label or part.Name)
end

test("parts stand where the hole file wants them", function()
	local session, client = launchHole()
	client:exec(function(env)
		local built = buildHole(env)
		local Enum = env.Enum

		local turf = partsNamed(built, "turf")[1]
		equal(turf.ClassName, "Part")
		standsAt(turf, 2000, 100.25, -10)
		nearVector(turf.Size, Vector3.new(8, 0.5, 28), 1e-4, "size")
		equal(turf.Material, Enum.Material.Grass)
		equal(turf.Color, Color3.fromHex("63B24B"))
		equal(turf.CastShadow, true)
		equal(#partsNamed(built, "shade"), 0, "soft shadows exist only as meshes")

		-- The arch is turned by 90 degrees: its x axis points to -z, its z axis to x.
		local wedge, column, ball, egg, corner = table.unpack(partsNamed(built, "arch"))
		standsAt(wedge, 2006, 102, -13)
		equal(wedge.Shape, Enum.PartType.Wedge)
		nearVector(wedge.CFrame.LookVector, Vector3.new(-1, 0, 0), 1e-4, "front of the wedge")
		near(wedge.Reflectance, 0.1, 1e-4)
		standsAt(column, 2006, 105, -12)
		equal(column.Shape, Enum.PartType.Cylinder)
		nearVector(column.CFrame.RightVector, Vector3.yAxis, 1e-4, "axis of the column")
		equal(column.CastShadow, false, "glass throws no shadow")
		equal(ball.Shape, Enum.PartType.Ball)
		equal(egg.Shape, Enum.PartType.Block)
		local mesh = egg:FindFirstChildOfClass("SpecialMesh")
		equal(mesh.MeshType, Enum.MeshType.Sphere, "an egg is a stretched sphere")
		nearVector(egg.Size, Vector3.new(3, 1, 2), 1e-4, "size of the egg")
		equal(corner.Shape, Enum.PartType.CornerWedge)
		standsAt(corner, 2008, 111, -12)
		equal(corner.CastShadow, false, "too small for a shadow")

		for _, part in built.model:GetDescendants() do
			if part:IsA("BasePart") then
				check(
					part.Anchored and not part.CanCollide and not part.CanTouch and not part.CanQuery,
					part.Name
				)
			end
		end
	end)
	noErrors(session)
end)

test("meshes take the place of parts, piece by piece", function()
	local session, client = launchHole({ imports = { "core", "clover" } })
	client:exec(function(env)
		local built = buildHole(env)
		local turf = partsNamed(built, "turf")
		equal(#turf, 1)
		equal(turf[1].ClassName, "MeshPart")
		checkClone(turf[1], "clover_1_turf", CFrame.identity, ORIGIN, 1)
		equal(turf[1].SurfaceAppearance.Color, Color3.fromHex("6FBF5A"))
		equal(turf[1].Color, Color3.fromHex("63B24B"), "until the picture is there")
		local shade = partsNamed(built, "shade")[1]
		checkClone(shade, "clover_1_shade", CFrame.identity, ORIGIN, 1)
		equal(#partsNamed(built, "arch"), 5, "has no mesh")
		-- The big lamp is turned by 90 degrees, twice as big and stands on (-10, 1, -6).
		local pole = partsNamed(built, "post")[1]
		equal(pole.ClassName, "MeshPart")
		checkClone(
			pole,
			"lamp_2",
			CFrame.identity,
			ORIGIN * CFrame.new(-10, 1, -6) * CFrame.Angles(0, math.pi / 2, 0),
			2
		)
	end)
	noErrors(session)

	-- Without the core file the turf has no picture and the lamp no mesh.
	session, client = launchHole({ imports = { "clover" } })
	client:exec(function(env)
		local built = buildHole(env)
		local turf = partsNamed(built, "turf")[1]
		equal(turf.ClassName, "MeshPart")
		equal(turf:FindFirstChildOfClass("SurfaceAppearance"), nil)
		equal(turf.Material, env.Enum.Material.Grass)
		equal(turf.Color, Color3.fromHex("63B24B"))
		equal(#partsNamed(built, "shade"), 0, "a soft shadow without its picture would be a black plate")
		equal(partsNamed(built, "post")[1].ClassName, "Part")
	end)
	noErrors(session)
end)

test("movers, scenery riding on them, props with a motion of their own", function()
	for _, imports in { {}, { "core", "clover" } } do
		local session, client = launchHole({ imports = imports })
		client:exec(function(env)
			local built = buildHole(env)
			local blade, vane = partsNamed(built, "blade")[1], partsNamed(built, "vane")[1]
			local bigSpinner = partsNamed(built, "spinner")[1]
			local ridingPole = partsNamed(built, "post")[2]
			local lamp = built.model:FindFirstChildWhichIsA("PointLight", true).Parent
			local fan = built.sounds[1]

			built:update(0)
			standsAt(blade, 2003, 108, -20)
			standsAt(vane, 2012, 101, 0)
			standsAt(bigSpinner, 1990, 111, -8)
			standsAt(ridingPole, 2020, 103, 0.4)

			-- After a second the blade has made a quarter turn, the platform is half way up, and the vane has swung
			-- to its end, 90 degrees around the hole's y axis.
			built:update(1)
			standsAt(blade, 2000, 111, -20)
			nearVector(blade.CFrame.RightVector, Vector3.yAxis, 1e-4, "the blade points up")
			standsAt(vane, 2010, 103, -2)
			standsAt(ridingPole, 2020, 105, 0.4)
			standsAt(lamp, 1999, 108, -20, "the lamp on the hub")
			equal(fan.sound, "fan")
			equal(fan.moving, true)
			nearVector(fan.cframe.Position, Vector3.new(2000, 111, -20), 0.002, "sound on the blade")

			built:update(2)
			standsAt(blade, 1997, 108, -20)
			standsAt(vane, 2012, 105, 0)
			standsAt(ridingPole, 2020, 107, 0.4)
			-- A quarter turn of a spinner that stands on a prop turned by 90 degrees itself.
			standsAt(bigSpinner, 1988, 111, -6)
			local whirr = built.sounds[2]
			equal(whirr.sound, "whirr")
			nearVector(whirr.cframe.Position, bigSpinner.Position, 0.002, "sound on the spinner")
			equal(whirr.range, 24)
			-- The spinner of the lamp on the platform rises with it.
			standsAt(partsNamed(built, "spinner")[2], 2020, 109, -1)
		end)
		noErrors(session)
	end
end)

test("props: scale, tint, lights, sounds, effects", function()
	local session, client = launchHole()
	client:exec(function(env)
		local built = buildHole(env)
		local pole = partsNamed(built, "post")[1]
		-- 0.8 in front of the prop's middle, which is turned by 90 degrees
		standsAt(pole, 1990.8, 107, -6)
		nearVector(pole.Size, Vector3.new(1, 12, 2.6), 1e-3, "size of the pole")
		equal(pole.Color, Color3.fromHex("C97B4A"), "only pieces that want it take the tint")

		local hood, knob = table.unpack(partsNamed(built, "hood"))
		equal(hood.Color, Color3.fromHex("FF8A3D"))
		near(knob.Color.R, 0.5, 0.01, "a darker part stays darker")
		equal(partsNamed(built, "hood")[3].Color, Color3.fromHex("808080"), "no tint given")

		equal(#built.props, 3)
		local first = built.props[1]
		equal(first.prop, "lamp")
		equal(first.moving, false)
		check(pole:IsDescendantOf(first.model))
		nearVector(first.cframe.Position, Vector3.new(1990, 101, -6), 0.002, "place of the prop")
		equal(built.props[2].moving, true)

		local light = first.model.Parent:FindFirstChild("Light") or built.model:FindFirstChild("Light", true)
		equal(light.Transparency, 1)
		local lights = {}
		for _, instance in built.model:GetDescendants() do
			if instance:IsA("PointLight") then
				table.insert(lights, instance)
			end
		end
		equal(#lights, 3)
		near(lights[2].Range, 20, 1e-4)
		near(lights[2].Brightness, 2, 1e-4)
		standsAt(lights[2].Parent, 1990, 113, -6, "light of the big lamp")

		equal(#built.effects, 3)
		equal(built.effects[1].effect, "torch")
		equal(built.effects[1].scale, 1)
		equal(built.effects[1].color, nil)
		equal(built.effects[2].scale, 1)
		equal(built.effects[2].color, Color3.fromHex("FF0000"))
		nearVector(built.effects[2].cframe.Position, Vector3.new(1990, 119, -6), 0.002, "candle")
	end)
	noErrors(session)
end)

test("cup, flag and tee marker", function()
	local tilted = table.clone(HOLE)
	tilted.physics = table.clone(HOLE.physics)
	tilted.physics.look = { 1, 0, 0 }
	tilted.physics.cupUp = { 0, 0.8, 0.6 }
	local session, client = launchHole({ hole = tilted })
	client:exec(function(env)
		local built = buildHole(env)
		equal(built.cup.Name, "cup")
		-- Upwards from the cup is (0, 0.8, 0.6): the pole's middle is 3.5 studs along it.
		standsAt(built.flag.pole, 2000, 102.8, -27.9)
		equal(built.flag.cloth.Color, Color3.fromHex("FF6B6B"), "the flag has the colour of the course")
		-- The tee looks along x: one stud in front of it is one stud further along x.
		standsAt(built.teeMarker.mat, 2001, 100.05, 0)

		built:update(0)
		local before = built.flag.cloth.CFrame
		built:update(0.4)
		local after = built.flag.cloth.CFrame
		check((before.Position - after.Position).Magnitude > 0.005, "the cloth moves")
		local pole = built.flag.pole
		standsAt(pole, 2000, 102.8, -27.9)
		local fromPole = pole.CFrame:PointToObjectSpace(after.Position)
		near(Vector3.new(0, fromPole.Y, fromPole.Z).Magnitude, 1, 0.001, "the cloth stays at the pole")

		built:setFlagLift(1)
		for frame = 1, 120 do
			built:update(0.4 + frame / 60)
		end
		nearVector(
			pole.Position,
			Vector3.new(2000, 106.4, -25.2),
			0.02,
			"the flag rises along the cup's axis"
		)
		built:setFlagLift(0)
		for frame = 1, 120 do
			built:update(3 + frame / 60)
		end
		nearVector(pole.Position, Vector3.new(2000, 102.8, -27.9), 0.02, "and comes back")
	end)
	noErrors(session)
end)

T.finish()
