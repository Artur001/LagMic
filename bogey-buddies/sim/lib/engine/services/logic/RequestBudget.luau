--!strict
--[[
	How many data store requests one server may still make.

	Every request type refills continuously at (base + perPlayer * players) per minute and can save up
	to three minutes' worth. A request over budget waits in one of four queues of 30 places, like the
	real service; a full queue drops it. Waiting is modelled by letting the balance go negative: each
	new request then has to wait until the refill has paid for everything in front of it.
]]

local RequestBudget = {}
RequestBudget.__index = RequestBudget

local QUEUE_PLACES = 30
local SAVED_MINUTES = 3
local STARTUP_BURST = 40

type Limit = { base: number, perPlayer: number }
type Fields = {
	limits: { [string]: Limit },
	balance: { [string]: number }, -- requests that may still be made; negative while some are waiting
	players: number,
	updated: number,
	queued: { [string]: number }, -- waiting requests in each queue
}
export type RequestBudget = typeof(setmetatable({} :: Fields, RequestBudget))

-- Requests per minute, from the "Server limits" table of the data store docs.
local DEFAULT_LIMITS: { [string]: Limit } = {
	StandardRead = { base = 60, perPlayer = 40 },
	StandardWrite = { base = 60, perPlayer = 40 },
	StandardList = { base = 5, perPlayer = 2 },
	StandardRemove = { base = 60, perPlayer = 40 },
	RemoveVersionAsync = { base = 5, perPlayer = 2 },
	OrderedRead = { base = 60, perPlayer = 40 },
	OrderedWrite = { base = 30, perPlayer = 5 },
	OrderedList = { base = 5, perPlayer = 2 },
	OrderedRemove = { base = 30, perPlayer = 5 },
}

-- Older names of the same budgets. Update requests need both a read and a write.
local OLD_NAMES: { [string]: { string } } = {
	GetAsync = { "StandardRead" },
	SetIncrementAsync = { "StandardWrite" },
	UpdateAsync = { "StandardRead", "StandardWrite" },
	GetSortedAsync = { "OrderedList" },
	SetIncrementSortedAsync = { "OrderedWrite" },
	OnUpdate = { "StandardRead" },
	ListAsync = { "StandardList" },
	GetVersionAsync = { "StandardRead" },
}

local QUEUE_OF_TYPE: { [string]: string? } = {
	StandardRead = "Get",
	StandardWrite = "Set",
	StandardRemove = "Set",
	OrderedRead = "Ordered get",
	OrderedList = "Ordered get",
	OrderedWrite = "Ordered set",
	OrderedRemove = "Ordered set",
}

function RequestBudget.new(now: number): RequestBudget
	local limits: { [string]: Limit }, balance: { [string]: number } = {}, {}
	for name, limit in DEFAULT_LIMITS do
		limits[name] = table.clone(limit)
		balance[name] = limit.base + limit.perPlayer + (if limit.base >= 30 then STARTUP_BURST else 0)
	end
	return setmetatable({
		limits = limits,
		balance = balance,
		players = 0,
		updated = now,
		queued = {},
	}, RequestBudget)
end

local function perMinute(self: RequestBudget, name: string): number
	local limit = self.limits[name]
	return limit.base + limit.perPlayer * self.players
end

function RequestBudget.refill(self: RequestBudget, now: number, players: number)
	local minutes = math.max(now - self.updated, 0) / 60
	self.updated = now
	self.players = players
	for name, balance in self.balance do
		local rate = perMinute(self, name)
		self.balance[name] = math.max(math.min(balance + rate * minutes, rate * SAVED_MINUTES), balance)
	end
end

function RequestBudget.setLimit(self: RequestBudget, name: string, base: number, perPlayer: number)
	for _, current in OLD_NAMES[name] or { name } do
		self.limits[current] = { base = base, perPlayer = perPlayer }
	end
end

function RequestBudget.available(self: RequestBudget, name: string): number
	local least = math.huge
	for _, current in OLD_NAMES[name] or { name } do
		least = math.min(least, self.balance[current])
	end
	return math.max(math.floor(least), 0)
end

--[[
	Pays for one request that needs every listed budget, `amount` of each when it reads several keys at once. Returns
	the seconds it has to wait in the queue (0 = go ahead) and the queue it waits in, or nil when the request is
	dropped. The caller says leave(queue) once the wait is over.
]]
function RequestBudget.request(self: RequestBudget, names: { string }, amount: number?): (number?, string?)
	local cost = amount or 1
	local wait: number, queue: string? = 0, nil
	for _, name in names do
		local missing = cost - self.balance[name]
		if missing > 0 then
			local rate = perMinute(self, name)
			local seconds = if rate > 0 then missing / rate * 60 else math.huge
			if seconds > wait then
				wait, queue = seconds, QUEUE_OF_TYPE[name]
			end
		end
	end
	if wait > 0 then
		if not queue or wait == math.huge or (self.queued[queue] or 0) >= QUEUE_PLACES then
			return nil, nil
		end
		self.queued[queue] = (self.queued[queue] or 0) + 1
	end
	for _, name in names do
		self.balance[name] -= cost
	end
	return wait, queue
end

function RequestBudget.leave(self: RequestBudget, queue: string)
	self.queued[queue] -= 1
end

return RequestBudget
