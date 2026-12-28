--!strict
--[[
	Who is friends with whom in this server, and how to get to a friend who plays in another one.

	Roblox is asked once per pair of players and remembers its answer, so a friendship that begins during a match is
	reported by the clients: it counts as soon as both of them say so. `FriendsHere` on a racer's record is how many
	friends they have here. When Roblox does not answer, people count as strangers and everything else goes on.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local UserService = game:GetService("UserService")

local Channel = require(script.Parent.Channel)
local Racers = require(script.Parent.Racers)
local Registry = require(script.Parent.Rooms.Registry)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Trips = require(script.Trips)

type Racer = Racers.Racer

local Friends = {
	changed = Signal.new(), -- (playerA, playerB, areFriends)
}

local LOOKUPS, LOOKUP_PAUSE = 4, 3
local HELLO_WAIT = 60 -- seconds; no loading screen lasts longer

local known: { [string]: boolean } = {} -- by pair of user ids
local claims: { [string]: { [number]: boolean } } = {} -- who of a pair says that they are friends now
local asking: { [Player]: boolean } = {}
local greeted: { [Player]: boolean } = {}

local function pairOf(a: Player, b: Player): string
	return `{math.min(a.UserId, b.UserId)}:{math.max(a.UserId, b.UserId)}`
end

function Friends.together(a: Player, b: Player): boolean
	return a ~= b and known[pairOf(a, b)] == true
end

function Friends.friendsOf(player: Player): { Player }
	local found = {}
	for _, racer in Racers.list do
		if racer.player and Friends.together(player, racer.player) then
			table.insert(found, racer.player)
		end
	end
	return found
end

function Friends.friendsHere(player: Player): number
	return #Friends.friendsOf(player)
end

--[[
	The same racers, but friends stand next to each other: everybody is followed by their friends, then the friends of
	those. People without friends here and bots come last.
]]
function Friends.order(racers: { Racer }): { Racer }
	local ordered: { Racer }, placed = {}, {} :: { [Racer]: boolean }
	local function place(racer: Racer)
		if placed[racer] then
			return
		end
		placed[racer] = true
		table.insert(ordered, racer)
		for _, other in racers do
			if racer.player and other.player and Friends.together(racer.player, other.player) then
				place(other)
			end
		end
	end
	for _, racer in racers do
		if racer.player and Friends.friendsHere(racer.player) > 0 then
			place(racer)
		end
	end
	for _, racer in racers do
		place(racer)
	end
	return ordered
end

local function count(player: Player)
	local racer = Racers.of(player)
	if racer then
		Racers.set(racer, "FriendsHere", Friends.friendsHere(player))
	end
end

local function decide(a: Player, b: Player, areFriends: boolean)
	local pair = pairOf(a, b)
	if known[pair] ~= areFriends then
		known[pair] = areFriends
		count(a)
		count(b)
		Friends.changed:fire(a, b, areFriends)
	end
end

-- true or false, nil when Roblox does not answer.
local function ask(player: Player, userId: number): boolean?
	local ok, result = pcall(player.IsFriendsWithAsync, player, userId)
	return if ok then result == true else nil
end

local function lookUp(newcomer: Player, other: Player)
	-- Test players in Studio have negative ids that Roblox does not know.
	if newcomer.UserId <= 0 or other.UserId <= 0 then
		return
	end
	for attempt = 1, LOOKUPS do
		local answer = ask(newcomer, other.UserId)
		if newcomer.Parent ~= Players or other.Parent ~= Players then
			return
		elseif answer ~= nil then
			if known[pairOf(newcomer, other)] == nil then
				decide(newcomer, other, answer)
			end
			return
		end
		task.wait(LOOKUP_PAUSE * attempt)
	end
end

-- Hello -------------------------------------------------------------------------

-- The person somebody came to play with, when that person is here.
local function companionOf(player: Player): Player?
	local followed = Players:GetPlayerByUserId(player.FollowUserId)
	if followed and followed ~= player then
		return followed
	end
	if player.PartyId ~= "" then
		for _, other in Players:GetPlayers() do
			if other ~= player and other.PartyId == player.PartyId then
				return other
			end
		end
	end
	local ok, joinData = pcall(player.GetJoinData, player)
	local referrer = if ok then (joinData :: any).ReferredByPlayerId else nil
	local host = if type(referrer) == "number" then Players:GetPlayerByUserId(referrer) else nil
	return if host ~= player then host else nil
end

local function listOf(people: { Player }): string
	local names = {}
	for index, person in people do
		names[index] = person.DisplayName
	end
	if #names > 3 then
		return `{names[1]}, {names[2]} and {#names - 2} more`
	elseif #names > 1 then
		local last = table.remove(names) :: string
		return `{table.concat(names, ", ")} and {last}`
	end
	return names[1]
end

-- Waits until a newcomer sees the course instead of a loading screen. Returns false when they left.
function Friends.awaken(player: Player): boolean
	local waited = 0
	while player.Presence ~= Enum.PlayerPresence.Connected and waited < HELLO_WAIT do
		waited += task.wait(0.5)
	end
	task.wait(1)
	return player.Parent == Players
end

-- Tells friends that they have found each other.
local function greet(player: Player)
	if not Friends.awaken(player) then
		return
	end
	local people = Friends.friendsOf(player)
	if (ReplicatedStorage.Match:GetAttribute("HostId") or 0) ~= 0 then
		-- In a private room everybody came for each other.
		people = Players:GetPlayers()
		table.remove(people, table.find(people, player))
	else
		local companion = companionOf(player)
		if companion and not table.find(people, companion) then
			table.insert(people, 1, companion)
		end
	end
	if #people > 0 then
		Channel.tell(
			player,
			"Toast",
			{ text = `You are playing with {listOf(people)}!`, icon = "friends", tone = "good" }
		)
	end
	greeted[player] = true
	for _, other in people do
		if greeted[other] then -- the others learn it from their own greeting
			Channel.tell(
				other,
				"Toast",
				{ text = `{player.DisplayName} is here!`, icon = "friends", tone = "good" }
			)
		end
	end
end

local function welcome(racer: Racer)
	local player = racer.player
	if not player then
		return
	end
	count(player)
	local open = 0
	for _, other in Racers.list do
		if other.player and other.player ~= player then
			open += 1
			task.spawn(function()
				lookUp(player, other.player :: Player)
				open -= 1
			end)
		end
	end
	-- The usual answer takes a moment; when it takes longer the greeting does without it.
	local waited = 0
	while open > 0 and waited < 5 do
		waited += task.wait(0.1)
	end
	greet(player)
end

local function goodbye(racer: Racer)
	local player = racer.player
	if not player then
		return
	end
	asking[player], greeted[player] = nil, nil
	for _, other in Racers.list do
		if other.player then
			local pair = pairOf(player, other.player)
			known[pair] = nil
			claims[pair] = nil
			count(other.player)
		end
	end
end

-- To a friend --------------------------------------------------------------------

local function nameOf(userId: number): string
	local ok, infos = pcall(UserService.GetUserInfosByUserIdsAsync, UserService, { userId })
	local info = if ok then infos[1] else nil
	return if info then info.DisplayName else "Your friend"
end

-- The server where this user plays, or why we cannot go there.
local function find(userId: number, name: string): (Registry.Destination?, string?)
	local room, closed = Registry.roomOf(userId)
	if room and closed then
		return nil, `{name} is in a private room. Ask for the code!`
	elseif room then
		return Registry.destination(room), nil
	end
	local ok, here, _, placeId, server = pcall(function()
		return TeleportService:GetPlayerPlaceInstanceAsync(userId)
	end)
	if ok and here then
		return nil, `{name} is right here with you!`
	elseif not ok or placeId ~= game.PlaceId or server == "" then
		return nil, `{name} is not in the game right now. You can send an invite!`
	end
	return { server = server }, nil
end

-- Goes to the server of this user, who must be a friend. `quiet`: nobody pressed a button for it.
local function follow(player: Player, userId: number, quiet: boolean): (boolean, string?)
	local friends = ask(player, userId)
	if friends == nil then
		return false, "Roblox does not answer right now. Try again in a moment."
	elseif not friends then
		return false, "You can only visit friends. Send a friend request first!"
	end
	local name = nameOf(userId)
	local destination, problem = find(userId, name)
	if not destination then
		return false, problem
	end
	Trips.start(player, {
		first = destination,
		find = function()
			return find(userId, name)
		end,
		going = `Off to {name}'s game!`,
		full = `{name}'s game is full. We will try again when someone leaves.`,
		stillFull = `{name}'s game is still full. Try again a little later!`,
		quiet = quiet,
	})
	return true, nil
end

--[[
	Somebody pressed Join or took an invite, but Roblox put them into another server than their friend, for example
	because that one was full. Goes after the friend without a word if it does not work.
]]
function Friends.catchUp(player: Player, userId: number)
	if userId > 0 and userId ~= player.UserId and not Players:GetPlayerByUserId(userId) then
		follow(player, userId, true)
	end
end

local function isUserId(value: unknown): boolean
	return type(value) == "number" and value > 0 and value % 1 == 0 and value < 2 ^ 53
end

function Friends.init()
	Trips.init()
	Racers.added:connect(welcome)
	Racers.removed:connect(goodbye)

	Channel.onRequest("JoinFriend", function(player, userId: unknown)
		if not isUserId(userId) or userId == player.UserId then
			return false, "Pick one of your friends."
		elseif RunService:IsStudio() then
			return false, Trips.STUDIO
		elseif asking[player] then
			return false, "One moment, we are looking already."
		end
		local friend = Players:GetPlayerByUserId(userId :: number)
		if friend then
			return false, `{friend.DisplayName} is right here with you!`
		end
		asking[player] = true
		local ok, done, reason = pcall(follow, player, userId :: number, false)
		asking[player] = nil
		if not ok then
			error(done, 0)
		end
		return done, reason
	end)

	-- A friendship began or ended while both are here.
	Channel.onAction("Friend", function(player, userId: unknown, areFriends: unknown)
		local other = if isUserId(userId) then Players:GetPlayerByUserId(userId :: number) else nil
		if not other or other == player or type(areFriends) ~= "boolean" then
			return
		end
		local pair = pairOf(player, other)
		local said = claims[pair] or {}
		claims[pair] = said
		said[player.UserId] = areFriends
		if not areFriends then
			decide(player, other, false)
		elseif said[other.UserId] then
			decide(player, other, true)
		end
	end)
end

return Friends
