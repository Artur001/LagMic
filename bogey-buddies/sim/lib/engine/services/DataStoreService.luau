--!nonstrict
--[[
	DataStoreService. Every session of one process shares the same saved data (logic/SharedCloud.luau),
	so a test can save in one session and load in the next, or run two servers against each other.

	session.options.dataStore:
		latency   seconds per request (default 0.1)
		fail      true: every request fails; in Studio with the error of a place whose API access is
		          switched off (403), on a live server with an HTTP 500
		          "unpublished": GetDataStore fails like in a place that was never published
		          any other text: requests fail with it
		          function({ api, store, key }): decide per request, return nil, true or a text
]]

local STUDIO_NO_ACCESS = "403: Cannot write to DataStore from studio if API access is not enabled."
local UNPUBLISHED = "You must publish this place to the web to access DataStore."
local SERVER_ERROR = "502: API Services rejected request with error. HTTP 500 (Internal Server Error)"

local NAME_LIMIT = 50
local VALUE_LIMIT = 4194304
local METADATA_KEY_LIMIT, METADATA_VALUE_LIMIT, METADATA_LIMIT = 50, 250, 300
local CACHE_SECONDS = 4
local SORTED_PAGE_LIMIT = 100
local BATCH_LIMIT = 100

local DROPPED = {
	GetAsync = "301: GetAsync request dropped. Request was throttled, but queue was full.",
	BatchGetAsync = "301: BatchGetAsync request dropped. Request was throttled, but queue was full.",
	SetAsync = "302: SetAsync request dropped. Request was throttled, but queue was full.",
	IncrementAsync = "303: IncrementAsync request dropped. Request was throttled, but queue was full.",
	UpdateAsync = "304: UpdateAsync request dropped. Request was throttled, but queue was full.",
	GetSortedAsync = "305: GetSorted request dropped. Request was throttled, but queue was full.",
	RemoveAsync = "306: RemoveAsync request dropped. Request was throttled, but queue was full.",
}

-- Highest base and per player rate SetRateLimitForRequestType accepts.
local WIDE, READ, LIST, ORDERED_WRITE = { 10000, 200 }, { 60, 40 }, { 5, 2 }, { 30, 5 }
local RATE_LIMIT_RANGE = {
	StandardRead = WIDE,
	StandardWrite = WIDE,
	StandardList = WIDE,
	StandardRemove = WIDE,
	OrderedRead = WIDE,
	OrderedWrite = WIDE,
	OrderedList = WIDE,
	OrderedRemove = WIDE,
	GetAsync = READ,
	SetIncrementAsync = READ,
	GetSortedAsync = LIST,
	ListAsync = LIST,
	GetVersionAsync = LIST,
	RemoveVersionAsync = LIST,
	SetIncrementSortedAsync = ORDERED_WRITE,
}

