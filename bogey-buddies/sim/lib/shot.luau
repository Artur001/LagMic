--!strict
--[[
	Screenshots of the running game:

		local Shot = load("sim/lib/shot.luau")
		local game = Game.launch({ place = Shot.placeWithArt("build/real_place.json") }) -- or a normal launch: plain parts
		local ana = game:join("Ana", { viewport = { 844, 390 } })
		game:run(4)
		Shot.take(ana.client, "aiming")

	and then `node tools/render/shot.mjs aiming` draws build/shots/aiming.png. What take() writes is described in
	sim/README.md under "Pictures of the game".
]]

local FOLDER = "build/shots"
local CONTENT = "assets"
local FRAME = 1 / 30

local Shot = {}

local function numbers(value: any): { number }
	return { value.X, value.Y, value.Z }
end

local function hex(color: any): string
	return string.upper(color:ToHex())
end

-- Sequences become lists of { time, value }.
local function sequence(value: any): { any }
	local points = {}
	for index, point in value.Keypoints do
		points[index] =
			{ point.Time, if typeof(point.Value) == "Color3" then hex(point.Value) else point.Value }
	end
	return points
end

local function range(value: any): { number }
	return { value.Min, value.Max }
end

-- Where an emitter sits and how big the box is that its particles come from.
local function emitterBox(emitter: any): (any, any)
	local parent = emitter.Parent
	if parent and parent:IsA("Attachment") then
		return parent.WorldCFrame, nil
	elseif parent and parent:IsA("BasePart") then
		return parent.CFrame, parent.Size
	end
	return nil, nil
end

local function describeEmitter(emitter: any): any
	local cframe, size = emitterBox(emitter)
	return {
		name = emitter.Name,
		cframe = cframe and { cframe:GetComponents() },
		size = size and numbers(size),
		texture = emitter.Texture,
		rate = emitter.Rate,
		lifetime = range(emitter.Lifetime),
		speed = range(emitter.Speed),
		spread = { emitter.SpreadAngle.X, emitter.SpreadAngle.Y },
		direction = emitter.EmissionDirection.Name,
		acceleration = numbers(emitter.Acceleration),
		drag = emitter.Drag,
		rotation = range(emitter.Rotation),
		rotSpeed = range(emitter.RotSpeed),
		orientation = emitter.Orientation.Name,
		particleSize = sequence(emitter.Size),
		squash = sequence(emitter.Squash),
		transparency = sequence(emitter.Transparency),
		color = sequence(emitter.Color),
		emission = emitter.LightEmission,
		influence = emitter.LightInfluence,
		brightness = emitter.Brightness,
		zOffset = emitter.ZOffset,
		timeScale = emitter.TimeScale,
	}
end

-- What Beam and Trail have in common.
local function describeRibbon(item: any): any
	return {
		class = item.ClassName,
		name = item.Name,
		texture = item.Texture,
		textureLength = item.TextureLength,
		textureMode = item.TextureMode.Name,
		faceCamera = item.FaceCamera,
		transparency = sequence(item.Transparency),
		color = sequence(item.Color),
		emission = item.LightEmission,
		brightness = item.Brightness,
	}
end

local function describeBeam(beam: any): any
	local out = describeRibbon(beam)
	out.from = { beam.Attachment0.WorldCFrame:GetComponents() }
	out.to = { beam.Attachment1.WorldCFrame:GetComponents() }
	out.curve = { beam.CurveSize0, beam.CurveSize1 }
	out.width = { beam.Width0, beam.Width1 }
	out.segments = beam.Segments
	out.textureSpeed = beam.TextureSpeed
	return out
end

