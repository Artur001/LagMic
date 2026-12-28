--!strict
--[[
	Receives what clients send. Services register for the actions and requests they handle:

		Channel.onAction("Vote", function(player, card) ... end)
		Channel.onRequest("Buy", function(player, item) return true, "bought" end)

	Clients can send anything at any speed, so every call is rate limited here, and handlers must
	check the type and value of every argument themselves.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Channel = {}

type Budget = { left: number, time: number }

-- Short bursts are fine (button mashing), a constant flood is not.
local BURST, PER_SECOND = 25, 8
local budgets: { [Player]: Budget } = {}

local actions: { [string]: (Player, ...any) -> () } = {}
local requests: { [string]: (Player, ...any) -> (boolean, any) } = {}

local function allowed(player: Player): boolean
	local now = os.clock()
	local budget = budgets[player]
	if not budget then
		budget = { left = BURST, time = now }
		budgets[player] = budget
	end
	budget.left = math.min(budget.left + (now - budget.time) * PER_SECOND, BURST)
	budget.time = now
	if budget.left < 1 then
		return false
	end
	budget.left -= 1
	return true
end

function Channel.onAction(name: string, handler: (Player, ...any) -> ())
	assert(not actions[name], `two handlers for the action {name}`)
	actions[name] = handler
end

-- The handler returns true and a result, or false and a short reason the player can read.
function Channel.onRequest(name: string, handler: (Player, ...any) -> (boolean, any))
	assert(not requests[name], `two handlers for the request {name}`)
	requests[name] = handler
end

function Channel.tell(player: Player, name: string, payload: any)
	Remotes.Notify:FireClient(player, name, payload)
end

function Channel.tellAll(name: string, payload: any)
	Remotes.Notify:FireAllClients(name, payload)
end

function Channel.start()
	Players.PlayerRemoving:Connect(function(player)
		budgets[player] = nil
	end)
	Remotes.Action.OnServerEvent:Connect(function(player: Player, name: unknown, ...: any)
		local handler = type(name) == "string" and actions[name]
		if handler and allowed(player) then
			handler(player, ...)
		end
	end)
	Remotes.Request.OnServerInvoke = function(player: Player, name: unknown, ...: any): (boolean, any)
		local handler = type(name) == "string" and requests[name]
		if not handler then
			return false, "Unknown request"
		elseif not allowed(player) then
			return false, "Slow down a little"
		end
		local results = table.pack(pcall(handler, player, ...))
		if not results[1] then
			warn(`[Channel] request {name} failed: {results[2]}`)
			return false, "Something went wrong"
		end
		return results[2] == true, results[3]
	end
end

return Channel
