--!strict
--[[
	Fetches meshes and pictures before anybody looks at them. Whatever is missing when it is needed appears one piece after
	the other, and that looks broken.

	Some never come: Roblox hands out an upload only after it has been checked, and it refuses a few. These are taken out of
	the library, so that everything built from then on shows its simple version instead of nothing at all.
]]

local ContentProvider = game:GetService("ContentProvider")

local ArtLibrary = require(script.Parent.World.ArtLibrary)

local Preload = {}

local SIDES = { "up", "dn", "ft", "bk", "lf", "rt" }
local THINGS = "collect" -- the art file with the balls, hats and toys
-- Pictures of the interface and the effects: some are seen in the first second, others can follow.
local SOON, LATER = { "^icons", "^sprite_", "^pattern_", "^beam_" }, { "^emblem_", "^cover_" }

-- One spelling for all the ways in which an uploaded file can be written.
local function plain(content: string): string
	return string.match(content, "^rbxassetid://(%d+)") or string.match(content, "[?&]id=(%d+)") or content
end

-- Something that PreloadAsync understands, for every one of these pictures that was imported.
local function pictures(library: ArtLibrary.ArtLibrary, names: { string }): { Instance }
	local list = {}
	for _, name in names do
		local image = library:image(name)
		if image then
			local label = Instance.new("ImageLabel")
			label.Image = image
			table.insert(list, label)
		end
	end
	return list
end

local function called(library: ArtLibrary.ArtLibrary, patterns: { string }): { string }
	local names = {}
	for name in library.index.images do
		for _, pattern in patterns do
			if string.find(name, pattern) then
				table.insert(names, name)
			end
		end
	end
	table.sort(names)
	return names
end

-- Every mesh once, however often the model uses it.
local function meshes(model: Instance): { Instance }
	local list, known = {}, {}
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") and part.MeshId ~= "" and not known[part.MeshId] then
			known[part.MeshId] = true
			table.insert(list, part)
		end
	end
	return list
end

-- Waits until all of it is there or refused. Returns true when nothing was refused, `progress` hears about it from 0 to 1.
local function fetch(
	library: ArtLibrary.ArtLibrary,
	list: { Instance },
	progress: ((share: number) -> ())?
): (boolean, (content: string) -> boolean)
	local arrived = 0
	local refused: { [string]: boolean } = {}
	if #list > 0 then
		ContentProvider:PreloadAsync(list, function(content: string, status: Enum.AssetFetchStatus)
			arrived += 1
			if status == Enum.AssetFetchStatus.Failure then
				refused[plain(content)] = true
			end
			if progress then
				progress(math.min(arrived / #list, 1))
			end
		end)
	end
	local function isRefused(content: string): boolean
		return refused[plain(content)] == true
	end
	if next(refused) == nil then
		return true, isRefused
	end
	library:withdraw(isRefused)
	return false, isRefused
end

-- What the game needs on every hole: the pictures of the interface, and the balls. Nobody can play with a ball that is not
-- there.
function Preload.basics(library: ArtLibrary.ArtLibrary)
	local list = pictures(library, called(library, SOON))
	table.move(library:sources(THINGS), 1, 1000, #list + 1, list :: any)
	fetch(library, list)
end

-- Pictures that are seen after a few minutes.
function Preload.rest(library: ArtLibrary.ArtLibrary)
	fetch(library, pictures(library, called(library, LATER)))
end

-- What a hole needs, and the sky of its course. Returns false when some of its meshes cannot be had: then it has to be
-- built again, and does without them.
function Preload.hole(
	model: Instance,
	course: string,
	library: ArtLibrary.ArtLibrary,
	progress: ((share: number) -> ())?
): boolean
	local names = {}
	for index, side in SIDES do
		names[index] = `sky_{course}_{side}`
	end
	local list = pictures(library, names) -- the first ones are fetched first
	for _, mesh in meshes(model) do
		table.insert(list, mesh)
	end
	local complete, isRefused = fetch(library, list, progress)
	if not complete then
		for _, item in list do
			if item:IsA("MeshPart") and isRefused(item.MeshId) then
				return false
			end
		end
	end
	return true
end

return Preload
