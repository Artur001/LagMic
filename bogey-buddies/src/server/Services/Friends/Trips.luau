--!strict
--[[
	Moves one player to another server of the game: to a friend, into a private room or back to an open game. A trip
	runs in the background and the player simply goes on playing until it works, so a trip that fails strands nobody.
	Roblox reports a failure in two ways, as an error of the call or later through TeleportInitFailed. The second one
	also opens Roblox's own grey window "Teleport Failed" in front of the player, so it must stay rare: every server
	without a free place says so in the list of servers, and whoever wants to go there waits here, for a minute at most,
	until that is over. The player can cancel it.

	The player hears about it through Notify "Trip": { state = "going" | "waiting" | "over", text }, and through a toast
	when it has to be given up.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Channel = require(script.Parent.Parent.Channel)
local Registry = require(script.Parent.Parent.Rooms.Registry)

type Destination = Registry.Destination

export type Plan = {
	-- Finds the way there, may wait. Asked again before every new try, because friends move on.
	find: () -> (Destination?, string?),
	first: Destination?, -- the answer of `find`, when it is known already
	going: string, -- what the player reads: on the way ...
	full: string, -- ... the server is full, we wait ...
	stillFull: string, -- ... and gave up waiting
	data: { [string]: any }?, -- for the server there
	quiet: boolean?, -- the player did not ask for it, so failing is not worth a word
	fixed: boolean?, -- the player cannot cancel it
	stuck: (() -> ())?, -- called when it did not work
}

type Trip = { plan: Plan, result: string? }

local Trips = {
	-- Teleports do nothing useful while the game runs inside Studio.
	STUDIO = "This works in the published game, not in Studio.",
}

local TRIES = 5
local WINDOWS = 2 -- so many tries that the player sees fail
local FULL_SECONDS = 60 -- how long we wait for a place in a full server
local FULL_PAUSE = 5 -- between two looks into the list
local BLIND_PAUSE = 25 -- before another try when the list does not know that the server is full
local FULL_RENEW = 60 -- a full server says so again after this time
local FLOODED_PAUSE = 15
local TRY_PAUSE = 3 -- between two tries of the same player, whatever they press
local SILENCE = 45 -- seconds until a trip without any news counts as failed
local FAILED = "The trip did not work this time. You can keep playing here."
local PROBLEMS: { [string]: string } = {
	GameEnded = "That game has just ended. You can keep playing here.",
	GameNotFound = "That game has just ended. You can keep playing here.",
	Unauthorized = "That game is private. Ask your friend for the room code.",
}
local RETRY: { [string]: boolean } = { Error = true, Failure = true, Flooded = true, IsTeleporting = true }

local trips: { [Player]: Trip } = {}
local lastTry: { [Player]: number } = {}

local function optionsFor(destination: Destination, data: { [string]: any }?): TeleportOptions
	local options = Instance.new("TeleportOptions")
	if destination.server then
		options.ServerInstanceId = destination.server
	elseif destination.room then
		options.ReservedServerId = destination.room
	elseif destination.vip then
		options.VipServerId = destination.vip
	else
		options.ForcePublicServer = true
	end
	if data then
		options:SetTeleportData(data)
	end
	return options
end

-- Tries once. Returns what went wrong and whether Roblox told the player. When it works the player leaves and nobody
-- reads the answer.
local function try(player: Player, trip: Trip, destination: Destination): (string, boolean)
	local pause = (lastTry[player] or -math.huge) + TRY_PAUSE - os.clock()
	if pause > 0 then
		task.wait(pause)
		if trips[player] ~= trip then
			return "Replaced", false
		end
	end
	lastTry[player] = os.clock()
	trip.result = nil
	local ok = pcall(function()
		TeleportService:TeleportAsync(game.PlaceId, { player }, optionsFor(destination, trip.plan.data))
	end)
	if not ok then
		return "Error", false
	end
	local waited = 0
	while not trip.result and waited < SILENCE and trips[player] == trip do
		waited += task.wait(0.25)
	end
	return trip.result or "Silence", trip.result ~= nil
end

local function travel(player: Player, trip: Trip)
	local plan = trip.plan
	local destination, problem = plan.first, nil :: string?
	local tries, windows, giveUpAt = 0, 0, nil :: number?
	local foundFull, listed = nil :: number?, false -- when a try ended at a full server, and whether the list knew since

	local function tell(state: string, text: string)
		Channel.tell(player, "Trip", { state = state, text = text })
	end

	tell("going", plan.going)
	while trips[player] == trip do
		if not destination then
			destination, problem = plan.find()
			if not destination then
				break
			end
		end
		local target = destination :: Destination
		local id = target.server or target.room or target.vip
		local result, window = "GameFull", false
		if id and Registry.isFull(id) then
			listed = true
		elseif listed or not foundFull or os.clock() - foundFull >= BLIND_PAUSE then
			result, window = try(player, trip, target)
			foundFull, listed = if result == "GameFull" then os.clock() else nil, false
		end
		destination = nil
		if trips[player] ~= trip then
			return
		elseif result == "GameFull" then
			problem = plan.stillFull
			if not giveUpAt then
				giveUpAt = os.clock() + FULL_SECONDS
				tell("waiting", plan.full)
			elseif os.clock() >= giveUpAt then
				break
			end
			task.wait(FULL_PAUSE)
		else
			problem = PROBLEMS[result] or FAILED
			tries += 1
			windows += if window then 1 else 0
			if not RETRY[result] or tries >= TRIES or windows >= WINDOWS then
				break
			end
			task.wait(if result == "Flooded" then FLOODED_PAUSE else 2 ^ (tries - 1))
		end
	end

	if trips[player] == trip then
		trips[player] = nil
		tell("over", "")
		if not plan.quiet then
			Channel.tell(player, "Toast", { text = problem or FAILED, icon = "friends", tone = "info" })
		end
		if plan.stuck then
			plan.stuck()
		end
	end
end

-- While this server has no free place, the list of servers says so.
local function watchPlaces()
	local id = if game.PrivateServerId ~= "" then game.PrivateServerId else game.JobId
	if id == "" or RunService:IsStudio() then
		return
	end
	local told: boolean?, at = nil, 0 -- nil: a private room keeps its id, it may have been full when its last server went down
	while true do
		local full = #Players:GetPlayers() >= Players.MaxPlayers
		if full ~= told or (full and os.clock() - at >= FULL_RENEW) then
			told, at = full, os.clock()
			Registry.tellFull(id, full)
		end
		task.wait(1)
	end
end

-- Replaces a trip that is already under way, but not one that the player has no say in.
function Trips.start(player: Player, plan: Plan)
	local under = trips[player]
	if RunService:IsStudio() or player.Parent ~= Players or (under and under.plan.fixed) then
		return
	end
	local trip: Trip = { plan = plan }
	trips[player] = trip
	task.spawn(travel, player, trip)
end

function Trips.under(player: Player): boolean
	return trips[player] ~= nil
end

function Trips.init()
	task.spawn(watchPlaces)
	TeleportService.TeleportInitFailed:Connect(function(player: Player, result: Enum.TeleportResult)
		local trip = trips[player]
		if trip then
			trip.result = result.Name
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		trips[player], lastTry[player] = nil, nil
	end)
	Channel.onAction("CancelTrip", function(player)
		local trip = trips[player]
		if trip and not trip.plan.fixed then
			trips[player] = nil
			Channel.tell(player, "Trip", { state = "over", text = "" })
		end
	end)
end

return Trips
