--!strict
--[[
	Fetches meshes and pictures before anybody looks at them. Whatever is missing when it is needed appears one piece after
	the other, and that looks broken.

	Some never come: Roblox hands out an upload only after it has been checked, and it refuses a few. These are taken out of
	the library, so that everything built from then on shows its simple version instead of nothing at all.
]]

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArtLibrary = require(script.Parent.World.ArtLibrary)
local Content = require(ReplicatedStorage.Shared.Content)

local Preload = {}

local SIDES = { "up", "dn", "ft", "bk", "lf", "rt" }
local THINGS = "collect" -- the art file with the balls, hats and toys
local FURNITURE = { "cup", "flag", "tee_marker" } -- on every hole
-- Pictures of the interface and the effects: some are seen in the first second, others can follow.
local SOON, LATER = { "^icons", "^sprite_", "^pattern_", "^beam_" }, { "^emblem_", "^cover_" }
local AGAIN = 1.5 -- seconds until something that was refused is asked for once more
local GLANCE = 0.25 -- seconds between two looks at what was refused so far

-- A hole or the clubhouse, whose things are on their way.
export type Site = {
	course: string, -- whose sky it has
	model: () -> Model, -- what stands there now
	isSeen: () -> boolean, -- whether somebody looks at it already
	-- Some things were refused and taken out of the library. `isBroken`: the model shows some of them, so it has to be built
	-- again. May take its time.
	renew: (isBroken: boolean) -> (),
}

type Answers = { refused: { [string]: boolean }, there: { [string]: boolean } }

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

