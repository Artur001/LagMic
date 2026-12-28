--!strict
--[[
	Friends as this device knows them: who is here, who plays in another server, who is online; invites and friend
	requests through Roblox's own windows. Also asks when a friend opens a private room, and when a friend's game is full.

		Social.friends()          -- { { userId, name, state = "here" | "playing" | "online", player? } }, nearest first
		Social.isFriend(userId)   -- true, false, or nil as long as Roblox has not said it
		Social.changed:connect(f) -- a friendship, the list, canInvite or trip is different now
		Social.invite(userId?)    -- opens the invite window, for one friend or to choose
		Social.addFriend(player)

	Roblox shows only friends whose privacy settings allow it, so an incomplete list is normal. When a call fails the last
	list stays. The parts of Roblox used here differ between devices; whatever is missing answers "no" instead of failing.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local StarterGui = game:GetService("StarterGui")
local UserService = game:GetService("UserService")

local Kit = require(script.Parent.Parent.UI.Kit)
local Signal = require(ReplicatedStorage.Shared.Signal)
local State = require(script.Parent.State)
local Toasts = require(script.Parent.Toasts)
local others = require(script.Parent.Parent.UI.Others)

-- In this server, in another one of this game, somewhere on Roblox.
export type Place = "here" | "playing" | "online"

export type Friend = {
	userId: number,
	name: string,
	state: Place,
	player: Player?, -- when here
}

local Social = {
	changed = Signal.new(),
	-- What the player is waiting for, for example "Ben's game is full. ...". nil when not waiting.
	trip = nil :: string?,
}

local me = Players.LocalPlayer

local REFRESH_SECONDS = 45 -- while somebody looks at the list, see Social.friends
local SHORTEST_PAUSE = 10 -- Roblox keeps its own answers for a while, asking more often gains nothing
local LOOKED_SECONDS = 20
local ONLINE_LIMIT = 100
local RETRY_SECONDS, LONGEST_RETRY = 5, 60 -- until the question who here is a friend is asked again after it failed
local CORE_TRIES = 10 -- the core scripts register their functions a little late

local list: { Friend } = {}
local names: { [number]: string } = {}
local here: { [number]: Player } = {}
local asked: { [number]: boolean } = {} -- people in this server about whom Roblox has answered
local playing: { [number]: boolean } = {}
local online: { [number]: boolean } = {}
local mayInvite = false
local refreshedAt, lookedAt = -math.huge, -math.huge
local refreshing = false

-- The list ------------------------------------------------------------------------

local ORDER: { [Place]: number } = { here = 1, playing = 2, online = 3 }

local function rebuild()
	local fresh: { Friend } = {}
	local function add(userId: number, name: string?, state: Place, player: Player?)
		table.insert(fresh, { userId = userId, name = name or "Your friend", state = state, player = player })
	end
	for userId, player in here do
		add(userId, player.DisplayName, "here", player)
	end
	for userId in playing do
		if not here[userId] then
			add(userId, names[userId], "playing")
		end
	end
	for userId in online do
		if not here[userId] and not playing[userId] then
			add(userId, names[userId], "online")
		end
	end
	table.sort(fresh, function(a: Friend, b: Friend): boolean
		if a.state ~= b.state then
			return ORDER[a.state] < ORDER[b.state]
		elseif a.name ~= b.name then
			return string.lower(a.name) < string.lower(b.name)
		end
		return a.userId < b.userId
	end)
	local same = #fresh == #list
	for index, friend in fresh do
		local old = list[index]
		same = same
			and old.userId == friend.userId
			and old.state == friend.state
			and old.name == friend.name
			and old.player == friend.player
	end
	if not same then
		list = fresh
		Social.changed:fire()
	end
end

-- Whether Roblox has answered.
local function readHere(): boolean
	local people = Players:GetPlayers()
	local ok, found = pcall(me.GetFriendsInServerAsync, me)
	if ok then
		local news = false
		for _, player in people do
			news = news or not asked[player.UserId]
			asked[player.UserId] = true
		end
		local fresh: { [number]: Player } = {}
		for _, player in found :: { Player } do
			if player.Parent == Players then
				fresh[player.UserId] = player
			end
		end
		here = fresh
		if news then
			Social.changed:fire()
		end
	end
	return ok
end

local function readElsewhere()
	local ok, found = pcall(me.GetFriendsInUniverseAsync, me)
	if ok then
		local fresh = {}
		for _, entry in found do
			local userId = entry.User and entry.User.Id
			if type(userId) == "number" and userId ~= me.UserId then
				fresh[userId] = true
			end
		end
		playing = fresh
	end
	ok, found = pcall(me.GetFriendsOnlineAsync, me, ONLINE_LIMIT)
	if ok then
		local fresh = {}
		for _, entry in found do
			if type(entry.VisitorId) == "number" then
				fresh[entry.VisitorId] = true
				names[entry.VisitorId] = entry.DisplayName or entry.UserName
			end
		end
		online = fresh
	end

	local nameless = {}
	for userId in playing do
		if not names[userId] and not here[userId] then
			table.insert(nameless, userId)
		end
	end
	if #nameless > 0 then
		local known, infos = pcall(UserService.GetUserInfosByUserIdsAsync, UserService, nameless)
		for _, info in if known then infos else {} do
			names[info.Id] = info.DisplayName
		end
	end
end

local function askInvite(userId: number?): boolean
	local ok, can = pcall(function()
		if userId then
			return SocialService:CanSendGameInviteAsync(me, userId)
		end
		return SocialService:CanSendGameInviteAsync(me)
	end)
	return ok and can == true
end

-- Asks Roblox for everything again, unless it has just done so. May wait.
function Social.refresh()
	if refreshing or os.clock() - refreshedAt < SHORTEST_PAUSE then
		return
	end
	refreshing = true
	readHere()
	rebuild()
	readElsewhere()
	rebuild()
	local can = askInvite()
	refreshedAt = os.clock()
	refreshing = false
	if can ~= mayInvite then
		mayInvite = can
		Social.changed:fire()
	end
end

-- The list as far as it is known now. Reading it keeps it fresh: `changed` fires when there is news.
function Social.friends(): { Friend }
	lookedAt = os.clock()
	if os.clock() - refreshedAt > REFRESH_SECONDS then
		task.spawn(Social.refresh)
	end
	return list
end

-- Everybody who marks friends asks here, because only here the news of this evening arrives, too. nil: not known yet.
function Social.isFriend(userId: number): boolean?
	if here[userId] or playing[userId] or online[userId] then
		return true
	end
	return if asked[userId] then false else nil
end

local waiting = false
local function peopleChangedSoon()
	if waiting then
		return
	end
	waiting = true
	task.spawn(function()
		task.wait(1) -- a crowd at the start of a server becomes one question
		waiting = false
		local pause = RETRY_SECONDS
		while not readHere() do
			task.wait(pause)
			pause = math.min(pause * 2, LONGEST_RETRY)
			if waiting then
				return -- somebody else came, and the new question is on its way
			end
		end
		rebuild()
	end)
end

-- Invites and requests ------------------------------------------------------------------

-- Whether this player may invite at all (age, parental settings, device).
function Social.canInvite(): boolean
	return mayInvite
end

--[[
	Opens Roblox's invite window: for one friend, or to choose several. From a private room the invite leads right into it.
	May wait. Returns false, and tells the player, when it is not possible here.
]]
function Social.invite(userId: number?): boolean
	if not askInvite(userId) then
		Toasts.show(
			"Invites do not work here. Friends can join you from your Roblox profile!",
			"invite",
			"info"
		)
		return false
	end
	local options = Instance.new("ExperienceInviteOptions")
	options.PromptMessage = "Who should come and play with you?"
	if userId then
		options.InviteUser = userId
	end
	local room = State.get("RoomCode")
	if type(room) == "string" and room ~= "" then
		options.LaunchData = `room={room}`
	end
	return (pcall(SocialService.PromptGameInvite, SocialService, me, options))
end

-- Calls one of Roblox's core functions, again while it is not registered yet.
local function core(call: () -> any): (boolean, any)
	for attempt = 1, CORE_TRIES do
		local ok, result = pcall(call)
		if ok or attempt == CORE_TRIES then
			return ok, result
		end
		task.wait(1)
	end
	return false, nil
end

-- Opens Roblox's own question whether to send a friend request. May wait.
function Social.addFriend(player: Player): boolean
	if player == me or player.Parent ~= Players then
		return false
	end
	local ok, problem = pcall(function()
		StarterGui:SetCore("PromptSendFriendRequest", player)
	end)
	if not ok and string.find(tostring(problem), "registered") then
		ok = core(function(): any
			StarterGui:SetCore("PromptSendFriendRequest", player)
			return nil
		end)
	end
	if not ok then
		Toasts.show("Friend requests do not work here. Try it in the Roblox menu!", "add_friend", "info")
	end
	return ok
end

local function listenTo(event: string, areFriends: boolean)
	local ok, bindable = core(function(): any
		return StarterGui:GetCore(event)
	end)
	if ok and typeof(bindable) == "Instance" then
		bindable.Event:Connect(function(player: Player)
			here[player.UserId] = if areFriends then player else nil
			playing[player.UserId], online[player.UserId] = nil :: any, nil :: any
			asked[player.UserId] = true
			State.act("Friend", player.UserId, areFriends)
			rebuild()
			if areFriends then
				Toasts.show(`You and {player.DisplayName} are friends now!`, "friends", "good")
			end
		end)
	end
end

-- Private rooms and trips -----------------------------------------------------------------

local closeDialog: (() -> ())? = nil

-- A question must not take the club out of somebody's hand.
local function waitForCalm()
	local controls = others("Controls")
	local waited = 0
	while controls and controls.aiming and waited < 20 do
		waited += task.wait(0.2)
	end
end

local function close()
	local old = closeDialog
	closeDialog = nil
	if old then
		old()
	end
end

local function ask(options: any)
	waitForCalm()
	close()
	local mine: () -> ()
	options.onClose = function()
		if closeDialog == mine then
			closeDialog = nil
		end
	end
	mine = Kit.dialog(options)
	closeDialog = mine
end

local function askAlong(invite: any)
	if type(invite) ~= "table" or type(invite.code) ~= "string" or State.get("RoomCode") == invite.code then
		return
	end
	ask({
		title = "Play together?",
		icon = "room",
		text = `{invite.name} is opening a private room. Do you want to come along?`,
		choices = {
			{ text = "Stay here" },
			{
				text = "Come along",
				kind = "main",
				icon = "friends",
				onClick = function()
					local ok, problem = State.request("JoinRoom", invite.code)
					if not ok then
						Toasts.show(
							if type(problem) == "string" then problem else "That did not work, try again.",
							"room",
							"info"
						)
					end
				end,
			},
		},
	})
end

-- Stops waiting for a place in a full game.
function Social.cancelTrip()
	State.act("CancelTrip")
end

local function follow(news: any)
	if type(news) ~= "table" then
		return
	end
	local text = if type(news.text) == "string" then news.text else ""
	Social.trip = if news.state == "waiting" then text else nil
	Social.changed:fire()
	if news.state == "going" then
		Toasts.show(text, "play", "good")
	elseif news.state == "over" then
		close()
	elseif news.state == "waiting" then
		ask({
			title = "One moment!",
			icon = "friends",
			text = text,
			choices = {
				{ text = "Cancel", onClick = Social.cancelTrip },
				{ text = "Keep playing here", kind = "main" },
			},
		})
	end
end

-- -------------------------------------------------------------------------------------------

function Social.init()
	State.told:connect(function(name: string, payload: any)
		if name == "RoomInvite" then
			askAlong(payload)
		elseif name == "Trip" then
			follow(payload)
		end
	end)
	Players.PlayerAdded:Connect(peopleChangedSoon)
	Players.PlayerRemoving:Connect(function(player)
		asked[player.UserId] = nil
		if here[player.UserId] then
			here[player.UserId] = nil
			rebuild()
		end
	end)
	-- Roblox's own menu is where people accept friends and change who may invite them.
	GuiService.MenuClosed:Connect(peopleChangedSoon)
end

function Social.start()
	task.spawn(listenTo, "PlayerFriendedEvent", true)
	task.spawn(listenTo, "PlayerUnfriendedEvent", false)
	peopleChangedSoon() -- asks until there is an answer
	Social.refresh()
	while true do
		task.wait(REFRESH_SECONDS)
		if os.clock() - lookedAt < REFRESH_SECONDS + LOOKED_SECONDS then
			Social.refresh()
		end
	end
end

return Social
