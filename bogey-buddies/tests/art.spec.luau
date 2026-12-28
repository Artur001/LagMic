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
local Shot = load("sim/lib/shot.luau")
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

-- world: { workspace = nodes, serverStorage = nodes, content = { holes, props, courses, looks, artIndex, icons },
--          options = { studio, meshColors } for the engine }
local function launch(world)
	local content = world.content or {}
	local files = {
		dataFolder("Holes", content.holes),
		dataFolder("Props", content.props),
		dataFolder("Courses", content.courses),
	}
	if content.artIndex then
		table.insert(files, dataFolder("ArtIndex", { all = content.artIndex }))
	end
	for name, value in { Looks = content.looks, Icons = content.icons } do
		table.insert(files, dataModule(name, value))
	end
	local options = world.options or {}
	local session = Engine.launch({
		studio = options.studio,
		meshColors = options.meshColors,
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

-- The last line in the output that begins with these words.
local function said(session, words)
	local found = nil
	for _, line in session.prints do
		if string.sub(line.message, 1, #words) == words then
			found = line.message
		end
	end
	return found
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
		core = { root = "bogey_core", probes = PROBES, paint = "804020" },
		clover = { root = "bogey_clover", probes = PROBES, paint = "804020" },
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
		sky_night_dn = { file = "core", mesh = "image_sky_night_dn" },
		sky_night_ft = { file = "core", mesh = "image_sky_night_ft" },
		sky_night_lf = { file = "core", mesh = "image_sky_night_lf" },
		sky_night_rt = { file = "core", mesh = "image_sky_night_rt" },
		sky_night_up = { file = "core", mesh = "image_sky_night_up" },
	},
}

local LOOKS = {
	painted = { material = "SmoothPlastic", studs = 8, transparency = 0, reflectance = 0 },
	glass = { material = "Glass", studs = 8, transparency = 0.45, reflectance = 0.08 },
	sand = { texture = "sand", material = "Sand", studs = 8, transparency = 0, reflectance = 0 },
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
--   index          another art index than the hand-made one
--   omit, resize   by mesh or picture name: leave it out, or multiply its size (meshes only)
local function import(file, options)
	options = options or {}
	local index = options.index or ART_INDEX
	local frame, scale = options.frame or CFrame.new(3, 1, -7), options.scale or 1
	local baked = options.baked or CFrame.identity
	local rename = options.rename or function(name)
		return name
	end
	local root = node("Model", options.name or index.files[file].root, {})

	local function add(name, center, size, children)
		local cframe = CFrame.new(frame * (center * scale)) * frame.Rotation * baked:Inverse()
		local partSize = abs(baked:VectorToWorldSpace(size)) * scale
		-- Roblox keeps sizes between 0.001 and 2048.
		partSize = partSize:Max(Vector3.one * 0.001):Min(Vector3.one * 2048)
		local partName, modelName = rename(name)
		local part = node("MeshPart", partName, children, {
			MeshId = `bogey://mesh/{name}`,
			CFrame = { "CFrame", cframe:GetComponents() },
			Size = { "Vector3", partSize.X, partSize.Y, partSize.Z },
		})
		table.insert(root.k, if modelName then node("Model", modelName, { part }) else part)
	end

	for letter, place in index.files[file].probes do
		add(`probe_{letter}`, vector(place), Vector3.one * 0.5)
	end
	for name, entry in index.meshes do
		if entry.file == file and not (options.omit and options.omit[name]) then
			local factor = if options.resize then options.resize[name] or 1 else 1
			add(name, vector(entry.at) + vector(entry.center), vector(entry.size) * factor)
		end
	end
	for _, group in { index.looks, index.images } do
		for name, entry in group do
			if entry.file == file and not (options.omit and options.omit[name]) then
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
			return `{name}_Node`, name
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
	local line = said(session, "Art: ")
	for _, words in
		{
			"3 meshes are ready",
			"1 did not arrive and stay plain parts (such as lamp_2 in bogey_core): import that file again",
			"1 do not fit and stay plain parts (such as clover_1_turf in bogey_clover): delete that import",
		}
	do
		check(string.find(line, words, 1, true), `"{words}" is missing in: {line}`)
	end
end)

test("the owner hears about every picture that is missing", function()
	local session, client = launch({
		workspace = { import("core", { omit = { turf = true, icons = true } }), import("clover") },
		content = { artIndex = ART_INDEX, looks = LOOKS },
	})
	client:exec(function(env)
		local library = worldModule(env, "ArtLibrary").get()
		check(not library:hasLook("turf"))
		equal(library:image("icons"), nil)
	end)
	local line = said(session, "Art: ")
	check(
		string.find(
			line,
			"2 did not arrive and stay plain parts (such as image_icons in bogey_core, look_turf",
			1,
			true
		),
		line
	)
	noErrors(session)
end)

test("Studio tells whether it took the painted colours as they were meant", function()
	local wanted = Color3.fromHex("804020")
	-- `colors`: of the cubes of both files, or of core and of clover. `false`: scripts may not look into meshes.
	local function answer(colors, clover, studio)
		local meshColors = {}
		for letter in PROBES do
			meshColors[`bogey://mesh/core_{letter}`] = colors
			meshColors[`bogey://mesh/clover_{letter}`] = clover or colors
		end
		local models = {}
		for _, file in { "core", "clover" } do
			local model = import(file)
			for _, part in model.k do
				part.p.MeshId = string.gsub(part.p.MeshId, "/probe_", `/{file}_`)
			end
			table.insert(models, model)
		end
		local session, client = launch({
			workspace = models,
			content = { artIndex = ART_INDEX, looks = LOOKS },
			options = { studio = studio ~= false, meshColors = if colors then meshColors else false },
		})
		client:exec(function(env)
			worldModule(env, "ArtLibrary").get()
		end)
		session:run(1)
		noErrors(session)
		return said(session, "Art: the painted") or said(session, "Art: Studio")
	end
	local help = ". docs/SETUP.md, step 3, says what to do"
	equal(answer({ wanted, wanted }), "Art: the painted colours are right")
	equal(answer({ Color3.fromRGB(130, 62, 33) }), "Art: the painted colours are right") -- a little rounded
	local pale = Color3.fromHex("BC8963") -- taken for linear numbers, as glTF has it
	equal(answer({ pale }), `Art: the painted colours are too pale{help}`)
	equal(answer({ Color3.fromHex("370D04") }), `Art: the painted colours are too dark{help}`)
	for _, nothing in { {}, { Color3.new(1, 1, 1) } } do
		equal(answer(nothing), `Art: the painted colours are missing{help}`)
	end
	-- Repaired files and old ones side by side
	equal(answer({ wanted }, { pale }), `Art: the painted colours are too pale in bogey_clover{help}`)
	equal(answer({ pale }, { wanted }), `Art: the painted colours are too pale in bogey_core{help}`)
	equal(answer(false), `Art: Studio did not let the game look at the painted colours{help}`)
	equal(answer({ wanted }, nil, false), nil, "players are not told, and may not look")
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
		local line = said(session, "Art: ")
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
		local sand = library:clone("oak_a_body", here, 1, "sand")
		equal(sand.Color, Color3.fromHex("F2D49B"), "a picture that was not imported leaves its usual colour")

		local shade = library:clone("clover_1_shade", here, 1, "shade")
		equal(shade.SurfaceAppearance.AlphaMode, env.Enum.AlphaMode.Transparency)
		check(shade.Transparency >= 0.02, "soft edges need a slightly transparent part")

		equal(library:image("sky_night_bk"), "rbxassetid://sky_night_bk")
		local star = library:icon("star")
		equal(star.image, "rbxassetid://icons")
		equal(star.offset, env.Vector2.new(336, 224))
		equal(star.size, env.Vector2.new(112, 112))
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

-- Parts are called after their piece, meshes after the mesh.
local MESH_OF = { post = "lamp_2", turf = "clover_1_turf", shade = "clover_1_shade", land = "clover_1_land" }

local function partsNamed(built, name)
	local list = {}
	for _, instance in built.model:GetDescendants() do
		local called = if instance:IsA("MeshPart") then MESH_OF[name] else name
		if instance.Name == called and instance:IsA("BasePart") then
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

-- ------------------------------------------------------------ land

-- 6 x 5 columns: a hill that falls off towards +x, one column without land. Heights are tenths of a stud.
local LAND = {
	x0 = -10,
	z0 = -14,
	nx = 6,
	nz = 5,
	top = {},
	mats = { "Grass", "Sand" },
	mat = {},
}
for z = 1, 5 do
	for x = 1, 6 do
		table.insert(LAND.top, if x == 1 and z == 1 then -9999 else -20 - 10 * x)
		table.insert(LAND.mat, if x > 4 then 2 else 1)
	end
end

local function withLand(changes, pieces)
	local hole = table.clone(HOLE)
	hole.terrain = table.clone(LAND)
	for key, value in changes do
		hole.terrain[key] = value
	end
	if pieces then
		hole.art = table.clone(HOLE.art)
		hole.art.pieces = pieces
	end
	return hole
end

-- What stands in the 4 x 4 x 4 cell around a point: share of land, share of water, material of the land.
local function cellAt(env, x, y, z)
	local low = Vector3.new(x // 4 * 4, y // 4 * 4, z // 4 * 4)
	local region = env.Region3.new(low, low + Vector3.one * 4)
	local cells = env.workspace.Terrain:ReadVoxelChannels(
		region,
		4,
		{ "SolidOccupancy", "LiquidOccupancy", "SolidMaterial" }
	)
	return cells.SolidOccupancy[1][1][1], cells.LiquidOccupancy[1][1][1], cells.SolidMaterial[1][1][1]
end

test("land: heights, materials, undersides, and nothing left behind", function()
	local session, client = launchHole({ hole = withLand({}) })
	client:exec(function(env)
		local built = buildHole(env)
		-- Column 2 of row 2 stands at x 2000 - 6, z -10, its top at 100 - 4 = 96: exactly full below, nothing above.
		local solid, liquid, material = cellAt(env, 1994, 95, -10)
		near(solid, 1, 0.01)
		equal(liquid, 0)
		equal(material, env.Enum.Material.Grass)
		near((cellAt(env, 1994, 97, -10)), 0, 0.01)
		-- Column 5: top at 93, a quarter of the cell from 92 to 96.
		solid, liquid, material = cellAt(env, 2006, 93, -10)
		near(solid, 0.25, 0.01)
		equal(material, env.Enum.Material.Sand)
		equal((cellAt(env, 1990, 90, -14)), 0, "no land in the corner")
		built:destroy()
		equal(env.workspace.Terrain:CountCells(), 0, "cleared")
	end)
	noErrors(session)

	local under = {}
	for column, top in LAND.top do
		under[column] = if top == -9999 then top else top - 60
	end
	session, client = launchHole({ hole = withLand({ under = under }) })
	client:exec(function(env)
		buildHole(env)
		-- Column 2: from 90 to 96. The cell from 88 to 92 is half full, the one below is empty.
		near((cellAt(env, 1994, 90, -10)), 0.5, 0.01)
		equal((cellAt(env, 1994, 86, -10)), 0, "a floating island ends somewhere")
	end)
	noErrors(session)
end)

test("water: a pond keeps to its shore, a sea goes on to the horizon", function()
	-- The water stands at 93.5: columns 5 (top 93) and 6 (top 92) are flooded, column 4 (top 94) is the shore.
	local session, client = launchHole({ hole = withLand({ water = -6.5 }) })
	client:exec(function(env)
		buildHole(env)
		local _, liquid = cellAt(env, 2006, 93, -10)
		near(liquid, 0.375, 0.01)
		_, liquid = cellAt(env, 2002, 93, -10)
		near(liquid, 0.375, 0.01, "the water reaches under the shore, so no gap opens")
		_, liquid = cellAt(env, 1994, 93, -10)
		equal(liquid, 0, "no water inside the hill")
		_, liquid = cellAt(env, 2030, 93, -10)
		equal(liquid, 0, "nor outside the map")
	end)
	noErrors(session)

	session, client = launchHole({ hole = withLand({ water = -6.5, sea = true }) })
	client:exec(function(env)
		local built = buildHole(env)
		for _, x in { 1700, 2000 - 10 - 4, 2030, 2400 } do
			local _, liquid = cellAt(env, x, 90, -200)
			equal(liquid, 1, `sea at {x}`)
		end
		equal(built.model:FindFirstChild("SeaFloor"), nil, "it would lie under the hole that is still played")
		built:update(0)
		local floor = built.model.SeaFloor
		check(floor.Position.Y < 84 and floor.Position.Y > 78, "the bottom lies below the water")
		near(floor.Color.B, 0.65 * 0x30 / 255, 0.01, "it has the colour of the water, a bit darker")
		built:destroy()
		equal(env.workspace.Terrain:CountCells(), 0, "cleared")
	end)
	noErrors(session)
end)

test("sculpted land takes the place of the terrain, water stays", function()
	local pieces = {
		{ name = "land", mesh = "clover_1_land", look = "painted", parts = {} },
		{ name = "shade", mesh = "clover_1_shade", look = "shade", parts = {} },
	}
	local hole = withLand({ water = -6.5 }, pieces)
	local session, client = launchHole({ hole = hole, imports = { "core", "clover" } })
	client:exec(function(env)
		local built = buildHole(env)
		equal(#partsNamed(built, "land"), 1)
		equal(partsNamed(built, "shade")[1].CastShadow, false, "a painted shadow throws none")
		local solid, liquid = cellAt(env, 2006, 93, -10)
		equal(solid, 0)
		near(liquid, 0.375, 0.01)
	end)
	noErrors(session)

	session, client = launchHole({ hole = hole, imports = { "core" } })
	client:exec(function(env)
		local built = buildHole(env)
		equal(#partsNamed(built, "land"), 0)
		near((cellAt(env, 1994, 95, -10)), 1, 0.01, "without the mesh the terrain is there")
	end)
	noErrors(session)
end)

test("a thing cut into several meshes is shown as meshes or as parts, never mixed", function()
	local parts = { { "B", 0, 0, 0, 0, 0, 0, 8, 1, 28, 2 } }
	local hole = withLand({}, {
		{ name = "deck1_body", mesh = "clover_1_turf", look = "painted", parts = parts },
		{ name = "deck1_body_2", mesh = "oak_a_body", look = "painted", parts = {} },
		{ name = "deck1_seam", mesh = "clover_1_shade", look = "painted", parts = {} },
	})
	-- imports, number of parts
	for _, case in { { { "core", "clover" }, 0 }, { { "clover" }, 1 }, { { "core" }, 1 }, { {}, 1 } } do
		local session, client = launchHole({ hole = hole, imports = case[1] })
		client:exec(function(env)
			local built = buildHole(env)
			local plain, first, second = 0, 0, 0
			for _, part in built.model:GetDescendants() do
				plain += if part.Name == "deck1_body" then 1 else 0
				first += if part.Name == "clover_1_turf" then 1 else 0
				second += if part.Name == "oak_a_body" then 1 else 0
			end
			equal(plain, case[2])
			equal(first, 1 - case[2])
			equal(second, 1 - case[2])
			equal(#partsNamed(built, "shade"), 1 - case[2])
			near((cellAt(env, 1994, 95, -10)), 1, 0.01, "only sculpted land takes the place of the terrain")
		end)
		noErrors(session)
	end
end)

-- ------------------------------------------------------------ life of a hole

test("slow devices get less", function()
	local hole = table.clone(HOLE)
	hole.art = table.clone(HOLE.art)
	hole.art.lights = {}
	for x = 1, 8 do
		table.insert(hole.art.lights, { at = { x, 9, 0 }, color = "FFFFFF", range = 9, brightness = 1 })
	end
	local session, client = launchHole({ hole = hole })
	client:exec(function(env)
		local function lights(built)
			local count = 0
			for _, instance in built.model:GetDescendants() do
				count += if instance:IsA("PointLight") then 1 else 0
			end
			return count
		end
		local built = buildHole(env)
		equal(#partsNamed(built, "stone"), 1)
		equal(lights(built), 10)
		built:destroy()
		built = buildHole(env, { weak = true })
		equal(#partsNamed(built, "stone"), 0, "no small extras")
		equal(lights(built), 4)

		-- The camera looks away from the lamp whose spinner stands at -10: only what the ball can touch goes on moving.
		local camera = env.workspace.CurrentCamera
		camera.CFrame = CFrame.lookAt(Vector3.new(2000, 120, 200), Vector3.new(2000, 120, 400))
		built:update(0)
		local blade, spinner = partsNamed(built, "blade")[1], partsNamed(built, "spinner")[1]
		local bladeAt, spinnerAt = blade.CFrame, spinner.CFrame
		built:update(1)
		check(blade.CFrame ~= bladeAt, "a windmill in the way of the ball always turns")
		equal(spinner.CFrame, spinnerAt)
		camera.CFrame = CFrame.lookAt(Vector3.new(2000, 110, 30), Vector3.new(1990, 100, -6))
		built:update(1)
		check(spinner.CFrame ~= spinnerAt, "in sight again")
	end)
	noErrors(session)
end)

test("a mistake in one entry costs only that entry", function()
	local hole = table.clone(HOLE)
	hole.art = table.clone(HOLE.art)
	hole.art.pieces = {
		{ name = "broken", look = "painted", parts = { { "B", 0, 0, 0, 0, 0, 0, 1, 1, 1, 99 } } },
		HOLE.art.pieces[1],
	}
	hole.art.props = { { prop = "nowhere", at = { 0, 0, 0, 0, 0, 0 } }, HOLE.art.props[1] }
	local session, client = launchHole({ hole = hole })
	client:exec(function(env)
		local built = buildHole(env)
		equal(#partsNamed(built, "turf"), 1)
		equal(#partsNamed(built, "post"), 1)
	end)
	equal(#session.errors, 1)
	check(
		string.find(session.errors[1].message, "clover_1: broken could not be built"),
		session.errors[1].message
	)
	check(
		string.find(session.warnings[#session.warnings].message, "nowhere"),
		"a missing prop is only a warning"
	)
end)

-- 900 parts, a third of them in props: the most a hole may have.
local function bigHole()
	local hole = withLand({ water = -6.5, sea = true })
	hole.art = table.clone(HOLE.art)
	local pieces, props = {}, {}
	for number = 1, 20 do
		local parts = {}
		for index = 1, 30 do
			table.insert(parts, { "B", number * 5, 0, -index, 0, 10, 0, 1, 1, 1, 2 })
		end
		table.insert(pieces, { name = "wall", look = "painted", parts = parts })
	end
	for number = 1, 75 do
		table.insert(props, { prop = "lamp", at = { number, 0, 0, 0, number, 0 }, scale = 1.1 })
	end
	hole.art.pieces, hole.art.props = pieces, props
	return hole
end

test("a hole with 900 parts is spread over frames", function()
	local session, client = launchHole({ hole = bigHole() })
	client:exec(function(env)
		-- The simulated clock moves on by a millionth of a second every time somebody looks at it, and the builder does
		-- that after every part and prop: this budget ends after 20 of them.
		local HoleBuilder = worldModule(env, "HoleBuilder")
		local library = worldModule(env, "ArtLibrary").get()
		local hole = env.require(env.game.ReplicatedStorage.Shared.Content).hole("clover_1")
		local built = HoleBuilder.build(hole, ORIGIN, library, { budgetMs = 0.02 })
		local seen, largest, frames = 0, 0, 0
		while not built.done do
			env.task.wait()
			frames += 1
			local count = #built.model:GetDescendants()
			largest = math.max(largest, count - seen)
			seen = count
		end
		equal(#partsNamed(built, "wall"), 600)
		equal(#partsNamed(built, "post"), 75)
		check(frames > 5, `took {frames} frames`)
		check(largest <= 20 * 9, `{largest} things at once`)

		local start = os.clock()
		local whole = HoleBuilder.build(hole, ORIGIN, library, { budgetMs = math.huge })
		check(whole.done, "all at once when the budget is endless")
		print(
			`        900 parts at once: {math.round((os.clock() - start) * 1000)} ms in the simulated engine`
		)
	end)
	noErrors(session)
end)

test("a hole can be given up in the middle", function()
	local session, client = launchHole({ hole = bigHole() })
	client:exec(function(env)
		local HoleBuilder = worldModule(env, "HoleBuilder")
		local library = worldModule(env, "ArtLibrary").get()
		local hole = env.require(env.game.ReplicatedStorage.Shared.Content).hole("clover_1")
		for frames = 0, 20, 4 do
			local built = HoleBuilder.build(hole, ORIGIN, library, { budgetMs = 0.02 })
			local answer
			env.task.spawn(function()
				answer = built:wait()
			end)
			for _ = 1, frames do
				env.task.wait()
			end
			built:update(1) -- the game may already move it
			built:destroy()
			built:destroy()
			equal(answer, false, "whoever waits is told")
			equal(built:wait(), false)
			env.task.wait(0.5)
			equal(env.workspace:FindFirstChild("clover_1"), nil)
			equal(env.workspace.Terrain:CountCells(), 0)
		end
	end)
	noErrors(session)
end)

test("nothing is left of 50 holes", function()
	local session, client = launchHole({ hole = bigHole(), imports = { "core" } })
	client:exec(function(env)
		local remembered = setmetatable({}, { __mode = "v" })
		local count
		for round = 1, 50 do
			local built = buildHole(env, { budgetMs = math.huge })
			built:update(1)
			built:destroy()
			remembered[round] = built
			env.task.wait(0.1)
			count = count or #env.game:GetDescendants()
		end
		equal(#env.game:GetDescendants(), count)
		local alive = 0
		for _ in remembered do
			alive += 1
		end
		-- The last few are still waiting to be cleaned up.
		check(alive < 15, `{alive} holes are still in memory`)
	end)
	noErrors(session)
end)

-- ------------------------------------------------------------ themes

local NIGHT = {
	id = "manor",
	lighting = {
		Lighting = { ClockTime = 0, Ambient = "102040", ShadowSoftness = 0.8 },
		Atmosphere = { Density = 0.5 },
		Clouds = { Cover = 0.8 },
		Sky = { StarCount = 1500 },
		Workspace = { GlobalWind = { 1, 2, 3 } },
	},
	painted = {
		sky = "night",
		Atmosphere = { Density = 0.2, Haze = 0 },
		Clouds = { Enabled = false },
		Sky = { StarCount = 0 },
	},
	terrainColors = { Grass = "4F7D5C", Slate = "2B2350" },
}
local PLAIN_DAY = { id = "clover", lighting = {}, terrainColors = {} }
-- Everything a theme can change, as one comparable text per property.
local function moodOf(env)
	local Lighting, terrain = env.game:GetService("Lighting"), env.workspace.Terrain
	local mood = {}
	local function note(object, properties)
		for _, property in properties do
			mood[`{object.ClassName}.{property}`] = tostring(object[property])
		end
	end
	note(Lighting, { "ClockTime", "Ambient", "ShadowSoftness", "GlobalShadows", "Brightness" })
	note(Lighting:FindFirstChildOfClass("Atmosphere"), { "Density", "Haze" })
	note(Lighting:FindFirstChildOfClass("Sky"), {
		"SkyboxBk",
		"SkyboxDn",
		"SkyboxFt",
		"SkyboxLf",
		"SkyboxRt",
		"SkyboxUp",
		"StarCount",
	})
	note(terrain:FindFirstChildOfClass("Clouds"), { "Enabled", "Cover" })
	note(terrain, { "WaterColor", "WaterWaveSize" })
	note(env.workspace, { "GlobalWind" })
	for _, material in { "Grass", "Slate" } do
		mood[material] = tostring(terrain:GetMaterialColor(env.Enum.Material[material]))
	end
	return mood
end

local function sameMood(actual, expected)
	for key, value in expected do
		equal(actual[key], value, key)
	end
end

test("themes: nothing is left of the course before", function()
	local session, client = launch({
		workspace = { import("core") },
		content = { artIndex = ART_INDEX, looks = LOOKS },
	})
	client:exec(function(env)
		local Theme = worldModule(env, "Theme")
		local Lighting = env.game:GetService("Lighting")
		Theme.configure(worldModule(env, "ArtLibrary").get(), false)
		Theme.apply(PLAIN_DAY, true)
		local day = moodOf(env)
		Theme.apply(NIGHT, true)
		local night = moodOf(env)
		equal(Lighting.ClockTime, 0)
		equal(Lighting.Ambient, Color3.fromHex("102040"))
		equal(Lighting:FindFirstChildOfClass("Sky").SkyboxUp, "rbxassetid://sky_night_up")
		equal(night["Clouds.Enabled"], "false", "the clouds are in the paint")
		equal(Lighting:FindFirstChildOfClass("Atmosphere").Haze, 0)
		equal(env.workspace.GlobalWind, Vector3.new(1, 2, 3))
		equal(env.workspace.Terrain:GetMaterialColor(env.Enum.Material.Slate), Color3.fromHex("2B2350"))
		Theme.apply(PLAIN_DAY, true)
		sameMood(moodOf(env), day)

		-- Gliding ends at the same place, also when it is interrupted half way.
		Theme.apply(NIGHT)
		env.task.wait(0.5)
		check(Lighting.ShadowSoftness > 0.2 and Lighting.ShadowSoftness < 0.8, "half way")
		equal(Lighting.ClockTime, 0, "the sun does not race over the sky")
		Theme.apply(PLAIN_DAY)
		env.task.wait(1.2)
		local now = moodOf(env)
		near(tonumber(now["Lighting.ShadowSoftness"]), 0.2, 1e-4)
		equal(now["Sky.SkyboxBk"], day["Sky.SkyboxBk"])
		Theme.apply(NIGHT)
		env.task.wait(1.2)
		near(Lighting.ShadowSoftness, 0.8, 1e-4)

		Theme.configure(worldModule(env, "ArtLibrary").get(), true)
		equal(Lighting.GlobalShadows, false, "slow devices")
		equal(#Lighting:GetChildren(), 5, "one of each effect")
		Theme.configure(worldModule(env, "ArtLibrary").get(), false)
		sameMood(moodOf(env), night)
	end)
	noErrors(session)
end)

test("themes: a painted sky and its light need all six pictures", function()
	local imports = { nothing = {}, incomplete = { import("core", { omit = { sky_night_dn = true } }) } }
	for label, workspace in imports do
		local session, client =
			launch({ workspace = workspace, content = { artIndex = ART_INDEX, looks = LOOKS } })
		client:exec(function(env)
			local Theme = worldModule(env, "Theme")
			local plain = env.Instance.new("Sky")
			Theme.configure(worldModule(env, "ArtLibrary").get(), false)
			Theme.apply(NIGHT, true)
			local mood = moodOf(env)
			for _, side in { "Bk", "Dn", "Ft", "Lf", "Rt", "Up" } do
				equal(mood[`Sky.Skybox{side}`], plain[`Skybox{side}`], label)
			end
			equal(mood["Sky.StarCount"], "1500", "the stars of the usual sky")
			equal(mood["Clouds.Enabled"], "true")
			near(tonumber(mood["Atmosphere.Density"]), 0.5, 1e-4)
			near(tonumber(mood["Atmosphere.Haze"]), 1, 1e-4)
		end)
		noErrors(session)
	end
end)

-- ------------------------------------------------------------ the real thing

local function readFolder(path)
	local files = {}
	for _, entry in if host.isDir(path) then host.listDir(path) else {} do
		local name = string.match(entry, "^([%w_]+)%.json$")
		if name then
			files[name] = host.jsonDecode(host.readFile(`{path}/{entry}`))
		end
	end
	return files
end

test("every prop and hole of the game can be built, from parts and from meshes", function()
	local props, holes = readFolder("assets/props"), readFolder("assets/holes")
	-- The floor the ball rolls on is long and not shown.
	for _, hole in holes do
		if hole.physics then
			hole.physics.verts, hole.physics.tris = {}, {}
		end
	end
	local shelf = { id = "shelf", course = "clover", art = { movers = {}, props = {} } }
	for name in props do
		table.insert(
			shelf.art.props,
			{ prop = name, at = { #shelf.art.props * 20, 0, 0, 0, 30, 0 }, tint = "FF8A3D" }
		)
	end
	holes.shelf = shelf
	local index = Shot.artIndex()
	local models = {}
	for file in index.files do
		table.insert(models, import(file, { index = index }))
	end
	for _, imports in { {}, models } do
		local session, client = launch({
			workspace = imports,
			content = {
				holes = holes,
				props = props,
				courses = readFolder("assets/courses"),
				looks = host.jsonDecode(host.readFile("assets/looks.json")),
				artIndex = index,
			},
		})
		client:exec(function(env)
			local HoleBuilder = worldModule(env, "HoleBuilder")
			local Content = env.require(env.game.ReplicatedStorage.Shared.Content)
			local library = worldModule(env, "ArtLibrary").get()
			for id in holes do
				local built = HoleBuilder.build(Content.hole(id), ORIGIN, library, { budgetMs = math.huge })
				check(built:wait(), id)
				built:update(1)
				built:destroy()
			end
			equal(next(library.misfits), nil, "every mesh of the art index fits")
		end)
		noErrors(session)
		equal(#session.warnings, 0, session.warnings[1] and session.warnings[1].message)
	end
end)

-- What the art files hold for a kind of data ("NORMAL", ...), a few of every mesh: calls visit(mesh name, x, y, z).
local function eachVertex(path, attribute, step, visit)
	local file = buffer.fromstring(host.readFile(path))
	local jsonSize = buffer.readu32(file, 12)
	local doc = host.jsonDecode(buffer.readstring(file, 20, jsonSize))
	local start = 20 + jsonSize + 8
	for _, mesh in doc.meshes do
		for _, primitive in mesh.primitives do
			local accessor = doc.accessors[primitive.attributes[attribute] + 1]
			local view = doc.bufferViews[accessor.bufferView + 1]
			equal(accessor.componentType, 5126, `{mesh.name}: {attribute} in floats`)
			local at = start + (view.byteOffset or 0) + (accessor.byteOffset or 0)
			for i = 0, accessor.count - 1, step do
				local k = at + i * (view.byteStride or 12)
				visit(
					mesh.name,
					buffer.readf32(file, k),
					buffer.readf32(file, k + 4),
					buffer.readf32(file, k + 8)
				)
			end
		end
	end
end

test("the normals in the art files are one stud long", function()
	local files = 0
	for _, entry in host.listDir("assets/art") do
		if string.match(entry, "%.glb$") then
			files += 1
			local wrong, first = 0, nil
			eachVertex(`assets/art/{entry}`, "NORMAL", 11, function(name, x, y, z)
				if math.abs(math.sqrt(x * x + y * y + z * z) - 1) > 0.002 then
					wrong += 1
					first = first or name
				end
			end)
			equal(wrong, 0, `{entry}: normals of another length, the first in {first}`)
		end
	end
	check(files >= 6, "art files")
end)

local function rgb(hex)
	local color = {}
	for i = 1, 3 do
		color[i] = tonumber(string.sub(hex, i * 2 - 1, i * 2), 16) / 255
	end
	return color
end

local function luminance(color, shade)
	local sum = 0
	for i, weight in { 0.2126, 0.7152, 0.0722 } do
		local c = math.min(color[i] * shade, 1)
		sum += weight * (if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4)
	end
	return sum
end

test("the white ball stands out on the tee of every world", function()
	local prop = host.jsonDecode(host.readFile("assets/props/tee_marker.json"))
	local piece = prop.pieces[1]
	check(piece.tint, "the mat takes the colour of the world")
	-- The ball lies on the highest part that reaches over the middle.
	local field, top = nil, -math.huge
	for _, part in piece.parts do
		local over = math.abs(part[2]) < 0.1 and math.abs(part[4]) < 0.1
		local height = part[3] + (if part[1] == "C" then part[8] else part[10]) / 2
		if over and height > top then
			field, top = rgb(prop.paints[part[#part]][1]), height
		end
	end
	local shade = math.max(field[1], field[2], field[3]) / math.max(unpack(rgb(piece.color)))
	for id, course in readFolder("assets/courses") do
		local accent = course.accent or (course.theme and course.theme.accent)
		if accent then
			local contrast = 1.05 / (luminance(rgb(accent), shade) + 0.05)
			check(
				contrast >= 2.5,
				string.format("%s: contrast %.1f between the ball and the tee", id, contrast)
			)
		end
	end
end)

T.finish()
