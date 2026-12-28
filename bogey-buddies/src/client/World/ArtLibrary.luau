--!strict
--[[
	The sculpted meshes, materials and pictures that the owner imported in Studio.

	The game works without them: whoever wants to show something asks has() first and builds it from plain parts when
	the answer is no. A MeshPart is only used when it is where the art index expects it and as big as it should be, so
	an old or damaged import shows up as plain parts, never as a twisted mesh.

		local library = ArtLibrary.get()
		if library:has("oak_a_body") then
			local part = library:clone("oak_a_body", cframe, 1.2, "painted")
		end
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArtTypes = require(script.Parent.ArtTypes)
local GameContent = require(ReplicatedStorage.Shared.Content)
local ImportFit = require(script.Parent.ImportFit)
local Values = require(script.Parent.Values)

local PATIENCE = 10 -- seconds to wait for the server to collect the imports
local ICON_SIZE = 128 -- pixels
local WHITE = Color3.new(1, 1, 1)
local PLAIN: ArtTypes.Look = { material = "SmoothPlastic" }
local PROBES = { probe_o = "o", probe_x = "x", probe_y = "y", probe_z = "z" }

-- Colours of the looks whose picture brings its own, for the time without it.
local PLAIN_COLORS = {
	timber = "B27C48",
	bark = "7A5638",
	hay = "E3BE62",
	stone = "B9B4AA",
	cobble = "A7A199",
	brick = "B5654A",
	rock = "8C8480",
	dirt = "8A6242",
	moon = "9A9AB0",
	sand = "F2D49B",
	snow = "F4F8FF",
	ice = "A9DDF5",
	lava = "FF7A2E",
	water = "3FA7C4",
}

-- Pictures that fade out softly. Roblox blends them smoothly only when the part itself is at least 0.02 transparent.
local SOFT_LOOKS = { shade = true, blob = true }
local SOFT_TRANSPARENCY = 0.03

type MeshEntry = { file: string, at: { number }, center: { number }, size: { number } }
type CarrierEntry = { file: string, mesh: string }

-- assets/art/index/
export type Index = {
	files: { [string]: { root: string, probes: { [string]: { number } } } },
	meshes: { [string]: MeshEntry },
	looks: { [string]: CarrierEntry },
	images: { [string]: CarrierEntry },
}

export type Icon = { image: string, offset: Vector2, size: Vector2 }

type Mesh = { source: MeshPart, shape: ImportFit.Shape }

type Data = {
	index: Index,
	looks: { [string]: ArtTypes.Look },
	icons: { [string]: { number } },
	files: { [string]: string }, -- file of every mesh and carrier
	imported: { [string]: boolean }, -- files of which at least one part was found
	meshes: { [string]: Mesh },
	misfits: { [string]: boolean }, -- meshes that were found but do not fit
	carriers: { [string]: MeshPart },
	surfaces: { [string]: SurfaceAppearance }, -- by look
}

local ArtLibrary = {}
ArtLibrary.__index = ArtLibrary

export type ArtLibrary = typeof(setmetatable({} :: Data, ArtLibrary))

-- Studio may add "_Node" or a number to a name. Returns the known name that is left without them.
local function knownName(name: string, known: { [string]: any }): string?
	for _ = 1, 3 do
		if known[name] then
			return name
		end
		local shorter = string.gsub(name, "_Node$", "")
		if shorter == name then
			shorter = string.gsub(name, "[%s_.(]*%d+%)?$", "")
		end
		name = shorter
	end
	return nil
end

-- Studio makes a Model for every mesh and puts a MeshPart into it, and either of them may carry the name.
local function nameOf(part: MeshPart, known: { [string]: any }, import: Instance): string?
	local instance: Instance? = part
	while instance and instance ~= import do
		local name = knownName(instance.Name, known)
		if name then
			return name
		end
		instance = instance.Parent
	end
	return nil
end

local function pictureOf(part: MeshPart): string?
	local surface = part:FindFirstChildOfClass("SurfaceAppearance")
	local uri = if surface then surface.ColorMapContent.Uri else part.TextureContent.Uri
	return if uri ~= "" then uri else nil
end

-- Studio makes a SurfaceAppearance only when a material has more than a colour picture.
local function surfaceOf(carrier: MeshPart): SurfaceAppearance?
	local surface = carrier:FindFirstChildOfClass("SurfaceAppearance")
	local picture = pictureOf(carrier)
	if surface or not picture then
		return surface
	end
	local ok, made = pcall(function()
		return AssetService:CreateSurfaceAppearanceAsync({ ColorMap = Content.fromUri(picture) })
	end)
	return if ok then made else nil
end

-- index, looks and icons are the content files, art the folder with the imported models. Waits only when Studio left
-- out a SurfaceAppearance.
function ArtLibrary.new(
	index: Index,
	looks: { [string]: ArtTypes.Look },
	icons: { [string]: { number } },
	art: Instance?
): ArtLibrary
	local files: { [string]: string } = {}
	for name, mesh in index.meshes do
		files[name] = mesh.file
	end
	for _, carriers in { index.looks, index.images } do
		for _, carrier in carriers do
			files[carrier.mesh] = carrier.file
		end
	end

	local self = setmetatable(
		{
			index = index,
			looks = looks,
			icons = icons,
			files = files,
			imported = {},
			meshes = {},
			misfits = {},
			carriers = {},
			surfaces = {},
		} :: Data,
		ArtLibrary
	)

	for _, import in if art then art:GetChildren() else {} do
		self:_read(import)
	end
	for look, carrier in index.looks do
		local part = self.carriers[carrier.mesh]
		local surface = if part then surfaceOf(part) else nil
		if surface then
			if SOFT_LOOKS[look] then
				surface.AlphaMode = Enum.AlphaMode.Transparency
			end
			self.surfaces[look] = surface
		end
	end
	return self
end

-- Takes stock of one imported file.
function ArtLibrary._read(self: ArtLibrary, import: Instance)
	local found: { { name: string, part: MeshPart } } = {}
	local probes: { [string]: Vector3 } = {}
	local file: string? = nil
	for _, part in import:GetDescendants() do
		if not part:IsA("MeshPart") then
			continue
		end
		local name = nameOf(part, self.files, import)
		if name then
			table.insert(found, { name = name, part = part })
			file = self.files[name]
		else
			local probe = nameOf(part, PROBES, import)
			if probe then
				probes[PROBES[probe]] = part.Position
			end
		end
	end
	if not file then
		return
	end
	self.imported[file] = true

	local fit = self:_fit(file, probes)
	for _, candidate in found do
		local name, part = candidate.name, candidate.part
		local entry = self.index.meshes[name]
		if not entry then
			self.carriers[name] = part
			continue
		end
		local shape = if fit
			then ImportFit.check(
				fit,
				Values.vector(entry.at),
				Values.vector(entry.center),
				Values.vector(entry.size),
				part.CFrame,
				part.Size
			)
			else nil
		if shape then
			-- Several copies of a file may be around, perhaps an old one, and "rock_7" from an old one may look like
			-- "rock" with a number behind it: any mesh that fits will do.
			self.meshes[name] = { source = part, shape = shape }
			self.misfits[name] = nil
			part:ClearAllChildren()
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
		elseif not self.meshes[name] then
			self.misfits[name] = true
		end
	end
end

function ArtLibrary._fit(self: ArtLibrary, file: string, found: { [string]: Vector3 }): ImportFit.Fit?
	local o, x, y, z = found.o, found.x, found.y, found.z
	if o == nil or x == nil or y == nil or z == nil then
		return nil
	end
	local places = self.index.files[file].probes
	local expected = {
		o = Values.vector(places.o),
		x = Values.vector(places.x),
		y = Values.vector(places.y),
		z = Values.vector(places.z),
	}
	return ImportFit.fromProbes(expected, { o = o, x = x, y = y, z = z })
end

-- Whether a mesh can be used.
function ArtLibrary.has(self: ArtLibrary, name: string): boolean
	return self.meshes[name] ~= nil
end

-- Whether a material looks as it should: it needs no picture, or its picture was imported.
function ArtLibrary.hasLook(self: ArtLibrary, look: string): boolean
	local entry = self.looks[look] or PLAIN
	return (entry.texture == nil and not SOFT_LOOKS[look]) or self.surfaces[look] ~= nil
end

-- A copy of a mesh, ready to be parented. cframe is the frame of the mesh's own origin.
-- Without its picture a material shows the Roblox material that comes closest, in plainColor.
function ArtLibrary.clone(
	self: ArtLibrary,
	name: string,
	cframe: CFrame,
	scale: number?,
	look: string?,
	tint: Color3?,
	plainColor: Color3?
): MeshPart
	local mesh = self.meshes[name] or error(`the mesh "{name}" was not imported, ask has() first`, 2)
	local factor = scale or 1
	local offset = mesh.shape.offset
	local part = mesh.source:Clone()
	part.Size = mesh.shape.size * factor
	part.CFrame = cframe * (offset.Rotation + offset.Position * factor)

	local lookName = look or "painted"
	local entry = self.looks[lookName] or PLAIN
	local plain = plainColor or tint or Values.color(PLAIN_COLORS[lookName])
	part.Color = if entry.texture then plain else tint or WHITE
	part.Material = (Enum.Material :: any)[entry.material]
	part.Transparency = entry.transparency or 0
	part.Reflectance = entry.reflectance or 0
	if SOFT_LOOKS[lookName] then
		part.Transparency = math.max(part.Transparency, SOFT_TRANSPARENCY)
	end
	local surface = self.surfaces[lookName]
	if surface then
		local copy = surface:Clone()
		copy.Color = tint or WHITE
		copy.Parent = part
	end
	return part
end

-- The id of an imported picture, for ImageLabels, particles and skies.
function ArtLibrary.image(self: ArtLibrary, name: string): string?
	local entry = self.index.images[name]
	local carrier = if entry then self.carriers[entry.mesh] else nil
	return if carrier then pictureOf(carrier) else nil
end

-- One icon of the icon sheet: use the three values as Image, ImageRectOffset and ImageRectSize. The white sheet is for
-- tinting, the coloured one for places where a picture has to explain itself.
function ArtLibrary.icon(self: ArtLibrary, name: string, colored: boolean?): Icon?
	local cell = self.icons[name]
	local image = if cell then self:image(if colored then "icons_color" else "icons") else nil
	if not image then
		return nil
	end
	return {
		image = image,
		offset = Vector2.new(cell[1], cell[2]) * ICON_SIZE,
		size = Vector2.one * ICON_SIZE,
	}
end

-- One line for the output window.
function ArtLibrary.summary(self: ArtLibrary): string
	local missing, misfits, meshes = {}, {}, 0
	for name, file in self.index.files do
		if not self.imported[name] then
			table.insert(missing, file.root)
		end
	end
	for name in self.misfits do
		table.insert(misfits, name)
	end
	for _ in self.meshes do
		meshes += 1
	end
	table.sort(missing)
	table.sort(misfits)

	if next(self.imported) == nil then
		return "Art: no imported files, everything is shown with plain parts (docs/SETUP.md explains the import)"
	end
	local text = `Art: {meshes} meshes are ready`
	if #missing > 0 then
		text ..= `, not imported yet: {table.concat(missing, ", ")}`
	end
	if #misfits > 0 then
		local names = table.concat(misfits, ", ", 1, math.min(#misfits, 5))
		text ..= `, {#misfits} do not fit and stay plain parts (such as {names}): delete that import and do it again`
	end
	return text
end

local function waitForArt(): Instance?
	local deadline = os.clock() + PATIENCE
	repeat
		local art = ReplicatedStorage:FindFirstChild("Art")
		if art and art:GetAttribute("Ready") then
			return art
		end
		task.wait(0.1)
	until os.clock() > deadline
	return nil
end

local function read(name: string, default: any): any
	local module = ReplicatedStorage:WaitForChild("Content"):FindFirstChild(name)
	return if module then require(module) :: any else default
end

local shared: ArtLibrary? = nil
local waiting: { thread }? = nil -- exists while the shared library is being put together

local function putTogether(): ArtLibrary
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	local index: Index = GameContent.artIndex()
	local looks, icons = read("Looks", {}), read("Icons", {})
	local ok, library = pcall(ArtLibrary.new, index, looks, icons, waitForArt())
	if not ok then
		warn(`The imported art could not be read, so everything is shown with plain parts: {library}`)
		library = ArtLibrary.new(index, looks, icons)
	end
	print(library:summary())
	return library
end

-- The one library of this client. The first call waits until the game and the imports have arrived.
function ArtLibrary.get(): ArtLibrary
	if shared then
		return shared
	elseif waiting then
		table.insert(waiting, coroutine.running())
		local arrived: ArtLibrary = coroutine.yield()
		return arrived
	end
	local queue: { thread } = {}
	waiting = queue
	local library = putTogether()
	shared = library
	for _, thread in queue do
		task.spawn(thread, library)
	end
	return library
end

ArtLibrary.load = ArtLibrary.get -- for src/client/Art.luau

return ArtLibrary