-- Particles that are in the air: a steady stream, or bursts from Emit() that are not older than their lifetime.
local function describeParticles(client: any, now: number): { any }
	local found = {}
	local function add(emitter: any, extra: any)
		local described = describeEmitter(emitter)
		for key, value in extra do
			described[key] = value
		end
		if described.cframe then
			table.insert(found, described)
		end
	end
	local since: { [any]: number } = {}
	for _, entry in client.session.vfxLog do
		if entry.peer == client and entry.kind == "Enabled" then
			since[entry.emitter] = entry.time
		elseif entry.peer == client then
			local emitter = entry.emitter
			local age = (now - entry.time) * emitter.TimeScale
			if age < emitter.Lifetime.Max and emitter:IsDescendantOf(client.workspace) then
				add(
					emitter,
					{ burst = entry.count, age = age, at = entry.position and numbers(entry.position) }
				)
			end
		end
	end
	for _, item in client.workspace:GetDescendants() do
		if item:IsA("ParticleEmitter") and item.Enabled and item.Rate > 0 then
			add(item, { age = if since[item] then now - since[item] else nil })
		end
	end
	return found
end

-- Lets the game go on for a moment and notes the way of every trail meanwhile.
local function recordTrails(client: any, seconds: number): { any }
	local histories: { [any]: { any } } = {}
	local finish = client.session.now + seconds
	while true do
		for _, item in client.workspace:GetDescendants() do
			if item:IsA("Trail") and item.Enabled and item.Attachment0 and item.Attachment1 then
				histories[item] = histories[item] or {}
				table.insert(histories[item], {
					time = client.session.now,
					a = numbers(item.Attachment0.WorldPosition),
					b = numbers(item.Attachment1.WorldPosition),
				})
			end
		end
		if client.session.now >= finish - FRAME / 2 then
			break
		end
		client.session:run(FRAME)
	end
	local trails = {}
	for item, history in histories do
		if item:IsDescendantOf(client.workspace) then
			local out = describeRibbon(item)
			out.lifetime = item.Lifetime
			out.widthScale = sequence(item.WidthScale)
			out.history = history
			for _, point in history do
				point.age = client.session.now - point.time
				point.time = nil
			end
			table.insert(trails, out)
		end
	end
	return trails
end

local FACING = {
	Front = { 0, 0 },
	Back = { 0, 180 },
	Left = { 0, 90 },
	Right = { 0, -90 },
	Top = { 90, 0 },
	Bottom = { -90, 0 },
}

local function describeLight(light: any): any
	local cframe = emitterBox(light)
	local isPoint = light:IsA("PointLight")
	if not cframe then
		return nil
	end
	if not isPoint then
		local turn = FACING[light.Face.Name]
		cframe *= host.datatypes.CFrame.fromOrientation(math.rad(turn[1]), math.rad(turn[2]), 0)
	end
	return {
		class = light.ClassName,
		cframe = { cframe:GetComponents() },
		Brightness = light.Brightness,
		Range = light.Range,
		Color = hex(light.Color),
		Angle = if isPoint then nil else light.Angle,
	}
end

-- What the renderer reads of the objects that make up the mood.
local MOOD = {
	Atmosphere = { "Density", "Offset", "Color", "Decay", "Glare", "Haze" },
	Clouds = { "Enabled", "Cover", "Density", "Color" },
	BloomEffect = { "Enabled", "Intensity", "Size", "Threshold" },
	ColorCorrectionEffect = { "Enabled", "Brightness", "Contrast", "Saturation", "TintColor" },
	Sky = {
		"StarCount",
		"SunAngularSize",
		"MoonAngularSize",
		"CelestialBodiesShown",
		"SkyboxBk",
		"SkyboxDn",
		"SkyboxFt",
		"SkyboxLf",
		"SkyboxRt",
		"SkyboxUp",
	},
}

local function describeMood(client: any): { any }
	local found = {}
	for _, parent in { client.game:GetService("Lighting"), client.workspace.Terrain } do
		for _, child in parent:GetChildren() do
			local names = MOOD[child.ClassName]
			if names then
				local out: any = { class = child.ClassName }
				for _, name in names do
					local value = child[name]
					out[name] = if typeof(value) == "Color3" then hex(value) else value
				end
				table.insert(found, out)
			end
		end
	end
	return found
end

