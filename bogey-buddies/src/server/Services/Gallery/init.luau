--!strict
--[[
	The players' avatars. While a hole is played they stand together on the platform beside it, friends next to each other,
	and cannot walk. After the match everybody is in the clubhouse: the first three on the podium, two more on the small steps
	beside it, the others in front, and all may run around until the next match begins.

	The avatars are loaded here (Players.CharacterAutoLoads is off) and come back whenever something removes them. What
	they do (emotes, looking after the balls) is up to the clients, see src/client/Avatars.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Body = require(script.Body)
local Channel = require(script.Parent.Channel)
local Content = require(ReplicatedStorage.Shared.Content)
local Friends = require(script.Parent.Friends)
local Ground = require(script.Ground)
local Match = require(script.Parent.Match)
local Racers = require(script.Parent.Racers)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Spots = require(script.Spots)

type Racer = Racers.Racer

type Guest = {
	racer: Racer,
	player: Player,
	body: Body.Parts?, -- nil while it is loading
	loading: boolean,
	spot: CFrame?, -- where it belongs, in the world
	held: boolean,
}

local Gallery = {
	reacted = Signal.new(), -- (racer, kind)
}

local REACTIONS =
	{ confetti = true, horn = true, clap = true, wave = true, dance = true, aww = true } :: { [string]: boolean }
-- A few reactions in a row are fun. After that one every few seconds, so that nobody blows the horn all evening.
local CHEERS, CHEER_SECONDS = 4, 4
local CHECK_EVERY = 0.5
local RESPAWN = 1.5
local LONGEST_WAIT = 20 -- seconds between two tries to load an avatar
local LOST_DEEP, LOST_FAR = 12, 90 -- studs away from the clubhouse
local TITLES_PLAY, TITLES_CLUB = 40, 80 -- from how far names above heads can be read

local guests: { [Racer]: Guest } = {}
local cheers: { [Racer]: { left: number, time: number } } = {}
local platform = CFrame.new()
local width, depth = 16, 8
local ready = false -- a hole has a platform
local inside = false -- everybody is in the clubhouse

local club: Content.Hole? = nil -- nil when there is no file for it: then everybody stays on the platform
local spawns: { CFrame } = {}
local podium: { CFrame } = {}
local beside: { CFrame } = {} -- the small steps next to the winners
local floorY = 0
local nextSpawn = 0

-- Standing ----------------------------------------------------------------------------------------------------------------

local function stand(guest: Guest, spot: CFrame, held: boolean)
	guest.spot, guest.held = spot, held
	local body = guest.body
	if not body then
		return
	end
	body.humanoid.NameDisplayDistance = if held then TITLES_PLAY else TITLES_CLUB
	Body.stand(body, spot)
	if held then
		Body.hold(body, function()
			return guest.held and guest.body == body
		end)
	else
		Body.release(body)
	end
end

-- Everybody whose avatar is there gets a place on the platform. When somebody joins, the others make room.
local function lineUp()
	local present: { Racer } = {}
	for _, racer in Racers.list do
		local guest = guests[racer]
		if guest and guest.body then
			table.insert(present, racer)
		end
	end
	local places = Spots.gallery(width, depth, #present)
	for index, racer in Friends.order(present) do
		stand(guests[racer], platform * places[index], true)
	end
end

local function crowdSpot(): CFrame
	nextSpawn += 1
	local round = (nextSpawn - 1) // #spawns
	return spawns[(nextSpawn - 1) % #spawns + 1] * CFrame.new(1.5 * round, 0, 1.5 * round)
end

local function place(guest: Guest)
	if inside then
		stand(guest, guest.spot or crowdSpot(), false)
	elseif ready then
		lineUp()
	end
end

-- Loading -----------------------------------------------------------------------------------------------------------------

-- Tests let it fail.
function Gallery.load(player: Player)
	player:LoadCharacterAsync()
end

local load: (Guest) -> ()

local function arrived(guest: Guest, body: Body.Parts)
	guest.body = body
	Body.prepare(body)
	body.humanoid.Died:Once(function()
		task.wait(RESPAWN)
		if guest.body == body then
			guest.body = nil
			load(guest)
		end
	end)
	place(guest)
end

-- An avatar comes from the web, and that can fail. Playing works without one, so this just keeps trying.
function load(guest: Guest)
	if guest.loading then
		return
	end
	guest.loading = true
	task.spawn(function()
		local pause = 1
		while guests[guest.racer] == guest do
			local ok = pcall(Gallery.load, guest.player)
			local body = if ok then Body.of(guest.player.Character) else nil
			if guests[guest.racer] ~= guest then
				return
			elseif body then
				guest.loading = false
				arrived(guest, body)
				return
			end
			task.wait(pause)
			pause = math.min(pause * 2, LONGEST_WAIT)
		end
	end)
end

local function welcome(racer: Racer)
	local player = racer.player
	if player then
		local guest: Guest =
			{ racer = racer, player = player, body = nil, loading = false, spot = nil, held = false }
		guests[racer] = guest
		load(guest)
	end
end

local function isLost(guest: Guest, body: Body.Parts): boolean
	local at = body.root.Position
	if inside then
		local away = at - Content.CLUBHOUSE_ORIGIN
		return at.Y < floorY - LOST_DEEP or Vector2.new(away.X, away.Z).Magnitude > LOST_FAR
	elseif ready and guest.spot then
		local away = platform:PointToObjectSpace(at)
		return math.abs(away.X) > width / 2 or math.abs(away.Z) > depth / 2 or away.Y < 0 or away.Y > 12
	end
	return false
end

-- Whoever fell off comes back, and an avatar that disappeared is loaded again.
local function check()
	for _, guest in guests do
		local body = guest.body
		if body and body.humanoid.Health > 0 then
			if not body.root:IsDescendantOf(workspace) then
				guest.body = nil
				load(guest)
			elseif isLost(guest, body) then
				stand(guest, if inside then crowdSpot() else guest.spot :: CFrame, guest.held)
			end
		end
	end
end

-- The two places ----------------------------------------------------------------------------------------------------------

local function toGallery(doc: Content.Hole, origin: Vector3)
	local row = doc.gallery
	platform = CFrame.new(origin) * Ground.frame(row)
	width, depth = row[7], row[8]
	Ground.gallery(platform, width, depth)
	ready, inside = true, false
	for _, guest in guests do
		Racers.set(guest.racer, "Podium", 0)
	end
	lineUp()
end

local function toClubhouse(results: { Match.Result })
	for _, racer in Racers.list do
		Racers.set(racer, "Podium", 0)
	end
	-- The list is sorted. Whoever is tied stands on the next step; the screen tells their real places. The next two people get
	-- the small steps, so that five friends are together in every picture.
	local steps: { [Racer]: CFrame } = {}
	local small = 0
	for step, result in results do
		local racer = result.racer
		if step <= 3 then
			Racers.set(racer, "Podium", step)
			steps[racer] = podium[step]
		elseif guests[racer] and beside[small + 1] then
			small += 1
			steps[racer] = beside[small]
		end
	end
	if not club then
		return
	end
	inside = true
	nextSpawn = 0
	for _, racer in Racers.list do
		local guest = guests[racer]
		if guest then
			stand(guest, steps[racer] or crowdSpot(), false)
		end
	end
end

local function openClubhouse()
	local found, doc = pcall(Content.hole, "clubhouse")
	if not found or not doc.walk or not doc.spots then
		return
	end
	local origin = CFrame.new(Content.CLUBHOUSE_ORIGIN)
	for _, row in doc.spots.spawn do
		table.insert(spawns, origin * Ground.frame(row))
	end
	for _, row in doc.spots.podium do
		table.insert(podium, origin * Ground.frame(row))
	end
	for _, row in doc.spots.beside or {} do
		table.insert(beside, origin * Ground.frame(row))
	end
	floorY = spawns[1].Y
	Ground.clubhouse(doc.walk, Content.CLUBHOUSE_ORIGIN)
	club = doc
end

-- Reactions ---------------------------------------------------------------------------------------------------------------

local function react(player: Player, kind: unknown)
	local racer = Racers.of(player)
	if not racer or type(kind) ~= "string" or not REACTIONS[kind] then
		return
	end
	local time = os.clock()
	local cheer = cheers[racer] or { left = CHEERS, time = time }
	cheer.left = math.min(cheer.left + (time - cheer.time) / CHEER_SECONDS, CHEERS)
	cheer.time = time
	cheers[racer] = cheer
	if cheer.left >= 1 then
		cheer.left -= 1
		Racers.touch(racer)
		Channel.tellAll("React", { id = racer.id, kind = kind })
		Gallery.reacted:fire(racer, kind)
	end
end

function Gallery.init()
	openClubhouse()
	Racers.added:connect(welcome)
	Racers.removed:connect(function(racer: Racer)
		guests[racer] = nil
		cheers[racer] = nil
	end)
	Match.holeStarted:connect(function(_, hole)
		toGallery(Content.hole(hole.id), Content.origin(hole.serial % 2))
	end)
	Match.matchEnded:connect(toClubhouse)
	Channel.onAction("React", react)
end

function Gallery.start()
	while true do
		task.wait(CHECK_EVERY)
		check()
	end
end

return Gallery
