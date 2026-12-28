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
local RunService = game:GetService("RunService")

local ArtTypes = require(script.Parent.ArtTypes)
local GameContent = require(ReplicatedStorage.Shared.Content)
local ImportFit = require(script.Parent.ImportFit)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Values = require(script.Parent.Values)

local PATIENCE = 10 -- seconds to wait for the server to collect the imports
local ICON_SIZE = 112 -- pixels of the sheet, see content/textures/icons.py
local WHITE = Color3.new(1, 1, 1)
local PLAIN: ArtTypes.Look = { material = "SmoothPlastic" }
local PROBES = { probe_o = "o", probe_x = "x", probe_y = "y", probe_z = "z" }
local PAINT_TOLERANCE = 0.05
local PAINT_HELP = "docs/SETUP.md, step 3, says what to do"
local SURFACE_PATIENCE = 3 -- seconds to wait for materials that Studio left out
local REPORT = 3 -- seconds: refusals come in one after the other, and one line is enough for all of them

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
	files: { [string]: { root: string, probes: { [string]: { number } }, paint: string? } },
	meshes: { [string]: MeshEntry },
	looks: { [string]: CarrierEntry },
	images: { [string]: CarrierEntry },
}

export type Icon = { image: string, offset: Vector2, size: Vector2 }

type Mesh = { source: MeshPart, shape: ImportFit.Shape }

-- What Roblox did not hand out, for another try.
type Held = {
	meshes: { [string]: Mesh },
	carriers: { [string]: MeshPart },
	surfaces: { [string]: SurfaceAppearance },
}

type Sample = { root: string, part: MeshPart, paint: Color3 } -- a cube of an import, whose painted colour is known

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
	samples: { Sample }, -- one of every import
	held: Held,
	edition: number, -- goes up when something was taken out or came back; whoever keeps copies has to make them again
	changed: Signal.Signal<number>, -- (how many pictures it was): the same moment
	_reports: boolean,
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
			samples = {},
			held = { meshes = {}, carriers = {}, surfaces = {} },
			edition = 0,
			changed = Signal.new() :: any,
			_reports = false,
		} :: Data,
		ArtLibrary
	)

	for _, import in if art then art:GetChildren() else {} do
		self:_read(import)
	end
	local coming, deadline = 0, os.clock() + SURFACE_PATIENCE
	for look, carrier in index.looks do
		local part = self.carriers[carrier.mesh]
		if part then
			coming += 1
			task.spawn(function()
				local surface = surfaceOf(part)
				if surface then
					if SOFT_LOOKS[look] then
						surface.AlphaMode = Enum.AlphaMode.Transparency
					end
					-- Its picture may have been refused while we waited.
					local place: Data | Held = if self.carriers[carrier.mesh] then self else self.held
					place.surfaces[look] = surface
					if os.clock() > deadline then
						self:_change(1)
					end
				end
				coming -= 1
			end)
		end
	end
	while coming > 0 and os.clock() < deadline do
		task.wait()
	end
	return self
end

-- Takes stock of one imported file.
function ArtLibrary._read(self: ArtLibrary, import: Instance)
	local found: { { name: string, part: MeshPart } } = {}
	local probes: { [string]: Vector3 } = {}
	local cube: MeshPart? = nil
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
				cube = part
			end
		end
	end
	if not file then
		return
	end
	self.imported[file] = true
	local known = self.index.files[file]
	if cube and known.paint then
		table.insert(self.samples, { root = known.root, part = cube, paint = Values.color(known.paint) })
	end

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

-- Moves everything whose file is one of these from one place to another. Returns how many meshes and pictures it was.
local function move(
	index: Index,
	from: Data | Held,
	to: Data | Held,
	isOne: (content: string) -> boolean
): (number, number)
	local meshes, pictures = 0, 0
	for name, mesh in from.meshes do
		if isOne(mesh.source.MeshId) then
			from.meshes[name], to.meshes[name] = nil, mesh
			meshes += 1
		end
	end
	for name, carrier in from.carriers do
		local picture = pictureOf(carrier)
		if picture and isOne(picture) then
			from.carriers[name], to.carriers[name] = nil, carrier
			pictures += 1
		end
	end
	for look, entry in index.looks do
		if to.carriers[entry.mesh] and from.surfaces[look] then
			from.surfaces[look], to.surfaces[look] = nil, from.surfaces[look]
		end
	end
	return meshes, pictures
end

function ArtLibrary._change(self: ArtLibrary, pictures: number)
	self.edition += 1
	self.changed:fire(pictures)
end

local function countOf(list: { [string]: any }): number
	local count = 0
	for _ in list do
		count += 1
	end
	return count
end

function ArtLibrary._report(self: ArtLibrary)
	if self._reports then
		return
	end
	self._reports = true
	task.wait(REPORT)
	self._reports = false
	local meshes, pictures = countOf(self.held.meshes), countOf(self.held.carriers)
	if meshes + pictures > 0 then
		warn(
			`Art: Roblox does not show {meshes} meshes and {pictures} pictures (yet). Are they still being checked?`
		)
	end
end

--[[
	Roblox does not hand out every file: some are still being checked, some were refused, some may not be used in this
	game. Whatever needs one of these is shown in the simple way from now on. isRefused gets the id of a mesh or picture.
]]
function ArtLibrary.withdraw(self: ArtLibrary, isRefused: (content: string) -> boolean)
	local meshes, pictures = move(self.index, self, self.held, isRefused)
	if meshes + pictures > 0 then
		self:_change(pictures)
		task.spawn(self._report, self)
	end
end