-- What a head gets: name, size, place from the middle of the head (the face looks to -Z), turn in degrees, colour.
local INK = "1C1C22"
local FACE = {
	{ "Eye", { 0.13, 0.3, 0.06 }, { -0.24, 0.08, -0.7 }, { 0, 19, 0 }, INK },
	{ "Eye", { 0.13, 0.3, 0.06 }, { 0.24, 0.08, -0.7 }, { 0, -19, 0 }, INK },
	{ "Smile", { 0.3, 0.08, 0.06 }, { 0, -0.32, -0.725 }, { 0, 0, 0 }, INK },
	{ "Smile", { 0.17, 0.08, 0.06 }, { -0.2, -0.275, -0.7 }, { 0, 16, -35 }, INK },
	{ "Smile", { 0.17, 0.08, 0.06 }, { 0.2, -0.275, -0.7 }, { 0, -16, 35 }, INK },
	{ "Hair", { 0.5, 1.64, 1.64 }, { 0, 0.62, 0.03 }, { 0, 0, 90 }, "" },
	{ "Hair", { 1.1, 0.8, 0.4 }, { 0, 0.15, 0.6 }, { 0, 0, 0 }, "" },
}
local HAIR = { "3B2417", "F2B233", "1C1C22", "B5512E", "7A4A2A", "E8D9B8" }

