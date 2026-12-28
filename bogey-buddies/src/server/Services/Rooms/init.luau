--!strict
--[[
	Private rooms: a server of its own for friends, with a code of six digits to get in and a host who decides what is
	played. Roblox's own private servers get the same code and the same host.

	One of these services runs in every server. In an open game it creates rooms and sends people to them. In a private
	one it keeps the room in the list (Registry), looks after the host and carries out what the host wants. The host is
	whoever opened the room; while they are away it is the player who has been here longest.

	`HostId` other than 0 marks a private server. `RoomCode` follows a moment later, and stays "" while the list of
	rooms cannot be reached.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Channel = require(script.Parent.Channel)
local Content = require(ReplicatedStorage.Shared.Content)
local Friends = require(script.Parent.Friends)
local HouseRules = require(script.HouseRules)
local Match = require(script.Parent.Match)
local Modes = require(ReplicatedStorage.Shared.Modes)
local Racers = require(script.Parent.Racers)
local Registry = require(script.Registry)
local Trips = require(script.Parent.Friends.Trips)

local Rooms = {}

local RENEW_SECONDS = 5 * 60 -- well below the life of an entry
local RECONNECT_SECONDS = 30 -- without a code
local HOST_WAIT = 30 -- guests may load faster than the host
local GUESSES, GUESS_SECONDS = 5, 60
local OPEN_PAUSE = 10
local LAST_CALL = 20 -- seconds for somebody who was sent away to be gone
local PODIUM_LOOK = 7 -- the results stay this long even if the host has chosen what comes next
local LAUNCH_TRIES = 10 -- launch data may arrive some seconds after the player

local NO_ANSWER = "The rooms do not answer right now. Try again in a moment."
local NO_ROOM = "No room has this code. Check the numbers with your friend."
local ONLY_HOST = "Only the host of the room can do that."
local CLOSED = "This room is closed for you. Come back to an open game!"

type Choice = { course: string, mode: string }

local match = ReplicatedStorage.Match

-- This room. nil in an open game.
local room: Registry.Room? = nil
local code: string? = nil
local host = 0
local startedAt = 0
local creatorSeen = false
local removed: { [number]: boolean } = {} -- people the host sent away
local nextChoice: Choice? = nil

local function toast(player: Player, text: string, icon: string, tone: string?)
	Channel.tell(player, "Toast", { text = text, icon = icon, tone = tone or "info" })
end

-- In Studio there are no private servers. The attribute PrivateRoom of the Workspace pretends to be in one.
local function kindOfServer(): "open" | "reserved" | "vip"
	if RunService:IsStudio() then
		return if workspace:GetAttribute("PrivateRoom") then "reserved" else "open"
	elseif game.PrivateServerId == "" then
		return "open"
	end
	return if game.PrivateServerOwnerId ~= 0 then "vip" else "reserved"
end

function Rooms.isPrivate(): boolean
	return room ~= nil
end

-- "482735" as people read it aloud.
local function readable(digits: string): string
	return `{string.sub(digits, 1, 3)} {string.sub(digits, 4)}`
end

-- What our own server wrote when it sent the player here. Empty for everybody who came another way.
local function sentWith(player: Player): { [string]: any }
	local ok, joinData = pcall(player.GetJoinData, player)
	local data = if ok then joinData :: any else {}
	if data.SourceGameId ~= game.GameId or type(data.TeleportData) ~= "table" then
		return {}
	end
	return data.TeleportData
end

-- The host -----------------------------------------------------------------------

-- Not Players:GetPlayerByUserId: that still finds somebody who is just leaving.
local function present(userId: number): Player?
	for _, racer in Racers.list do
		if racer.player and racer.userId == userId and not removed[userId] then
			return racer.player
		end
	end
	return nil
end

local function setHost(userId: number)
	if userId == host then
		return
	end
	local before, now = present(host), present(userId)
	local first = host == 0
	host = userId
	match:SetAttribute("HostId", userId)
	if now and not first then
		toast(now, "You are the host now. You choose what we play!", "crown", "good")
		if before then
			toast(before, `{now.DisplayName} is the host again.`, "crown")
		end
	end
end

local function chooseHost()
	local here = room
	if not here then
		return
	end
	if present(here.host) then
		creatorSeen = true
		setHost(here.host)
	elseif here.host ~= 0 and not creatorSeen and os.clock() - startedAt < HOST_WAIT then
		setHost(here.host) -- on the way
	elseif not present(host) then
		for _, racer in Racers.list do
			if racer.player and present(racer.userId) then
				setHost(racer.userId)
				return
			end
		end
	end
end

-- The room of this server ----------------------------------------------------------

local function tellCode(player: Player)
	if Friends.awaken(player) and code then
		toast(player, `Your room is open! The code is {readable(code)}.`, "key", "good")
	end
end

local function setCode(digits: string)
	code = digits
	match:SetAttribute("RoomCode", digits)
	for _, player in Players:GetPlayers() do
		task.spawn(Registry.enter, player.UserId, digits)
		if player.UserId == host then
			task.spawn(tellCode, player)
		end
	end
end

-- Finds the entry of this server in the list, or makes a new one. Returns whether there is a code now.
local function connectRoom(here: Registry.Room): boolean
	if RunService:IsStudio() then
		setCode(Registry.newCode())
		return true
	end
	local digits, answered = Registry.codeOf(here.id)
	if not answered then
		return false
	elseif digits then
		local entry = Registry.read(digits)
		if entry and entry.id == here.id then
			if here.host == 0 then
				HouseRules.change(Registry.favourites(entry.host))
			end
			here.host = entry.host
			chooseHost()
			setCode(digits)
			return true
		end
	end
	if here.host == 0 then
		here.host = host -- nobody knows any more who opened it
	end
	local new = Registry.create(here)
	if new then
		setCode(new)
	end
	return new ~= nil
end

local function renew(here: Registry.Room, digits: string)
	if RunService:IsStudio() then
		return
	end
	if Registry.renew(digits, here) == "lost" then
		local new = Registry.create(here)
		if new then
			setCode(new)
		end
		return
	end
	for _, player in Players:GetPlayers() do
		Registry.enter(player.UserId, digits)
	end
end

-- Somebody the host does not want here goes on in an open game. Whoever does not go, or comes back, is put out.
local function sendAway(player: Player)
	local before = removed[player.UserId]
	removed[player.UserId] = true
	if before or RunService:IsStudio() then
		player:Kick(CLOSED)
		return
	end
	task.delay(LAST_CALL, function()
		if player.Parent == Players then
			player:Kick(CLOSED)
		end
	end)
	Trips.start(player, {
		first = { public = true },
		find = function()
			return { public = true }, nil
		end,
		going = "This room is closed for you now. Off to an open game!",
		full = "One moment, we are looking for an open game.",
		stillFull = "One moment, we are looking for an open game.",
		fixed = true,
		stuck = function()
			player:Kick(CLOSED)
		end,
	})
end

local function welcomeToRoom(player: Player, here: Registry.Room)
	if removed[player.UserId] then
		sendAway(player)
		return
	end
	-- Our own servers send along who opened the room, so the first guest does not have to wait for the list.
	local sent = sentWith(player)
	if here.host == 0 and type(sent.host) == "number" then
		here.host = sent.host
		HouseRules.change(sent.house)
		if type(sent.next) == "table" and Match.phase() == "Loading" then
			Match.chosen = sent.next
		end
	end
	chooseHost()
	if code then
		if player.UserId == host then
			task.spawn(tellCode, player)
		end
		Registry.enter(player.UserId, code)
	end
end

-- Going to a room ------------------------------------------------------------------

type Guesses = { count: number, since: number }
local guesses: { [number]: Guesses } = {} -- by user id, so that leaving does not help

local function mayGuess(player: Player): boolean
	local record = guesses[player.UserId]
	if record and os.clock() - record.since >= GUESS_SECONDS then
		guesses[player.UserId] = nil
		return true
	end
	return record == nil or record.count < GUESSES
end

local function noteGuess(player: Player, count: number)
	local record = guesses[player.UserId] or { count = 0, since = os.clock() }
	record.count += count
	guesses[player.UserId] = record
end

local function travel(
	player: Player,
	digits: string,
	target: Registry.Room,
	data: { [string]: any }?,
	going: string
)
	local first = Registry.destination(target)
	Trips.start(player, {
		first = first,
		find = function()
			return first, nil
		end,
		going = going,
		full = "The room is full. We will try again when someone leaves.",
		stillFull = "The room is still full. Try again a little later!",
		data = data or { room = digits, host = target.host },
	})
end

local function enter(player: Player, digits: string): (boolean, string?)
	if digits == code then
		return false, "You are in this room already!"
	elseif not mayGuess(player) then
		return false, "That was a lot of tries. Wait a minute, then try again."
	end
	-- Counted before the answer is here, because many questions at the same moment are many guesses.
	noteGuess(player, 1)
	local target, answered = Registry.read(digits)
	if target or not answered then
		noteGuess(player, -1)
	end
	if not answered then
		return false, NO_ANSWER
	elseif not target then
		return false, NO_ROOM
	end
	travel(player, digits, target, nil, "Off to the room!")
	return true, nil
end

-- Friends and party members in this server are asked whether they want to come along.
local function askAlong(player: Player, digits: string)
	for _, other in Players:GetPlayers() do
		local close = Friends.together(player, other)
			or (player.PartyId ~= "" and other.PartyId == player.PartyId)
		if other ~= player and close then
			Channel.tell(
				other,
				"RoomInvite",
				{ code = digits, name = player.DisplayName, userId = player.UserId }
			)
		end
	end
end

local function isChoice(course: unknown, mode: unknown): boolean
	if type(course) ~= "string" or type(mode) ~= "string" or not Modes[mode] then
		return false
	end
	for _, known in Content.courses() do
		if known.id == course then
			return true
		end
	end
	return false
end

local opened: { [Player]: number } = {}

local function open(player: Player, wish: unknown): (boolean, string?)
	if RunService:IsStudio() then
		return false, Trips.STUDIO
	elseif room and player.UserId == host then
		return false, "This is your room already. Share the code!"
	elseif os.clock() - (opened[player] or -OPEN_PAUSE) < OPEN_PAUSE then
		return false, "One moment, your room is on its way."
	end
	opened[player] = os.clock()
	local digits, new = Registry.open(player.UserId)
	if not digits then
		opened[player] = nil
		return false, NO_ANSWER
	end
	local start = if type(wish) == "table" then wish :: any else {}
	travel(player, digits, new, {
		room = digits,
		host = player.UserId,
		house = Registry.favourites(player.UserId),
		next = if isChoice(start.course, start.mode)
			then { course = start.course, mode = start.mode }
			else nil,
	}, "Your room is ready. Off we go!")
	askAlong(player, digits)
	return true, nil
end

--[[
	An invite into a room carries "room=482735". Roblox may keep that text for later teleports, therefore it counts
	only for somebody who comes straight from outside, and never inside a private server.
]]
local function arrive(player: Player)
	local sent = sentWith(player)
	if type(sent.room) == "string" then
		Friends.awaken(player)
		toast(player, "We could not get into the room. Try the code again!", "key")
		return
	end
	for attempt = 1, LAUNCH_TRIES do
		local ok, joinData = pcall(player.GetJoinData, player)
		local data = if ok then joinData :: any else {}
		if data.SourceGameId == game.GameId then
			return
		end
		local digits = type(data.LaunchData) == "string"
			and string.match(data.LaunchData, "^room=(%d%d%d%d%d%d)$")
		if digits then
			local done, reason = enter(player, digits)
			if not done then
				local closed = reason == NO_ROOM
				toast(
					player,
					if closed then "That room is closed now. Have fun here!" else reason :: string,
					"key"
				)
			end
			return
		end
		local wanted = if player.FollowUserId ~= 0 then player.FollowUserId else data.ReferredByPlayerId
		if type(wanted) == "number" and wanted ~= 0 and attempt > 1 then
			Friends.catchUp(player, wanted)
			return
		end
		task.wait(1)
		if player.Parent ~= Players then
			return
		end
	end
end

-- What the host wants ----------------------------------------------------------------

local function remember()
	local here = room
	if here and host == here.host and not RunService:IsStudio() then
		Registry.remember(host, HouseRules.all())
	end
end

local rememberSoon: thread? = nil

local function changeHouse(player: Player, wishes: unknown): (boolean, string?)
	local here = room
	if not here or player.UserId ~= host then
		return false, ONLY_HOST
	elseif not HouseRules.change(wishes) then
		return false, "That setting does not exist."
	end
	if rememberSoon then
		task.cancel(rememberSoon)
	end
	-- Several changes in a row are written once.
	rememberSoon = task.delay(2, function()
		rememberSoon = nil
		remember()
		local closed = not HouseRules.all().friends
		if closed ~= here.closed and code then
			here.closed = closed
			renew(here, code)
		end
	end)
	return true, nil
end

local function showNext(choice: Choice?)
	nextChoice = choice
	match:SetAttribute("NextCourse", if choice then choice.course else "")
	match:SetAttribute("NextMode", if choice then choice.mode else "")
end

local commands: { [string]: (Player, any, any) -> (boolean, string?) } = {
	Next = function(_, course, mode)
		if not isChoice(course, mode) then
			return false, "Pick a course and a mode."
		end
		local choice = { course = course, mode = mode }
		if Match.phase() ~= "Podium" then
			showNext(choice)
		elseif match:GetAttribute("NextHoleId") ~= "" then
			return false, "The next course is about to start."
		else
			showNext(nil)
			Match.chosen = choice
		end
		return true, nil
	end,
	SkipHole = function()
		if Match.phase() ~= "Play" then
			return false, "The next hole is about to start."
		end
		Match.cut = "Hole"
		return true, nil
	end,
	EndMatch = function()
		if Match.phase() ~= "Play" and Match.phase() ~= "HoleResult" then
			return false, "This match is over already."
		end
		Match.cut = "Match"
		return true, nil
	end,
	Kick = function(player, userId)
		local other = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
		if not other or other == player then
			return false, "This player is not here any more."
		end
		sendAway(other)
		return true, nil
	end,
}

-- --------------------------------------------------------------------------------------

function Rooms.init()
	local kind = kindOfServer()
	match:SetAttribute("RoomCode", "")
	match:SetAttribute("HostId", 0)
	if kind ~= "open" then
		startedAt = os.clock()
		room = {
			id = game.PrivateServerId,
			vip = kind == "vip",
			host = game.PrivateServerOwnerId,
			closed = false,
		}
		HouseRules.reset()
		showNext(nil)
	end

	Racers.added:connect(function(racer: Racers.Racer)
		local player = racer.player
		if player and room then
			welcomeToRoom(player, room)
		elseif player and not RunService:IsStudio() then
			arrive(player)
		end
	end)
	Racers.removed:connect(function(racer: Racers.Racer)
		if racer.player then
			opened[racer.player] = nil
			chooseHost()
			if code then
				Registry.leave(racer.userId, code)
			end
		end
	end)
	Match.matchEnded:connect(function()
		task.wait(PODIUM_LOOK)
		-- When everybody has voted already, the choice of the host waits for the next podium.
		if nextChoice and Match.phase() == "Podium" and match:GetAttribute("NextHoleId") == "" then
			Match.chosen = nextChoice
			showNext(nil)
		end
	end)

	Channel.onRequest("CreateRoom", open)
	Channel.onRequest("JoinRoom", function(player, wish: unknown)
		local digits = if type(wish) == "string" and #wish < 20 then string.gsub(wish, "[%s%-]", "") else ""
		if not string.match(digits, "^%d%d%d%d%d%d$") then
			return false, "A room code has 6 digits."
		elseif RunService:IsStudio() then
			return false, Trips.STUDIO
		end
		return enter(player, digits)
	end)
	Channel.onRequest("LeaveRoom", function(player)
		if RunService:IsStudio() then
			return false, Trips.STUDIO
		elseif not room then
			return false, "You are in an open game already."
		end
		Trips.start(player, {
			first = { public = true },
			find = function()
				return { public = true }, nil
			end,
			going = "Off to an open game!",
			full = "One moment, we are looking for an open game.",
			stillFull = "No open game has room right now. Try again a little later!",
		})
		return true, nil
	end)
	Channel.onRequest("House", changeHouse)
	Channel.onRequest("Host", function(player, command: unknown, ...)
		local run = type(command) == "string" and commands[command]
		if not room or player.UserId ~= host then
			return false, ONLY_HOST
		elseif not run then
			return false, "Unknown command"
		end
		return run(player, ...)
	end)
end

function Rooms.start()
	local here = room
	if not here then
		return
	end
	task.delay(HOST_WAIT + 1, chooseHost)
	while Racers.people() == 0 do
		task.wait(0.1) -- a room without anybody needs no code
	end
	if here.vip and not RunService:IsStudio() then
		HouseRules.change(Registry.favourites(here.host))
	end
	while not connectRoom(here) do
		task.wait(RECONNECT_SECONDS)
	end
	while true do
		task.wait(RENEW_SECONDS)
		if Players:GetPlayers()[1] then
			renew(here, code :: string)
		end
	end
end

return Rooms
