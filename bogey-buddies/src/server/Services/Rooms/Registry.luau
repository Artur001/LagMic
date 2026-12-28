--!strict
--[[
	The list of all private rooms, shared by every server of the game (MemoryStoreService). A room is found by its code,
	by its server or by somebody who plays in it. The server of a room renews its entries while it runs; they outlive it
	for a while, so a room that emptied for a moment opens again under the same code. Servers without a free place are
	listed as well, public ones too, so that nobody travels there in vain.

	Every function may wait. What can fail says so with a second value or false, and never raises an error.
]]

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")

export type Room = {
	id: string, -- reserved server id, or the PrivateServerId of a player's own private server (vip)
	vip: boolean,
	host: number, -- UserId of whoever opened it
	closed: boolean, -- friends need the code, too
}

-- A server to go to: one of the four says which.
export type Destination = {
	server: string?, -- JobId of a public server
	room: string?, -- id of a reserved server
	vip: string?, -- PrivateServerId of a private server that belongs to a player
	public: boolean?, -- any open game
}

local Registry = {}

local LIFE = 30 * 60 -- seconds; the server of a room renews it every few minutes
local REMEMBERED = 14 * 24 * 60 * 60 -- how long a host's favourite settings are kept
local FULL_LIFE = 100 -- a full server says so again every minute
local TRIES, PAUSE = 3, 0.5
local CODE_TRIES = 8
local DIGITS = "23456789" -- 0 and 1 are easily taken for letters or for 7
local RUDE = { "69", "88", "666" }

local random = Random.new()
local maps: { [string]: MemoryStoreHashMap } = {}

-- Runs a call on one of the maps, again if it fails. Returns whether it worked and its result.
local function try(name: string, call: (MemoryStoreHashMap) -> any): (boolean, any)
	for attempt = 1, TRIES do
		local ok, result = pcall(function()
			local map = maps[name] or MemoryStoreService:GetHashMap(name)
			maps[name] = map
			return call(map)
		end)
		if ok then
			return true, result
		elseif attempt < TRIES then
			task.wait(PAUSE * attempt)
		end
	end
	return false, nil
end

local function readRoom(value: any): Room?
	if type(value) ~= "table" or type(value.id) ~= "string" or type(value.host) ~= "number" then
		return nil
	end
	return { id = value.id, vip = value.vip == true, host = value.host, closed = value.closed == true }
end

-- Six digits that are easy to read aloud: no 0 and 1, never three of a kind in a row, nothing rude.
function Registry.newCode(): string
	while true do
		local code = ""
		for _ = 1, 6 do
			local digit = random:NextInteger(1, #DIGITS)
			code ..= string.sub(DIGITS, digit, digit)
		end
		local fine = string.find(code, "(%d)%1%1") == nil
		for _, word in RUDE do
			fine = fine and string.find(code, word, 1, true) == nil
		end
		if fine then
			return code
		end
	end
end

-- Writes a new room under a free code. Returns the code, nil when the list cannot be reached.
function Registry.create(room: Room): string?
	for _ = 1, CODE_TRIES do
		local code = Registry.newCode()
		local free = false
		local ok = try("Rooms_v1", function(map)
			return map:UpdateAsync(code, function(old)
				free = old == nil or old.id == room.id
				return if free then room else nil
			end, LIFE)
		end)
		if not ok then
			return nil
		elseif free then
			try("RoomServers_v1", function(map)
				return map:SetAsync(room.id, code, LIFE)
			end)
			return code
		end
	end
	return nil
end

function Registry.open(host: number): (string?, Room)
	local room: Room = { id = HttpService:GenerateGUID(false), vip = false, host = host, closed = false }
	return Registry.create(room), room
end

-- The room behind a code: nil when there is none. The second value is false when the list cannot be reached.
function Registry.read(code: string): (Room?, boolean)
	local ok, value = try("Rooms_v1", function(map)
		return map:GetAsync(code)
	end)
	return readRoom(value), ok
end

-- The code of the room that runs on this server. Second value as above.
function Registry.codeOf(id: string): (string?, boolean)
	local ok, code = try("RoomServers_v1", function(map)
		return map:GetAsync(id)
	end)
	return if type(code) == "string" then code else nil, ok
end

-- Keeps a room in the list. Returns "lost" when the code belongs to another room by now, "failed" without an answer.
function Registry.renew(code: string, room: Room): "kept" | "lost" | "failed"
	local mine = false
	local ok = try("Rooms_v1", function(map)
		return map:UpdateAsync(code, function(old)
			mine = old == nil or old.id == room.id
			return if mine then room else nil
		end, LIFE)
	end)
	if not ok then
		return "failed"
	elseif not mine then
		return "lost"
	end
	try("RoomServers_v1", function(map)
		return map:SetAsync(room.id, code, LIFE)
	end)
	return "kept"
end

function Registry.enter(userId: number, code: string)
	try("RoomPeople_v1", function(map)
		return map:SetAsync(tostring(userId), code, LIFE)
	end)
end

-- Somebody left the room with this code. They may be in the next one already, that entry stays.
function Registry.leave(userId: number, code: string)
	try("RoomPeople_v1", function(map)
		return map:UpdateAsync(tostring(userId), function(old)
			return if old == code then "" else nil
		end, 1)
	end)
end

-- The room in which this user plays, and whether friends need the code to get in.
function Registry.roomOf(userId: number): (Room?, boolean)
	local _, code = try("RoomPeople_v1", function(map)
		return map:GetAsync(tostring(userId))
	end)
	if type(code) ~= "string" or code == "" then
		return nil, false
	end
	local room = Registry.read(code)
	return room, room ~= nil and room.closed
end

function Registry.destination(room: Room): Destination
	return if room.vip then { vip = room.id } else { room = room.id }
end

-- A server says whether it has no place left. `id` as in a destination: JobId, reserved server id or PrivateServerId.
function Registry.tellFull(id: string, full: boolean)
	try("Full_v1", function(map)
		return if full then map:SetAsync(id, true, FULL_LIFE) else map:RemoveAsync(id)
	end)
end

function Registry.isFull(id: string): boolean
	local _, full = try("Full_v1", function(map)
		return map:GetAsync(id)
	end)
	return full == true
end

-- The settings somebody used in their last own room.
function Registry.favourites(host: number): any
	local _, house = try("RoomHouses_v1", function(map)
		return map:GetAsync(tostring(host))
	end)
	return house
end

function Registry.remember(host: number, house: any)
	try("RoomHouses_v1", function(map)
		return map:SetAsync(tostring(host), house, REMEMBERED)
	end)
end

return Registry