-- The first pattern comes first.
local function called(library: ArtLibrary.ArtLibrary, patterns: { string }): { string }
	local names = {}
	for _, pattern in patterns do
		local some = {}
		for name in library.index.images do
			if string.find(name, pattern) then
				table.insert(some, name)
			end
		end
		table.sort(some)
		table.move(some, 1, #some, #names + 1, names)
	end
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

-- For the library, which asks about one file after the other.
local function among(set: { [string]: boolean }): (content: string) -> boolean
	return function(content)
		return set[plain(content)] == true
	end
end

-- Waits until Roblox has answered for all of these, and writes the answers down as they come in.
local function ask(list: { Instance }, answers: Answers, progress: ((share: number) -> ())?)
	if #list == 0 then
		return
	end
	local count = 0
	ContentProvider:PreloadAsync(list, function(content: string, status: Enum.AssetFetchStatus)
		count += 1
		local id = plain(content)
		if status == Enum.AssetFetchStatus.Success then
			answers.there[id], answers.refused[id] = true, nil
		elseif status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut then
			answers.refused[id] = true
		end
		if progress then
			progress(math.min(count / #list, 1))
		end
	end)
end

--[[
	Waits until all of it is there or refused. One bad moment of the connection must not cost anybody the art of a whole
	evening, so what was refused is asked for once more. But nobody should look at things that are not there: what is seen
	already (`isSeen`) is taken out as soon as it is refused, and comes back for later when the second answer has it.

	`progress` hears about it from 0 to 1. `taken` is called whenever something was taken out, and may take its time; twice
	as long as that nothing else happens, because people play meanwhile.
]]
local function fetch(
	library: ArtLibrary.ArtLibrary,
	list: { Instance },
	isSeen: () -> boolean,
	progress: ((share: number) -> ())?,
	taken: ((isRefused: (content: string) -> boolean) -> ())?
)
	local answers: Answers = { refused = {}, there = {} }
	local told: { [string]: boolean } = {}
	local pause = GLANCE
	local asking = task.spawn(function()
		ask(list, answers, progress)
		if next(answers.refused) ~= nil then
			task.wait(AGAIN)
			local rest = {}
			for _, item in list do
				if answers.refused[plain(idOf(item))] then
					table.insert(rest, item)
				end
			end
			ask(rest, answers)
		end
	end)
	repeat
		local glance = os.clock() + pause
		while coroutine.status(asking) ~= "dead" and os.clock() < glance do
			task.wait()
		end
		local isLast = coroutine.status(asking) == "dead"
		if isLast then
			library:giveBack(among(answers.there))
		end
		local isNew = false
		if isLast or isSeen() then
			for id in answers.refused do
				isNew = isNew or not told[id]
				told[id] = true
			end
		end
		if isNew then
			local isRefused = among(table.clone(answers.refused))
			library:withdraw(isRefused)
			if taken then
				local began = os.clock()
				taken(isRefused)
				pause = math.max(GLANCE, 2 * (os.clock() - began))
			end
		end
	until isLast
end

local function always(): boolean
	return true
end

local function never(): boolean
	return false
end

-- Asks once more for everything that was refused so far, and gives back what is there now.
function Preload.again(library: ArtLibrary.ArtLibrary)
	local list, names = library:withheld()
	local items: { Instance } = table.clone(list) :: any
	for _, picture in names do
		table.insert(items, asLabel(picture))
	end
	local answers: Answers = { refused = {}, there = {} }
	ask(items, answers)
	library:giveBack(among(answers.there))
end

-- What the game needs on every hole: the pictures of the interface, the effects and the materials, and the balls. Nobody can
-- play with a ball that is not there.
function Preload.basics(library: ArtLibrary.ArtLibrary)
	local materials = {}
	for look in library.index.looks do
		local picture = library:lookPicture(look)
		if picture then
			table.insert(materials, asLabel(picture))
		end
	end
	local waiting = 0
	local function get(list: { Instance }, isSeen: () -> boolean)
		waiting += 1
		fetch(library, list, isSeen)
		waiting -= 1
	end
	task.spawn(get, pictures(library, called(library, SOON)), always)
	task.spawn(get, library:sources(THINGS) :: any, always)
	task.spawn(get, materials, never) -- the first hole is built with them right now, and looks after that itself
	while waiting > 0 do
		task.wait()
	end
end

-- Pictures that are seen after a few minutes.
function Preload.rest(library: ArtLibrary.ArtLibrary)
	fetch(library, pictures(library, called(library, LATER)), always)
end

local function skyOf(course: string): { string }
	local names = {}
	for index, side in SIDES do
		names[index] = `sky_{course}_{side}`
	end
	return names
end

-- What a hole needs, and the sky of its course.
function Preload.hole(library: ArtLibrary.ArtLibrary, site: Site, progress: ((share: number) -> ())?)
	local list, own = pictures(library, skyOf(site.course)), contents(site.model()) -- the first ones are fetched first
	table.move(own, 1, #own, #list + 1, list)
	fetch(library, list, site.isSeen, progress, function(isRefused)
		for _, item in contents(site.model()) do
			if isRefused(idOf(item)) then
				site.renew(true)
				return
			end
		end
		site.renew(false)
	end)
end

--[[
	Holes that may be played soon, before anybody knows which: fetches their meshes while there is time, those of the lanes
	first. Then they are there when the hole is built, and what is refused is known.
]]
function Preload.ahead(library: ArtLibrary.ArtLibrary, ids: { string })
	local list: { Instance }, known: { [string]: boolean } = {}, {}
	local function add(pieces: { any }?)
		for _, piece in pieces or {} do
			local name = piece.mesh
			local source = if name and not known[name] then library:source(name) else nil
			if source then
				known[name] = true
				table.insert(list, source)
			end
		end
	end
	for _, id in ids do
		add(Content.hole(id).art.pieces)
		task.wait() -- the file of a hole is big
	end
	for _, name in FURNITURE do
		add(Content.prop(name).pieces)
	end
	for _, id in ids do
		local hole = Content.hole(id)
		for _, placement in hole.art.props or {} do
			if Content.hasProp(placement.prop) then
				add(Content.prop(placement.prop).pieces)
			end
		end
		for _, picture in pictures(library, skyOf(hole.course)) do
			table.insert(list, picture)
		end
		task.wait()
	end
	fetch(library, list, always)
end

return Preload
