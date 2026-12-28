--!strict
--[[
	Leaderboards. The request `Board` takes one of these names:

		Wins, Aces, Coins                 of all time
		WinsWeek, AcesWeek, CoinsWeek     since Monday, midnight UTC
		Friends, course id                best rounds of the player and their friends on a course (default: the current one)

	and answers { rows = { { userId, name, value, place } }, me = { value, place }?, course }.

	Results are written one after the other as the budget of the data stores allows and are tried again until it works.
	What was read is kept for a minute, whoever asks.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserService = game:GetService("UserService")

local Shared = ReplicatedStorage.Shared
local Channel = require(script.Parent.Channel)
local Config = require(Shared.Config)
local Content = require(Shared.Content)
local Data = require(script.Parent.Data)
local Match = require(script.Parent.Match)
local Missions = require(Shared.Missions)
local Racers = require(script.Parent.Racers)
local Signal = require(Shared.Signal)

type Row = { userId: number, name: string, value: number, place: number }
type Answer = { rows: { Row }, me: { value: number, place: number? }?, course: string? }

local Boards = {
	closing = Signal.new(), -- the server shuts down: the last moment to add something
}

local ROWS = 50
local FRESH = 60 -- seconds a board is good for
local FRESH_FAILED = 15
local FRESH_FRIENDS = 300
local MOST_FRIENDS = 49 -- every friend costs one read of the budget
local READS, READS_PER_PLAYER = 300, 60 -- a minute; so somebody alone can look at the friends of all five courses
local LONGEST_PAUSE = 60 -- seconds between two attempts to write
local PAUSE = 0.2 -- between two results
local LAST_CHANCE = 20 -- seconds for writing when the server shuts down
local NOT_NOW = "The leaderboard is not available right now. Try again in a minute."

local KINDS = { Wins = true, Aces = true, Coins = true }
local RequestType = Enum.DataStoreRequestType

-- Mondays: 1 January 1970 was a Thursday.
local function week(): number
	return (Missions.today() + 3) // 7
end

local stores: { [string]: OrderedDataStore } = {}
local function storeOf(name: string): OrderedDataStore
	local store = stores[name]
	if not store then
		store = DataStoreService:GetOrderedDataStore(`{Config.LEADERBOARD_STORE}_{name}`)
		stores[name] = store
	end
	return store
end

local function affordable(kind: Enum.DataStoreRequestType, amount: number): boolean
	return DataStoreService:GetRequestBudgetForRequestType(kind) >= amount
end

-- Writing ----------------------------------------------------------------------------------------------------------

type Task = {
	store: string,
	userId: number,
	value: number,
	lowest: boolean, -- keep the lowest number instead of adding up
	busy: boolean,
}
local waiting: { [string]: Task } = {}

local function queue(store: string, userId: number, value: number, lowest: boolean)
	local key = `{store}/{userId}`
	local entry = waiting[key]
	if entry and not entry.busy then
		entry.value = if lowest then math.min(entry.value, value) else entry.value + value
		return
	end
	while waiting[key] do
		key ..= "+" -- the first one is on its way already
	end
	waiting[key] = { store = store, userId = userId, value = value, lowest = lowest, busy = false }
end

-- Adds to somebody's numbers. Private servers do not count.
function Boards.add(userId: number, kind: "Wins" | "Aces" | "Coins", amount: number)
	if amount >= 1 and game.PrivateServerId == "" then
		amount = math.floor(amount)
		queue(kind, userId, amount, false)
		queue(`{kind}_W{week()}`, userId, amount, false)
	end
end

-- A complete round on a course. Only friends see it, so private servers count, too.
function Boards.best(userId: number, course: string, strokes: number)
	queue(`Best_{course}`, userId, strokes, true)
end

local function write(key: string, entry: Task): boolean
	entry.busy = true
	local ok = pcall(function(): any
		local store = storeOf(entry.store)
		if entry.lowest then
			store:UpdateAsync(tostring(entry.userId), function(old: unknown): any
				return if type(old) == "number" and old <= entry.value then nil else entry.value
			end)
		else
			store:IncrementAsync(tostring(entry.userId), entry.value)
		end
		return nil
	end)
	entry.busy = false
	if ok then
		waiting[key] = nil
	end
	return ok
end

local function writeAll()
	local pause = 1
	while true do
		local failed = false
		for key, entry in table.clone(waiting) do
			if not affordable(RequestType.OrderedWrite, 1) or not affordable(RequestType.OrderedRead, 1) then
				break
			elseif waiting[key] == entry and not entry.busy then
				if not write(key, entry) then
					failed = true
					break
				end
				task.wait(PAUSE)
			end
		end
		pause = if failed then math.min(pause * 2, LONGEST_PAUSE) else 1
		task.wait(pause)
	end
end

local function finishWriting()
	if not Data.saves() then
		return
	end
	Boards.closing:fire()
	local open = 0
	for key, entry in table.clone(waiting) do
		open += 1
		task.spawn(function()
			local tries = 0
			while waiting[key] == entry and tries < 3 do
				tries += 1
				if entry.busy or not write(key, entry) then
					task.wait(2)
				end
			end
			open -= 1
		end)
	end
	local start = os.clock()
	while open > 0 and os.clock() - start < LAST_CHANCE do
		task.wait()
	end
end

-- Reading ----------------------------------------------------------------------------------------------------------

type Cached = { value: any, ok: boolean, time: number, busy: boolean }
local cache: { [string]: Cached } = {}

-- Runs `read` at most once per `fresh` seconds for a key. When it fails, the last good value is used if there is one.
local function cached(key: string, fresh: number, read: () -> any): (boolean, any)
	local entry = cache[key]
	if not entry then
		entry = { value = nil, ok = false, time = -math.huge, busy = false }
		cache[key] = entry
	end
	while entry.busy do
		task.wait()
	end
	local good = if entry.ok then fresh else FRESH_FAILED
	if os.clock() - entry.time >= good then
		entry.busy = true
		local ok, value = pcall(read)
		entry.busy = false
		entry.time = os.clock()
		entry.ok = ok
		if ok then
			entry.value = value
		end
	end
	return entry.value ~= nil, entry.value
end

local function forgetOld()
	for key, entry in cache do
		if not entry.busy and os.clock() - entry.time > 2 * FRESH_FRIENDS then
			cache[key] = nil
		end
	end
end

local names: { [number]: string } = {}

-- Fills in `name`. People we cannot find out about are called "Golfer" and asked for again next time.
local function addNames(rows: { Row })
	local unknown = {}
	for _, row in rows do
		local player = Players:GetPlayerByUserId(row.userId)
		if player then
			names[row.userId] = player.DisplayName
		elseif not names[row.userId] and row.userId > 0 then
			table.insert(unknown, row.userId)
		end
	end
	if #unknown > 0 then
		local ok, infos = pcall(function()
			return UserService:GetUserInfosByUserIdsAsync(unknown)
		end)
		for _, info in if ok then infos else {} do
			names[info.Id] = info.DisplayName
		end
	end
	for _, row in rows do
		row.name = names[row.userId] or "Golfer"
	end
end

-- The same value shares a place.
local function place(rows: { Row })
	for index, row in rows do
		local above = rows[index - 1]
		row.place = if above and above.value == row.value then above.place else index
	end
end

local function readTop(name: string): { Row }
	-- No look at the budget here: for OrderedList Roblox always answers 0. A list is kept for a minute, that is few enough.
	local rows: { Row } = {}
	for _, item in storeOf(name):GetSortedAsync(false, ROWS, 1):GetCurrentPage() do
		local userId = tonumber(item.key)
		if userId then
			table.insert(rows, { userId = userId, name = "", value = item.value, place = 0 })
		end
	end
	place(rows)
	addNames(rows)
	return rows
end

local function top(player: Player, name: string): (boolean, any)
	local ok, rows = cached(name, FRESH, function()
		return readTop(name)
	end)
	if not ok then
		return false, NOT_NOW
	end
	local answer: Answer = { rows = rows }
	for _, row in rows do
		if row.userId == player.UserId then
			answer.me = { value = row.value, place = row.place }
		end
	end
	if not answer.me then
		local found, value = cached(`{name}/{player.UserId}`, FRESH, function()
			assert(affordable(RequestType.OrderedRead, 1), "no budget")
			return storeOf(name):GetAsync(tostring(player.UserId)) or 0
		end)
		if found and value > 0 then
			answer.me = { value = value }
		end
	end
	return true, answer
end

-- Friends who have been in this game; the others have no result.
local function readFriends(player: Player): { number }
	local ids = player:GetFriendsWhoPlayedAsync() :: { number }
	return if #ids > MOST_FRIENDS then table.move(ids, 1, MOST_FRIENDS, 1, {}) else ids
end

local function friends(player: Player, wanted: unknown): (boolean, any)
	local course = Match.setup().course
	for _, known in Content.courses() do
		if known.id == wanted then
			course = known.id
		end
	end
	local ok, rows = cached(`Best_{course}/{player.UserId}`, FRESH, function()
		-- Without the list of friends there is still the own result to look at.
		local _, list = cached(`friends/{player.UserId}`, FRESH_FRIENDS, function()
			return readFriends(player)
		end)
		local keys = { tostring(player.UserId) }
		for _, userId in list or {} do
			table.insert(keys, tostring(userId))
		end
		assert(affordable(RequestType.OrderedRead, #keys), "no budget")
		local found: { Row } = {}
		for key, item in storeOf(`Best_{course}`):BatchGetAsync(keys) :: { [string]: any } do
			table.insert(
				found,
				{ userId = tonumber(key) :: number, name = "", value = item.value, place = 0 }
			)
		end
		table.sort(found, function(a: Row, b: Row)
			return if a.value ~= b.value then a.value < b.value else a.userId < b.userId
		end)
		place(found)
		addNames(found)
		return found
	end)
	if not ok then
		return false, NOT_NOW
	end
	local answer: Answer = { rows = rows, course = course }
	for _, row in rows do
		if row.userId == player.UserId then
			answer.me = { value = row.value, place = row.place }
		end
	end
	return true, answer
end

function Boards.init()
	pcall(function()
		DataStoreService:SetRateLimitForRequestType(RequestType.OrderedRead, READS, READS_PER_PLAYER)
	end)
	Channel.onRequest("Board", function(player: Player, name: unknown, course: unknown)
		if type(name) ~= "string" then
			return false, "There is no such leaderboard"
		end
		local kind, weekly = string.gsub(name, "Week$", "")
		if name ~= "Friends" and not KINDS[kind] then
			return false, "There is no such leaderboard"
		elseif not Data.saves() then
			return true, { rows = {} }
		elseif name == "Friends" then
			return friends(player, course)
		end
		return top(player, if weekly > 0 then `{kind}_W{week()}` else kind)
	end)
	Racers.removed:connect(forgetOld)
	game:BindToClose(finishWriting)
end

function Boards.start()
	while not Data.saves() do
		-- In Studio without access to the data stores there is nothing to write to.
		table.clear(waiting)
		task.wait(1)
	end
	writeAll()
end

return Boards
