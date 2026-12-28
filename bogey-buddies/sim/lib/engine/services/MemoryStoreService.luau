--!nonstrict
--[[
	MemoryStoreService: short-lived data that all servers of the game share, so here all sessions of
	one process (logic/SharedCloud.luau). Items expire on the clock of the server that looks at them.

	session.options.memoryStore: latency and fail as in logic/WebCall.luau; fail = "unpublished"
	gives the error of a place that was never published.
]]

local KEY_LIMIT = 128
local VALUE_LIMIT = 32 * 1024
local EXPIRATION_LIMIT = 3888000
local ITEM_LIMIT = 200
local READ_LIMIT = 100
local POLL_SECONDS = 2

local UNPUBLISHED =
	"MemoryStoreService: UnpublishedPlace: You must publish this place to use MemoryStoreService."
local UNAVAILABLE = "MemoryStoreService: InternalError: Internal server error."

return function(engine)
	local MemoryCloud = engine.include("services/logic/MemoryCloud.luau")
	local StoredValue = engine.include("services/logic/StoredValue.luau")
	local Shared = engine.include("services/logic/SharedCloud.luau")
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)
	local runTransform = engine.include("services/logic/Transform.luau")(engine)
	local newPages = engine.include("services/logic/NewPages.luau")(engine)

	local function cloud()
		Shared.memoryStores = Shared.memoryStores or MemoryCloud.new()
		return Shared.memoryStores
	end

	local function fail(self, api, code, message)
		engine.fail(
			`MemoryStoreService: {code}: {message} API: {api}, Data Structure: {engine.raw(self).storeName}`
		)
	end

	local function request(peer, api)
		WebCall.wait(peer, "memoryStore")
		local problem = WebCall.problem("memoryStore", api, `{UNAVAILABLE} API: {api}`)
		if problem then
			engine.fail(if problem == "unpublished" then UNPUBLISHED else problem)
		end
	end

	local function fresh(value)
		return (StoredValue.copy(value, typeof))
	end

	local function checkKey(self, api, key)
		if key == "" or #key > KEY_LIMIT then
			fail(self, api, "InvalidRequest", `The key must have 1 to {KEY_LIMIT} characters.`)
		end
	end

	local function checkCount(self, api, count, limit)
		if count < 1 or count > limit then
			fail(self, api, "InvalidRequest", `The count must be between 1 and {limit}.`)
		end
	end

	local function expiry(peer, self, api, expiration)
		if expiration < 0 or expiration > EXPIRATION_LIMIT then
			fail(
				self,
				api,
				"InvalidExpirationTime",
				"The field 'expiration' time must be between 0 and 3,888,000."
			)
		end
		return engine.unixTime(peer) + expiration
	end

	local function checkedValue(self, api, value)
		local copy, report = StoredValue.copy(value, typeof)
		if value == nil or report.problem then
			local found = report.problem or "nil"
			fail(self, api, "InvalidRequest", `Unable to convert value to json. (rosim: found a {found})`)
		elseif report.length > VALUE_LIMIT then
			fail(
				self,
				api,
				"ItemValueSizeTooLarge",
				`The value exceeds the limit of {VALUE_LIMIT} characters.`
			)
		end
		return copy
	end

	local function checkSortKey(self, api, sortKey)
		local valid = sortKey == nil
			or (type(sortKey) == "number" and sortKey == sortKey)
			or (type(sortKey) == "string" and #sortKey <= KEY_LIMIT)
		if not valid then
			fail(self, api, "InvalidRequest", "Unable to convert sortKey to a valid number or string.")
		end
	end

	local function structure(className, api)
		return function(peer, _, name, invisibility)
			if not peer.isServer then
				engine.fail(
					"MemoryStoreService: InvalidClientAccess: MemoryStoreService must be called from server."
				)
			elseif name == "" or #name > KEY_LIMIT then
				engine.fail(`MemoryStoreService:{api}: the name must have 1 to {KEY_LIMIT} characters`)
			end
			local object = engine.new(peer, className)
			local raw = engine.raw(object)
			raw.storeName = name
			raw.invisibility = invisibility
			return object
		end
	end

	engine.methods("MemoryStoreService", {
		GetHashMap = structure("MemoryStoreHashMap", "GetHashMap"),
		GetSortedMap = structure("MemoryStoreSortedMap", "GetSortedMap"),
		GetQueue = structure("MemoryStoreQueue", "GetQueue"),
		GetDistributedCounter = structure("MemoryStoreDistributedCounter", "GetDistributedCounter"),
	})

	-- ------------------------------------------------------------ maps

	local function mapOf(self)
		local raw = engine.raw(self)
		local maps = if raw.className == "MemoryStoreSortedMap" then cloud().sortedMaps else cloud().hashMaps
		maps[raw.storeName] = maps[raw.storeName] or {}
		return maps[raw.storeName]
	end

	local function get(peer, self, key)
		checkKey(self, "GetAsync", key)
		request(peer, "GetAsync")
		return MemoryCloud.get(mapOf(self), key, engine.unixTime(peer))
	end

	local function set(peer, self, key, value, expiration, sortKey)
		checkKey(self, "SetAsync", key)
		checkSortKey(self, "SetAsync", sortKey)
		local copy = checkedValue(self, "SetAsync", value)
		request(peer, "SetAsync")
		local expires = expiry(peer, self, "SetAsync", expiration)
		return MemoryCloud.set(mapOf(self), key, copy, expires, sortKey, engine.unixTime(peer))
	end

	-- Starts over when another server changed the item while the new value was on its way.
	local function update(peer, self, key, transform, expiration)
		checkKey(self, "UpdateAsync", key)
		request(peer, "UpdateAsync")
		while true do
			local before = MemoryCloud.get(mapOf(self), key, engine.unixTime(peer))
			local value, sortKey =
				runTransform(transform, before and fresh(before.value), before and before.sortKey)
			if value == nil then
				return nil, nil
			end
			checkSortKey(self, "UpdateAsync", sortKey)
			local copy = checkedValue(self, "UpdateAsync", value)
			WebCall.wait(peer, "memoryStore")
			local now = engine.unixTime(peer)
			if MemoryCloud.get(mapOf(self), key, now) == before then
				local expires = expiry(peer, self, "UpdateAsync", expiration)
				MemoryCloud.set(mapOf(self), key, copy, expires, sortKey, now)
				return fresh(copy), sortKey
			end
		end
	end

	local function remove(peer, self, key)
		checkKey(self, "RemoveAsync", key)
		request(peer, "RemoveAsync")
		mapOf(self)[key] = nil
	end

	engine.methods("MemoryStoreHashMap", {
		GetAsync = function(peer, self, key)
			local item = get(peer, self, key)
			return item and fresh(item.value)
		end,
		SetAsync = set,
		UpdateAsync = function(peer, self, key, transform, expiration)
			return (update(peer, self, key, transform, expiration))
		end,
		RemoveAsync = remove,
		ListItemsAsync = function(peer, self, count)
			checkCount(self, "ListItemsAsync", count, ITEM_LIMIT)
			request(peer, "ListItemsAsync")
			local items = {}
			for _, item in MemoryCloud.items(mapOf(self), engine.unixTime(peer)) do
				table.insert(items, { key = item.key, value = fresh(item.value) })
			end
			return newPages(peer, "MemoryStoreHashMapPages", items, count)
		end,
	})

	-- A bound may be written as a plain key, like before sort keys existed.
	local function boundOf(self, bound)
		if type(bound) == "string" then
			return { key = bound }
		elseif bound ~= nil and type(bound) ~= "table" then
			fail(self, "GetRangeAsync", "InvalidRequest", "A bound must be a table with key and sortKey.")
		end
		return bound
	end

	engine.methods("MemoryStoreSortedMap", {
		GetAsync = function(peer, self, key)
			local item = get(peer, self, key)
			if item then
				return fresh(item.value), item.sortKey
			end
			return nil, nil
		end,
		SetAsync = set,
		UpdateAsync = update,
		RemoveAsync = remove,
		GetSizeAsync = function(peer, self)
			request(peer, "GetSizeAsync")
			return #MemoryCloud.items(mapOf(self), engine.unixTime(peer))
		end,
		GetRangeAsync = function(peer, self, direction, count, lower, upper)
			checkCount(self, "GetRangeAsync", count, ITEM_LIMIT)
			lower, upper = boundOf(self, lower), boundOf(self, upper)
			request(peer, "GetRangeAsync")
			local ascending = direction == engine.Enum.SortDirection.Ascending
			local found = {}
			for index, item in
				MemoryCloud.range(mapOf(self), engine.unixTime(peer), ascending, count, lower, upper)
			do
				found[index] = { key = item.key, value = fresh(item.value), sortKey = item.sortKey }
			end
			return found
		end,
	})

	-- ------------------------------------------------------------ queues and counters

	local function queueOf(self)
		return MemoryCloud.queue(cloud(), engine.raw(self).storeName)
	end

	engine.methods("MemoryStoreQueue", {
		AddAsync = function(peer, self, value, expiration, priority)
			local copy = checkedValue(self, "AddAsync", value)
			request(peer, "AddAsync")
			MemoryCloud.add(queueOf(self), copy, expiry(peer, self, "AddAsync", expiration), priority)
		end,
		ReadAsync = function(peer, self, count, allOrNothing, waitTimeout)
			checkCount(self, "ReadAsync", count, READ_LIMIT)
			request(peer, "ReadAsync")
			local waited = 0
			while true do
				local values, readId = MemoryCloud.take(
					queueOf(self),
					engine.unixTime(peer),
					count,
					allOrNothing,
					engine.raw(self).invisibility
				)
				if readId or (waitTimeout >= 0 and waited >= waitTimeout) then
					return fresh(values), readId
				end
				local step = if waitTimeout >= 0
					then math.min(POLL_SECONDS, waitTimeout - waited)
					else POLL_SECONDS
				engine.yieldFor(peer, step)
				waited += step
			end
		end,
		RemoveAsync = function(peer, self, id)
			request(peer, "RemoveAsync")
			MemoryCloud.finish(queueOf(self), id)
		end,
		GetSizeAsync = function(peer, self, excludeInvisible)
			request(peer, "GetSizeAsync")
			return MemoryCloud.queueSize(queueOf(self), engine.unixTime(peer), excludeInvisible)
		end,
	})

	engine.methods("MemoryStoreDistributedCounter", {
		GetAsync = function(peer, self)
			request(peer, "GetAsync")
			return MemoryCloud.count(cloud(), engine.raw(self).storeName, engine.unixTime(peer))
		end,
		IncrementAsync = function(peer, self, delta, expiration)
			request(peer, "IncrementAsync")
			local expires = expiry(peer, self, "IncrementAsync", expiration)
			local name, now = engine.raw(self).storeName, engine.unixTime(peer)
			return MemoryCloud.addToCounter(cloud(), name, delta, expires, now)
		end,
	})
end