return function(engine)
	local DataStoreCloud = engine.include("services/logic/DataStoreCloud.luau")
	local RequestBudget = engine.include("services/logic/RequestBudget.luau")
	local StoredValue = engine.include("services/logic/StoredValue.luau")
	local Shared = engine.include("services/logic/SharedCloud.luau")
	local Guards = engine.include("services/logic/Guards.luau")(engine)
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)
	local runTransform = engine.include("services/logic/Transform.luau")(engine)
	local newPages = engine.include("services/logic/NewPages.luau")(engine)

	local session = engine.session
	local budget = RequestBudget.new(session.now)
	local openStores = {} -- the same name and scope always give the same object

	local function cloudOf(store)
		Shared.dataStores = Shared.dataStores
			or { standard = DataStoreCloud.new(), ordered = DataStoreCloud.new() }
		return if store.ordered then Shared.dataStores.ordered else Shared.dataStores.standard
	end

	local function unixMillis(peer)
		return math.floor(engine.unixTime(peer) * 1000)
	end

	-- ------------------------------------------------------------ requests

	local function problemWith(api, storeName, key)
		local usual = if Guards.isStudio() then STUDIO_NO_ACCESS else SERVER_ERROR
		local problem = WebCall.problem("dataStore", { api = api, store = storeName, key = key }, usual)
		return if problem == "unpublished" then UNPUBLISHED else problem
	end

	-- The trip to the cloud: waits in line, takes its time, fails when a test wants it to.
	local function request(peer, store, api, key, budgets, amount)
		local problem = problemWith(api, store.name, key)
		if not problem then
			budget:refill(session.now, #session.clients)
			local wait, queue = budget:request(budgets, amount)
			if not wait then
				problem = DROPPED[api] or `{api} request dropped. Request was throttled.`
			elseif wait > 0 then
				engine.warn(
					peer,
					"DataStore request was added to queue. If request queue fills, further requests will be dropped. "
						.. `Try sending fewer requests. Key = {key}`
				)
				engine.yieldFor(peer, wait)
				budget:leave(queue)
			end
		end
		WebCall.wait(peer, "dataStore")
		if problem then
			engine.fail(`{problem} API: {api}, Data Store: {store.name}`)
		end
	end

	local function budgetsFor(store, ...)
		local names = { ... }
		for index, name in names do
			names[index] = (if store.ordered then "Ordered" else "Standard") .. name
		end
		return names
	end

	-- ------------------------------------------------------------ names and values

	local function checkName(what, name)
		if name == "" then
			engine.fail(`{what} can't be empty string.`)
		elseif #name > NAME_LIMIT then
			engine.fail(`{what} is longer than {NAME_LIMIT} characters.`)
		end
	end

	local function fullKey(store, key)
		local scope, name = store.scope, key
		if store.allScopes then
			scope, name = string.match(key, "^([^/]+)/(.+)$")
			if not scope then
				engine.fail("513: With AllScopes the key name must be given as scope/key.")
			end
		end
		if name == "" then
			engine.fail("101: Key name can't be empty.")
		elseif #name > NAME_LIMIT then
			engine.fail(`102: Key name exceeds the {NAME_LIMIT} character limit.`)
		end
		return DataStoreCloud.fullKey(scope, name)
	end

	local function visibleKey(store, full)
		return if store.allScopes then full else string.sub(full, #store.scope + 2)
	end

	local function fresh(value)
		return (StoredValue.copy(value, typeof))
	end

	local function checkedValue(peer, store, key, value)
		if value == nil then
			engine.fail("103: nil is not allowed in data stores.")
		elseif store.ordered then
			if type(value) ~= "number" or value % 1 ~= 0 then
				engine.fail(`103: {typeof(value)} is not allowed in ordered data stores, only integers are.`)
			end
			return value
		end
		local copy, report = StoredValue.copy(value, typeof)
		if report.problem then
			local kind = typeof(value)
			if kind == "table" then
				kind = if #value > 0 then "Array" else "Dictionary"
			end
			engine.fail(
				`104: Cannot store {kind} in data store. Data stores can only accept valid UTF-8 characters. `
					.. `(rosim: found a {report.problem})`
			)
		elseif report.length > VALUE_LIMIT then
			engine.fail(`105: Serialized value exceeds {VALUE_LIMIT} character limit.`)
		elseif report.lost then
			engine.warn(
				peer,
				`rosim: "{key}" has a table with list and dictionary keys, only the list part is saved`
			)
		end
		return copy
	end

	local function checkedUserIds(userIds)
		for _, userId in userIds or {} do
			if type(userId) ~= "number" then
				engine.fail("513: Attribute userId format is invalid.")
			end
		end
		return table.clone(userIds or {})
	end

	local function checkedMetadata(metadata)
		if type(metadata or {}) ~= "table" then
			engine.fail("513: Attribute metadata format is invalid.")
		end
		local copy, report = StoredValue.copy(metadata or {}, typeof)
		if report.problem then
			engine.fail(`513: Attribute metadata format is invalid. (rosim: found a {report.problem})`)
		end
		local tooLarge = report.length > METADATA_LIMIT
		for key, value in copy do
			tooLarge = tooLarge
				or #tostring(key) > METADATA_KEY_LIMIT
				or #tostring(value) > METADATA_VALUE_LIMIT
		end
		if tooLarge then
			engine.fail(`511: Metadata attribute size exceeds {METADATA_LIMIT} bytes limit.`)
		end
		return copy
	end

	local function metadataOf(options)
		return if options then engine.raw(options).metadata or {} else {}
	end

	-- ------------------------------------------------------------ reading and writing

	local function keyInfo(peer, store, version)
		if store.ordered or not version then
			return nil
		end
		local info = engine.new(peer, "DataStoreKeyInfo")
		engine.setInternal(info, "CreatedTime", version.created)
		engine.setInternal(info, "UpdatedTime", version.time)
		engine.setInternal(info, "Version", version.id)
		engine.raw(info).version = version
		return info
	end

	local function answer(peer, store, version)
		if not version or version.deleted then
			return nil, nil
		end
		return fresh(version.value), keyInfo(peer, store, version)
	end

	local function remember(store, full, version)
		store.cache[full] = { version = version, expires = session.now + CACHE_SECONDS }
	end

	local function write(peer, store, full, value, userIds, metadata)
		local version =
			DataStoreCloud.write(cloudOf(store), store.name, full, unixMillis(peer), value, userIds, metadata)
		remember(store, full, version)
		return version
	end

	local function storeOf(self)
		return engine.raw(self).store
	end

	local function open(peer, className, name, scope, options)
		if not peer.isServer then
			engine.fail("DataStore can't be accessed from client")
		end
		local problem = problemWith("GetDataStore", name, nil)
		if problem == UNPUBLISHED then
			engine.fail(UNPUBLISHED)
		end
		local allScopes = options ~= nil and options.AllScopes
		checkName("DataStore name", name)
		if allScopes then
			if scope ~= "" then
				engine.fail("DataStore scope must be an empty string when AllScopes is enabled.")
			end
		else
			checkName("DataStore scope", scope)
		end

		local id = `{className}\n{name}\n{scope}`
		if not openStores[id] then
			local store = engine.new(peer, className)
			engine.setInternal(store, "Name", name)
			engine.raw(store).store = {
				name = name,
				scope = scope,
				allScopes = allScopes,
				ordered = className == "OrderedDataStore",
				cache = {},
			}
			openStores[id] = store
		end
		return openStores[id]
	end

	engine.methods("DataStoreService", {
		GetDataStore = function(peer, _, name, scope, options)
			if options ~= nil and not engine.isA(options, "DataStoreOptions") then
				engine.fail("GetDataStore: options must be a DataStoreOptions object")
			end
			return open(peer, "DataStore", name, scope, options)
		end,

		GetGlobalDataStore = function(peer, _)
			return open(peer, "DataStore", "global", "u")
		end,

		GetOrderedDataStore = function(peer, _, name, scope)
			return open(peer, "OrderedDataStore", name, scope)
		end,

		ListDataStoresAsync = function(peer, _, prefix, pageSize, cursor)
			local store = { name = "(all)" }
			request(peer, store, "ListDataStoresAsync", prefix, { "StandardList" })
			local items = {}
			for _, shelf in DataStoreCloud.stores(cloudOf(store), prefix) do
				if shelf.name > cursor then
					local info = engine.new(peer, "DataStoreInfo")
					engine.setInternal(info, "DataStoreName", shelf.name)
					engine.setInternal(info, "CreatedTime", shelf.created)
					engine.setInternal(info, "UpdatedTime", shelf.updated)
					table.insert(items, info)
				end
			end
			return newPages(peer, "DataStoreListingPages", items, if pageSize > 0 then pageSize else 32)
		end,

		GetRequestBudgetForRequestType = function(_, _, requestType)
			budget:refill(session.now, #session.clients)
			-- As the documentation of this enum item says.
			return if requestType.Name == "OrderedList" then 0 else budget:available(requestType.Name)
		end,

		SetRateLimitForRequestType = function(_, _, requestType, base, perPlayer)
			local range = RATE_LIMIT_RANGE[requestType.Name]
			if not range then
				engine.fail(`The rate limit of {requestType.Name} cannot be configured`)
			elseif base < 0 or base > range[1] or perPlayer < 0 or perPlayer > range[2] then
				engine.fail(
					`{requestType.Name} allows a base limit of 0 to {range[1]} and a per player limit of 0 to {range[2]}`
				)
			end
			budget:setLimit(requestType.Name, base, perPlayer)
		end,
	})

	engine.methods("GlobalDataStore", {
		GetAsync = function(peer, self, key, options)
			local store = storeOf(self)
			local full = fullKey(store, key)
			local cached = store.cache[full]
			local useCache = options == nil or options.UseCache
			if not (useCache and cached and cached.expires > session.now) then
				request(peer, store, "GetAsync", key, budgetsFor(store, "Read"))
				remember(store, full, DataStoreCloud.read(cloudOf(store), store.name, full))
				cached = store.cache[full]
			end
			return answer(peer, store, cached.version)
		end,

		BatchGetAsync = function(peer, self, keys)
			local store = storeOf(self)
			if not store.ordered then
				engine.fail("BatchGetAsync is only supported by ordered data stores")
			elseif #keys == 0 or #keys > BATCH_LIMIT then
				engine.fail(`BatchGetAsync takes 1 to {BATCH_LIMIT} keys`)
			end
			request(peer, store, "BatchGetAsync", keys[1], budgetsFor(store, "Read"), #keys) -- every key counts
			local found = {}
			for _, key in keys do
				local version = DataStoreCloud.read(cloudOf(store), store.name, fullKey(store, key))
				if version then
					found[key] = { value = version.value }
				end
			end
			return found
		end,

		SetAsync = function(peer, self, key, value, userIds, options)
			local store = storeOf(self)
			local full = fullKey(store, key)
			value = checkedValue(peer, store, key, value)
			userIds = checkedUserIds(userIds)
			request(peer, store, "SetAsync", key, budgetsFor(store, "Write"))
			local version = write(peer, store, full, value, userIds, metadataOf(options))
			return if store.ordered then nil else version.id
		end,

		-- Reads, runs the script's function, writes. When somebody else wrote in the meantime it starts over.
		UpdateAsync = function(peer, self, key, transform)
			local store = storeOf(self)
			local full = fullKey(store, key)
			request(peer, store, "UpdateAsync", key, budgetsFor(store, "Read", "Write"))
			while true do
				local cloud = cloudOf(store)
				local before = DataStoreCloud.latest(cloud, store.name, full)
				local value, userIds, metadata = runTransform(transform, answer(peer, store, before))
				if value == nil then
					return nil, nil
				end
				value = checkedValue(peer, store, key, value)
				userIds, metadata = checkedUserIds(userIds), checkedMetadata(metadata)
				WebCall.wait(peer, "dataStore")
				if DataStoreCloud.latest(cloud, store.name, full) == before then
					return answer(peer, store, write(peer, store, full, value, userIds, metadata))
				end
			end
		end,

		IncrementAsync = function(peer, self, key, delta, userIds, options)
			local store = storeOf(self)
			local full = fullKey(store, key)
			userIds = checkedUserIds(userIds)
			request(peer, store, "IncrementAsync", key, budgetsFor(store, "Write"))
			local current = DataStoreCloud.read(cloudOf(store), store.name, full)
			local value = if current then current.value else 0
			if type(value) ~= "number" or value % 1 ~= 0 then
				engine.fail(`IncrementAsync: the value of "{key}" is not an integer. API: IncrementAsync`)
			end
			return write(peer, store, full, value + delta, userIds, metadataOf(options)).value
		end,

		RemoveAsync = function(peer, self, key)
			local store = storeOf(self)
			local full = fullKey(store, key)
			request(peer, store, "RemoveAsync", key, budgetsFor(store, "Remove"))
			local removed = DataStoreCloud.remove(cloudOf(store), store.name, full, unixMillis(peer))
			remember(store, full, nil)
			return answer(peer, store, removed)
		end,
	})

	engine.methods("DataStore", {
		ListKeysAsync = function(peer, self, prefix, pageSize, cursor, excludeDeleted)
			local store = storeOf(self)
			request(peer, store, "ListKeysAsync", prefix, { "StandardList" })
			local start = if store.allScopes then prefix else DataStoreCloud.fullKey(store.scope, prefix)
			local items = {}
			for _, full in DataStoreCloud.keys(cloudOf(store), store.name, start, excludeDeleted) do
				local name = visibleKey(store, full)
				if name > cursor then
					local item = engine.new(peer, "DataStoreKey")
					engine.setInternal(item, "KeyName", name)
					table.insert(items, item)
				end
			end
			return newPages(peer, "DataStoreKeyPages", items, if pageSize > 0 then pageSize else 50)
		end,

		ListVersionsAsync = function(peer, self, key, direction, minDate, maxDate, pageSize)
			local store = storeOf(self)
			local full = fullKey(store, key)
			request(peer, store, "ListVersionsAsync", key, { "StandardList" })
			local versions = DataStoreCloud.versions(
				cloudOf(store),
				store.name,
				full,
				direction == engine.Enum.SortDirection.Ascending,
				minDate,
				if maxDate > 0 then maxDate else math.huge
			)
			local items = {}
			for index, version in versions do
				local item = engine.new(peer, "DataStoreObjectVersionInfo")
				engine.setInternal(item, "Version", version.id)
				engine.setInternal(item, "CreatedTime", version.time)
				engine.setInternal(item, "IsDeleted", version.deleted)
				items[index] = item
			end
			return newPages(peer, "DataStoreVersionPages", items, if pageSize > 0 then pageSize else 1024)
		end,

		GetVersionAsync = function(peer, self, key, id)
			local store = storeOf(self)
			local full = fullKey(store, key)
			request(peer, store, "GetVersionAsync", key, { "StandardRead" })
			local version = DataStoreCloud.version(cloudOf(store), store.name, full, id)
			if not version then
				engine.fail(
					"502: API Services rejected request with error. The requested version is not valid."
				)
			end
			return if version.deleted then nil else fresh(version.value), keyInfo(peer, store, version)
		end,

		GetVersionAtTimeAsync = function(peer, self, key, timestamp)
			local store = storeOf(self)
			local full = fullKey(store, key)
			if timestamp <= 0 or timestamp > unixMillis(peer) + 600000 then
				engine.fail("Timestamp must be positive and not more than ten minutes in the future.")
			end
			request(peer, store, "GetVersionAtTimeAsync", key, { "StandardRead" })
			return answer(peer, store, DataStoreCloud.versionAt(cloudOf(store), store.name, full, timestamp))
		end,
	})

	engine.methods("OrderedDataStore", {
		GetSortedAsync = function(peer, self, ascending, pageSize, minValue, maxValue)
			local store = storeOf(self)
			if pageSize < 1 or pageSize > SORTED_PAGE_LIMIT then
				engine.fail("106: PageSize must be within a predefined range.")
			end
			for name, value in { MinValue = minValue, MaxValue = maxValue } do
				if type(value) ~= "number" or value % 1 ~= 0 then
					engine.fail(`106: {name} must be an integer.`)
				end
			end
			if minValue and maxValue and minValue > maxValue then
				engine.fail("107: MaxValue must be greater than or equal to MinValue.")
			end
			request(peer, store, "GetSortedAsync", "", { "OrderedList" })
			local items = {}
			local prefix = DataStoreCloud.fullKey(store.scope, "")
			for _, item in DataStoreCloud.sorted(cloudOf(store), store.name, ascending, minValue, maxValue) do
				if string.sub(item.key, 1, #prefix) == prefix then
					table.insert(items, { key = visibleKey(store, item.key), value = item.value })
				end
			end
			return newPages(peer, "DataStorePages", items, pageSize)
		end,
	})

	-- ------------------------------------------------------------ small objects

	engine.methods("DataStoreKeyInfo", {
		GetUserIds = function(_, self)
			return table.clone(engine.raw(self).version.userIds)
		end,
		GetMetadata = function(_, self)
			return fresh(engine.raw(self).version.metadata)
		end,
	})

	for _, className in { "DataStoreSetOptions", "DataStoreIncrementOptions" } do
		engine.methods(className, {
			SetMetadata = function(_, self, metadata)
				engine.raw(self).metadata = checkedMetadata(metadata)
			end,
			GetMetadata = function(_, self)
				return fresh(metadataOf(self))
			end,
		})
	end

	engine.methods("DataStoreOptions", {
		SetExperimentalFeatures = function() end,
	})
end
