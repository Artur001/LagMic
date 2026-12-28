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
		local library = worldModule(env, "ArtLibrary").load()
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
		local library = worldModule(env, "ArtLibrary").load()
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
			local library = worldModule(env, "ArtLibrary").load()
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
		check(not worldModule(env, "ArtLibrary").load():has("oak_a_body"))
	end)
	noErrors(session)
end)

test("an old copy next to a new one does no harm", function()
	local old = import("clover", { resize = { clover_1_turf = 1.2 }, frame = CFrame.new(300, 0, 0) })
	for _, models in { { old, import("clover") }, { import("clover"), old } } do
		local _, client = launch({ workspace = models, content = { artIndex = ART_INDEX, looks = LOOKS } })
		client:exec(function(env)
			local library = worldModule(env, "ArtLibrary").load()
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
		local library = worldModule(env, "ArtLibrary").load()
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

T.finish()
