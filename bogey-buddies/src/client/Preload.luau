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
local AGAIN = 1.5 -- seconds until something that was refused is asked for once more

-- One spelling for all the ways in which an uploaded file can be written.
local function plain(content: string): string
	return string.match(content, "^rbxassetid://(%d+)") or string.match(content, "[?&]id=(%d+)") or content
end

-- Something that PreloadAsync understands, for a picture.
local function asLabel(picture: string): Instance
	local label = Instance.new("ImageLabel")
	label.Image = picture
	return label
end

local function idOf(item: Instance): string
	return if item:IsA("MeshPart") then item.MeshId else (item :: ImageLabel).Image
end

-- The same for every one of these pictures that was imported.
local function pictures(library: ArtLibrary.ArtLibrary, names: { string }): { Instance }
	local list = {}
	for _, name in names do
		local image = library:image(name)
		if image then
			table.insert(list, asLabel(image))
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

-- Every mesh and every picture of a material once, however often the model uses it. PreloadAsync does nothing for a
-- SurfaceAppearance, so its picture goes in as one for the screen.
local function contents(model: Instance): { Instance }
	local list, known = {}, {}
	for _, thing in model:GetDescendants() do
		if thing:IsA("MeshPart") and thing.MeshId ~= "" and not known[thing.MeshId] then
			known[thing.MeshId] = true
			table.insert(list, thing)
		elseif thing:IsA("SurfaceAppearance") then
			local picture = thing.ColorMapContent.Uri
			if picture and picture ~= "" and not known[picture] then
				known[picture] = true
				table.insert(list, asLabel(picture))
			end
		end
	end
	return list
end

-- Waits until Roblox has answered for all of these. Returns what it does not hand out, and what is there.
local function ask(
	list: { Instance },
	progress: ((share: number) -> ())?
): ({ [string]: boolean }, { [string]: boolean })
	local answers = 0
	local refused: { [string]: boolean }, there: { [string]: boolean } = {}, {}
	if #list > 0 then
		ContentProvider:PreloadAsync(list, function(content: string, status: Enum.AssetFetchStatus)
			answers += 1
			if status == Enum.AssetFetchStatus.Failure then
				refused[plain(content)] = true
			elseif status == Enum.AssetFetchStatus.Success then
				there[plain(content)] = true
			end
			if progress then
				progress(math.min(answers / #list, 1))
			end
		end)
	end
	return refused, there
end

-- Waits until all of it is there or refused. Returns true when nothing was refused, `progress` hears about it from 0 to 1.
local function fetch(
	library: ArtLibrary.ArtLibrary,
	list: { Instance },
	progress: ((share: number) -> ())?
): (boolean, (content: string) -> boolean)
	local refused = ask(list, progress)
	if next(refused) ~= nil then
		-- One bad moment of the connection must not cost anybody the art of a whole evening.
		task.wait(AGAIN)
		local rest = {}
		for _, item in list do
			if refused[plain(idOf(item))] then
				table.insert(rest, item)
			end
		end
		refused = ask(rest)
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

-- Asks once more for everything that was refused so far, and gives back what is there now.
function Preload.again(library: ArtLibrary.ArtLibrary)
	local list, names = library:withheld()
	local items: { Instance } = table.clone(list) :: any
	for _, picture in names do
		table.insert(items, asLabel(picture))
	end
	local _, there = ask(items)
	if next(there) ~= nil then
		library:giveBack(function(content)
			return there[plain(content)] == true
		end)
	end
end

-- What the game needs on every hole: the pictures of the interface and of the materials, and the balls. Nobody can play with
-- a ball that is not there.
function Preload.basics(library: ArtLibrary.ArtLibrary)
	local list = pictures(library, called(library, SOON))
	for look in library.index.looks do
		local picture = library:lookPicture(look)
		if picture then
			table.insert(list, asLabel(picture))
		end
	end
	table.move(library:sources(THINGS), 1, 1000, #list + 1, list :: any)
	fetch(library, list)
end

-- Pictures that are seen after a few minutes.
function Preload.rest(library: ArtLibrary.ArtLibrary)
	fetch(library, pictures(library, called(library, LATER)))
end

-- What a hole needs, and the sky of its course. Returns false when some of its meshes or materials cannot be had: then it has
-- to be built again, and does without them.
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
	local list, own = pictures(library, names), contents(model) -- the first ones are fetched first
	table.move(own, 1, #own, #list + 1, list)
	local complete, isRefused = fetch(library, list, progress)
	if not complete then
		for _, item in own do
			if isRefused(idOf(item)) then
				return false
			end
		end
	end
	return true
end

return Preload