-- On Roblox everybody brings an avatar with a face. The simulator's stand-ins have none, so the pictures give them one.
local function giveFaces(client: any, scene: any)
	local owners = {}
	for _, player in client.game:GetService("Players"):GetPlayers() do
		local head = player.Character and player.Character:FindFirstChild("Head")
		if head then
			owners[string.format("%.2f %.2f %.2f", head.Position.X, head.Position.Y, head.Position.Z)] =
				player.UserId
		end
	end
	local CFrame = host.datatypes.CFrame
	for index = 1, #scene.parts do
		local head = scene.parts[index]
		local owner = head.name == "Head"
			and owners[string.format("%.2f %.2f %.2f", head.cframe[1], head.cframe[2], head.cframe[3])]
		if owner then
			local middle = CFrame.new(table.unpack(head.cframe))
			for _, piece in FACE do
				local at, turn = piece[3], piece[4]
				local place = middle
					* CFrame.new(at[1], at[2], at[3])
					* CFrame.fromOrientation(math.rad(turn[1]), math.rad(turn[2]), math.rad(turn[3]))
				local part = table.clone(head)
				part.name, part.size = piece[1], piece[2]
				part.shape = if piece[4][3] == 90 then "Cylinder" else "Block"
				part.color = if piece[5] == "" then HAIR[owner % #HAIR + 1] else piece[5]
				part.cframe = { place:GetComponents() }
				table.insert(scene.parts, part)
			end
			-- An upright cylinder, not a roll that lies on the shoulders.
			head.cframe = { (middle * CFrame.fromOrientation(0, 0, math.rad(90))):GetComponents() }
			head.size = { 1.3, 1.45, 1.45 }
		end
	end
end

-- Everything that dumpScene() leaves out but a picture needs.
function Shot.scene(client: any, seconds: number?): any
	local trails = recordTrails(client, seconds or 0)
	local scene = client:dumpScene()
	scene.emitters = describeParticles(client, client.session.now)
	scene.trails = trails
	scene.beams = {}
	scene.looks = {}
	scene.lights = {}
	scene.effects = describeMood(client)
	scene.time = client.session.now
	giveFaces(client, scene)
	for _, item in client.workspace:GetDescendants() do
		if item:IsA("Beam") and item.Enabled and item.Attachment0 and item.Attachment1 then
			table.insert(scene.beams, describeBeam(item))
		elseif item:IsA("Light") and item.Enabled then
			table.insert(scene.lights, describeLight(item))
		elseif item:IsA("SurfaceAppearance") and item.Parent then
			-- In the order of the parts one cannot match them, so the pictures are found by mesh, place and colour.
			local part = item.Parent
			table.insert(scene.looks, {
				mesh = part.Name,
				at = numbers(part.CFrame.Position),
				picture = item.ColorMapContent.Uri,
				color = hex(item.Color),
			})
		end
	end
	local terrain = client.workspace.Terrain
	scene.water = {
		WaterColor = hex(terrain.WaterColor),
		WaterReflectance = terrain.WaterReflectance,
		WaterTransparency = terrain.WaterTransparency,
		WaterWaveSize = terrain.WaterWaveSize,
	}
	return scene
end

--[[
	Writes build/shots/<name>.scene.json and .gui.json for tools/render/shot.mjs. A name with a "/" is a path of its own.
	options.trails: seconds the game runs on before the picture is taken, so that trails have something to show.
	options.view: another camera, { eye = Vector3, target = Vector3, fov = 70 }; the interface is then left out.
]]
function Shot.take(client: any, name: string, options: any?): string
	local settings = options or {}
	local path = if string.find(name, "/", 1, true) then name else `{FOLDER}/{name}`
	local scene = Shot.scene(client, settings.trails)
	local view = settings.view
	if view then
		scene.view = { eye = numbers(view.eye), target = numbers(view.target), fov = view.fov or 70 }
	end
	host.writeFile(`{path}.scene.json`, host.jsonEncode(scene))
	host.writeFile(`{path}.gui.json`, if view then "null" else host.jsonEncode(client:dumpGui()))
	return path
end

-- Which mesh and picture is in which art file: all files of assets/art/index together.
function Shot.artIndex(): any
	local index = { files = {}, meshes = {}, looks = {}, images = {} } :: any
	for _, file in host.listDir(`{CONTENT}/art/index`) do
		if string.match(file, "%.json$") then
			local own = host.jsonDecode(host.readFile(`{CONTENT}/art/index/{file}`))
			for section, entries in index do
				for name, entry in own[section] do
					entries[name] = entry
				end
			end
		end
	end
	return index
end

-- The place as it looks after the owner has imported our art files in Studio, for pictures of the sculpted version.
-- Build the place file again whenever assets/art/index has changed, otherwise meshes "do not fit".
-- The pictures get addresses like "bogey://image/icons", which the renderer looks up in assets/.
function Shot.placeWithArt(placePath: string?): any
	local place = host.jsonDecode(host.readFile(placePath or "build/real_place.json"))
	local index = Shot.artIndex()
	local models: { [string]: any } = {}

	local function add(file: string, name: string, center: { number }, size: { number }, children: any?)
		table.insert(models[file].k, {
			c = "MeshPart",
			n = name,
			k = children,
			p = {
				Anchored = true,
				MeshId = `bogey://mesh/{name}`,
				CFrame = { "CFrame", center[1], center[2], center[3], 1, 0, 0, 0, 1, 0, 0, 0, 1 },
				Size = {
					"Vector3",
					math.max(size[1], 0.001),
					math.max(size[2], 0.001),
					math.max(size[3], 0.001),
				},
			},
		})
	end

	for file, entry in index.files do
		models[file] = { c = "Model", n = entry.root, k = {} }
		for letter, at in entry.probes do
			add(file, `probe_{letter}`, at, { 0.5, 0.5, 0.5 })
		end
	end
	for name, mesh in index.meshes do
		local at, center = mesh.at, mesh.center
		add(mesh.file, name, { at[1] + center[1], at[2] + center[2], at[3] + center[3] }, mesh.size)
	end
	for kind, carriers in { look = index.looks, image = index.images } do
		for name, carrier in carriers do
			local surface = {
				c = "SurfaceAppearance",
				n = "SurfaceAppearance",
				p = { ColorMapContent = { "Content", `bogey://{kind}/{name}` } },
			}
			add(carrier.file, carrier.mesh, { 0, 0, -20 }, { 1, 1, 0.1 }, { surface })
		end
	end

	for _, service in place.k do
		if service.c == "Workspace" then
			service.k = service.k or {}
			for _, model in models do
				table.insert(service.k, model)
			end
		end
	end
	return place
end

return Shot