-- What was taken out, to ask for it once more: some files are approved in the middle of an evening.
function ArtLibrary.withheld(self: ArtLibrary): ({ MeshPart }, { string })
	local meshes, pictures = {}, {}
	for _, mesh in self.held.meshes do
		table.insert(meshes, mesh.source)
	end
	for _, carrier in self.held.carriers do
		table.insert(pictures, pictureOf(carrier) :: string)
	end
	return meshes, pictures
end

-- Puts back what can be had after all. It is seen from the next hole on.
function ArtLibrary.giveBack(self: ArtLibrary, isThere: (content: string) -> boolean)
	local meshes, pictures = move(self.index, self.held, self, isThere)
	if meshes + pictures > 0 then
		self:_change(pictures)
		print(`Art: {meshes} meshes and {pictures} pictures have arrived after all`)
	end
end

-- The imported parts of one file, for those who fetch them in advance.
function ArtLibrary.sources(self: ArtLibrary, file: string): { MeshPart }
	local names, list = {}, {}
	for name in self.meshes do
		if self.files[name] == file then
			table.insert(names, name)
		end
	end
	table.sort(names)
	for index, name in names do
		list[index] = self.meshes[name].source
	end
	return list
end

-- The imported part of one mesh, nil when it cannot be used.
function ArtLibrary.source(self: ArtLibrary, name: string): MeshPart?
	local mesh = self.meshes[name]
	return if mesh then mesh.source else nil
end

-- Whether a mesh can be used.
function ArtLibrary.has(self: ArtLibrary, name: string): boolean
	return self.meshes[name] ~= nil
end

-- The picture of a material, nil when it has none or it was not imported.
function ArtLibrary.lookPicture(self: ArtLibrary, look: string): string?
	local entry = self.index.looks[look]
	local carrier = if entry then self.carriers[entry.mesh] else nil
	return if carrier then pictureOf(carrier) else nil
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
	local missing, misfits, lost, meshes = {}, {}, {}, 0
	local function called(name: string): string
		return `{name} in {self.index.files[self.files[name]].root}`
	end
	for name, file in self.index.files do
		if not self.imported[name] then
			table.insert(missing, file.root)
		end
	end
	for name, entry in self.index.meshes do
		if self.meshes[name] then
			meshes += 1
		elseif self.misfits[name] then
			table.insert(misfits, called(name))
		elseif self.imported[entry.file] then
			table.insert(lost, called(name))
		end
	end
	for _, carriers in { self.index.looks, self.index.images } do
		for _, entry in carriers do
			local carrier = self.carriers[entry.mesh]
			if self.imported[entry.file] and not (carrier and pictureOf(carrier)) then
				table.insert(lost, called(entry.mesh))
			end
		end
	end

	if next(self.imported) == nil then
		return "Art: no imported files, everything is shown with plain parts (docs/SETUP.md explains the import)"
	end
	local function some(names: { string }): string
		table.sort(names)
		return table.concat(names, ", ", 1, math.min(#names, 5))
	end
	local text = `Art: {meshes} meshes are ready`
	if #missing > 0 then
		table.sort(missing)
		text ..= `, not imported yet: {table.concat(missing, ", ")}`
	end
	if #lost > 0 then
		text ..= `, {#lost} did not arrive and stay plain parts (such as {some(lost)}): import that file again`
	end
	if #misfits > 0 then
		text ..= `, {#misfits} do not fit and stay plain parts (such as {some(misfits)}): delete that import and do it again`
	end
	return text
end

-- "right" or what is wrong with the colour of this cube. Nothing comes back when Studio does not let a script look.
local function judge(sample: Sample): string?
	local ok, mesh = pcall(function()
		return AssetService:CreateEditableMeshAsync(Content.fromUri(sample.part.MeshId))
	end)
	if not ok or not mesh then
		return nil
	end
	local ids = mesh:GetColors()
	local color = if ids[1] then mesh:GetColor(ids[1]) else nil
	mesh:Destroy()
	if not color or math.min(color.R, color.G, color.B) > 0.99 then
		return "missing"
	end
	local wanted = sample.paint
	local lighter = (color.R + color.G + color.B - wanted.R - wanted.G - wanted.B) / 3
	return if math.abs(lighter) < PAINT_TOLERANCE
		then "right"
		elseif lighter > 0 then "too pale"
		else "too dark"
end

--[[
	What became of the painted colours. The art files hold them as sRGB numbers, and nobody but Studio can say whether it
	takes them that way. Every file has cubes in a colour that the index knows, and inside Studio a script may look into
	the meshes of its owner. Nothing comes back when nothing was imported.
]]
function ArtLibrary.paint(self: ArtLibrary): string?
	if #self.samples == 0 then
		return nil
	end
	local files: { [string]: { string } } = { right = {}, missing = {}, ["too pale"] = {}, ["too dark"] = {} }
	local seen = 0
	for _, sample in self.samples do
		local verdict = judge(sample)
		if verdict then
			seen += 1
			table.insert(files[verdict], sample.root)
		end
	end
	if seen == 0 then
		return `Art: Studio did not let the game look at the painted colours. {PAINT_HELP}`
	end
	for _, fault in { "missing", "too pale", "too dark" } do
		local wrong = files[fault]
		if #wrong > 0 then
			table.sort(wrong)
			local where = if #wrong == seen then "" else ` in {table.concat(wrong, ", ")}`
			return `Art: the painted colours are {fault}{where}. {PAINT_HELP}`
		end
	end
	return "Art: the painted colours are right"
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
	if RunService:IsStudio() then
		task.spawn(function()
			local paint = library:paint()
			if paint then
				print(paint)
			end
		end)
	end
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
