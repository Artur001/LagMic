-- Tests for the simulated Roblox services. Run from the project root: rosim tests/engine_services.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local test, check, near, equal = T.test, T.check, T.near, T.equal

local function logic(name)
	return load(`sim/lib/engine/services/logic/{name}.luau`)
end

-- ------------------------------------------------------------ rules without an engine

local StoredValue = logic("StoredValue")
local DataStoreCloud = logic("DataStoreCloud")
local RequestBudget = logic("RequestBudget")
local MemoryCloud = logic("MemoryCloud")
local Playback = logic("Playback")
local Listing = logic("Listing")

local HOUR = 3600 * 1000

test("stored values are fresh copies that follow the JSON rules", function()
	local original = { name = "Ana", list = { 1, 2, 3 }, nested = { [5] = "five" }, empty = {} }
	local copy, report = StoredValue.copy(original, typeof)
	check(copy ~= original and copy.list ~= original.list, "nothing may be shared")
	equal(copy.name, "Ana")
	equal(#copy.list, 3)
	equal(copy.nested["5"], "five", "number keys of a dictionary become strings")
	equal(copy.nested[5], nil)
	equal(report.problem, nil)
	equal(report.lost, false)
	equal(
		report.length,
		#'{"name":"Ana","list":[1,2,3],"nested":{"5":"five"},"empty":[]}',
		"length of the saved text"
	)
end)

test("stored values report what cannot be saved", function()
	local function problem(value)
		local _, report = StoredValue.copy(value, typeof)
		return report.problem
	end
	equal(problem({ callback = print }), "function")
	equal(problem({ at = vector.create(1, 2, 3) }), "vector")
	equal(problem("\255\254"), "string that is not valid UTF-8")
	equal(problem({ [true] = 1 }), "boolean as a table key")
	equal(problem(0 / 0), "nan")
	local loop = {}
	loop.me = loop
	equal(problem(loop), "table that contains itself")
	local shared = { 1 }
	equal(problem({ a = shared, b = shared }), nil, "the same table twice is fine")

	local _, mixed = StoredValue.copy({ 1, 2, extra = "gone" }, typeof)
	check(mixed.lost, "keys next to a list are lost")

	local bytes = buffer.fromstring("abc")
	local copy = StoredValue.copy({ data = bytes }, typeof)
	check(copy.data ~= bytes and buffer.tostring(copy.data) == "abc", "buffers are copied")
end)

test("data store entries keep one version per hour and a tombstone", function()
	local cloud = DataStoreCloud.new()
	local function write(now, value)
		return DataStoreCloud.write(cloud, "Coins", "global/ana", now, value, {}, {})
	end
	write(HOUR, 1)
	write(HOUR + 60000, 2)
	write(HOUR * 2, 3)
	local versions = DataStoreCloud.versions(cloud, "Coins", "global/ana", true, 0, math.huge)
	equal(#versions, 2, "versions")
	equal(versions[1].value, 2, "the last write of the first hour survives")
	equal(DataStoreCloud.read(cloud, "Coins", "global/ana").value, 3)
	equal(DataStoreCloud.read(cloud, "Coins", "global/ana").created, HOUR)
	equal(DataStoreCloud.versionAt(cloud, "Coins", "global/ana", HOUR + 90000).value, 2)

	equal(DataStoreCloud.remove(cloud, "Coins", "global/ana", HOUR * 2 + 1).value, 3)
	equal(DataStoreCloud.read(cloud, "Coins", "global/ana"), nil)
	equal(DataStoreCloud.remove(cloud, "Coins", "global/ana", HOUR * 2 + 2), nil, "nothing left to remove")
	local newest = DataStoreCloud.versions(cloud, "Coins", "global/ana", false, 0, math.huge)
	equal(#newest, 3)
	check(newest[1].deleted, "newest version is the tombstone")
	equal(DataStoreCloud.version(cloud, "Coins", "global/ana", newest[2].id).value, 3)
	equal(#DataStoreCloud.keys(cloud, "Coins", "global/", true), 0)
	equal(#DataStoreCloud.keys(cloud, "Coins", "global/", false), 1)
end)

test("ordered data are sorted with limits and pages", function()
	local cloud = DataStoreCloud.new()
	for index, value in { 30, 10, 50, 20, 40, 20 } do
		DataStoreCloud.write(cloud, "Best", `global/p{index}`, HOUR, value, {}, {})
	end
	local function keys(items)
		local out = {}
		for _, item in items do
			table.insert(out, `{string.sub(item.key, 8)}={item.value}`)
		end
		return table.concat(out, " ")
	end
	equal(keys(DataStoreCloud.sorted(cloud, "Best", true)), "p2=10 p4=20 p6=20 p1=30 p5=40 p3=50")
	equal(keys(DataStoreCloud.sorted(cloud, "Best", false, 20, 40)), "p5=40 p1=30 p4=20 p6=20")

	local pages = Listing.new(DataStoreCloud.sorted(cloud, "Best", true), 4)
	equal(#pages:current(), 4)
	check(not pages:isFinished() and pages:advance(), "there is a second page")
	equal(keys(pages:current()), "p5=40 p3=50")
	check(pages:isFinished() and not pages:advance(), "the second page is the last")
	check(Listing.new({}, 10):isFinished(), "an empty list is finished at once")
end)

test("request budget refills, queues and drops", function()
	local budget = RequestBudget.new(0)
	budget:refill(0, 1)
	local start = budget:available("StandardWrite")
	check(start >= 100, "startup budget")
	for _ = 1, start do
		equal((budget:request({ "StandardWrite" })), 0, "within budget")
	end
	equal(budget:available("SetIncrementAsync"), 0, "old and new names share a budget")
	equal(budget:available("UpdateAsync"), 0, "updates need reads and writes")
	check(budget:available("GetAsync") > 0)

	local firstWait, queue = budget:request({ "StandardWrite" })
	near(firstWait, 60 / 100, 1e-9, "one request takes 0.6 s to earn")
	equal(queue, "Set")
	local lastWait = firstWait
	for _ = 2, 30 do
		lastWait = budget:request({ "StandardWrite" })
	end
	near(lastWait, 30 * 60 / 100, 1e-6, "requests wait in line")
	equal((budget:request({ "StandardWrite" })), nil, "the 31st waiting request is dropped")
	budget:leave("Set")
	check(budget:request({ "StandardWrite" }), "a free place in the queue is used again")

	budget:refill(3600, 1)
	equal(budget:available("StandardWrite"), 300, "at most three minutes are saved up")
	budget:setLimit("StandardWrite", 0, 0)
	budget:refill(3601, 1)
	check(budget:available("StandardWrite") > 0, "a lower limit does not take saved budget away")
end)

test("memory store maps expire and sort", function()
	local map = {}
	check(not MemoryCloud.set(map, "a", 1, 10, nil, 0), "new item")
	check(MemoryCloud.set(map, "a", 2, 20, nil, 5), "replaced a live item")
	equal(MemoryCloud.get(map, "a", 19).value, 2)
	equal(MemoryCloud.get(map, "a", 20), nil, "expired")
	check(not MemoryCloud.set(map, "a", 3, 30, nil, 21), "an expired item does not count")

	local sorted = {}
	MemoryCloud.set(sorted, "none", 1, 99, nil, 0)
	MemoryCloud.set(sorted, "text", 1, 99, "abc", 0)
	MemoryCloud.set(sorted, "b", 1, 99, 5, 0)
	MemoryCloud.set(sorted, "a", 1, 99, 5, 0)
	MemoryCloud.set(sorted, "low", 1, 99, -1, 0)
	local function names(items)
		local out = {}
		for _, item in items do
			table.insert(out, item.key)
		end
		return table.concat(out, " ")
	end
	equal(names(MemoryCloud.range(sorted, 0, true, 10)), "low a b text none")
	equal(names(MemoryCloud.range(sorted, 0, false, 2)), "none text")
	equal(names(MemoryCloud.range(sorted, 0, true, 10, { sortKey = 5, key = "a" })), "b text none")
	equal(names(MemoryCloud.range(sorted, 0, true, 10, { sortKey = -1 }, { sortKey = "abc" })), "a b")
end)

test("memory store queues hide what was read", function()
	local queue = MemoryCloud.queue(MemoryCloud.new(), "Lobby")
	MemoryCloud.add(queue, "first", 100, 0)
	MemoryCloud.add(queue, "second", 100, 0)
	MemoryCloud.add(queue, "urgent", 100, 5)
	local items, readId = MemoryCloud.take(queue, 0, 2, false, 30)
	equal(table.concat(items, " "), "urgent first")
	equal(MemoryCloud.queueSize(queue, 0, false), 3)
	equal(MemoryCloud.queueSize(queue, 0, true), 1)
	equal(#MemoryCloud.take(queue, 0, 2, true, 30), 0, "all or nothing")
	MemoryCloud.finish(queue, readId)
	equal(MemoryCloud.queueSize(queue, 0, false), 1)
	equal(table.concat(MemoryCloud.take(queue, 31, 5, false, 30), " "), "second")
	equal(#MemoryCloud.take(queue, 32, 5, false, 30), 0, "invisible for 30 seconds")
	equal(MemoryCloud.queueSize(queue, 100, false), 0, "expired")
end)

test("playback position, loops and end", function()
	local whole = Playback.whole(2)
	local position, loops, ended = Playback.advance(0.5, 1, 1, false, whole)
	equal(position, 1.5)
	check(loops == 0 and not ended)
	position, loops, ended = Playback.advance(1.5, 1, 1, false, whole)
	check(position == 2 and ended, "stops at the end")
	position, loops, ended = Playback.advance(1.5, 1, 2, true, whole)
	near(position, 1.5, 1e-9)
	check(loops == 1 and not ended, "looped once")
	position, loops = Playback.advance(0, 5, 1, true, whole)
	near(position, 1, 1e-9)
	equal(loops, 2, "a long step can loop more than once")

	local span = Playback.regions(10, 2, 8, 4, 6)
	check(span.first == 2 and span.last == 8 and span.loopFirst == 4 and span.loopLast == 6)
	position, loops = Playback.advance(5.5, 1, 1, true, span)
	near(position, 4.5, 1e-9)
	equal(loops, 1)
	span = Playback.regions(10, 0, 60000, 0, 60000)
	check(span.first == 0 and span.last == 10 and span.loopLast == 10, "default regions mean everything")
	span = Playback.regions(10, 3, 3, 5, 5)
	check(span.first == 0 and span.last == 10 and span.loopFirst == 0, "empty regions are ignored")

	position, loops, ended = Playback.advance(0.5, 1, -1, false, whole)
	check(position == 0 and ended, "backwards to the start")
end)

-- ------------------------------------------------------------ in a running session

local Engine = load("sim/lib/engine/init.luau")

local function launch(options)
	local session = Engine.launch(options or {})
	session:clearCloud()
	return session
end

local function addAna(session, extra)
	local options = { name = "Ana", userId = 101, friends = { 102, 500 } }
	for name, value in extra or {} do
		options[name] = value
	end
	return session:addClient(options)
end

local function addBen(session, extra)
	local options = { name = "Ben", userId = 102, friends = {} }
	for name, value in extra or {} do
		options[name] = value
	end
	return session:addClient(options)
end

local function service(peer, name)
	return peer.game:GetService(name)
end

-- Runs callback and checks that it raises an error with this text in it. Works across yields.
local function fails(expected, callback, ...)
	local ok, message = pcall(callback, ...)
	check(not ok, `expected the error "{expected}", but nothing failed`)
	check(
		string.find(tostring(message), expected, 1, true),
		`expected the error "{expected}", got "{message}"`
	)
end

local function noErrors(session)
	local first = session.errors[1]
	check(not first, first and `{first.peer}: {first.message}\n{first.trace}`)
end

local function warned(session, text)
	for _, warning in session.warnings do
		if string.find(warning.message, text, 1, true) then
			return true
		end
	end
	return false
end

-- ------------------------------------------------------------ data stores

test("DataStoreService saves, loads and keeps versions", function()
	local session = launch()
	session.server:exec(function(env)
		local DataStoreService = env.game:GetService("DataStoreService")
		local store = DataStoreService:GetDataStore("Players")
		check(store == DataStoreService:GetDataStore("Players"), "the same store is the same object")
		check(store ~= DataStoreService:GetDataStore("Players", "other scope"))

		local value, info = store:GetAsync("ana")
		check(value == nil and info == nil, "nothing saved yet")

		local data = { coins = 5, items = { "red", "blue" } }
		local first = store:SetAsync("ana", data, { 101 })
		equal(type(first), "string", "SetAsync returns the version")
		data.coins = 99
		value, info = store:GetAsync("ana")
		equal(value.coins, 5, "a saved value does not change afterwards")
		equal(info.Version, first)
		equal(info:GetUserIds()[1], 101)
		equal(type(info), "userdata", "key info is an object, not a table")
		value.coins = 77
		equal(store:GetAsync("ana").coins, 5, "a loaded value is a copy")

		local seen
		local updated, updatedInfo = store:UpdateAsync("ana", function(old, oldInfo)
			seen = oldInfo.Version
			old.coins += 1
			return old, oldInfo:GetUserIds(), { build = "7" }
		end)
		equal(seen, first)
		equal(updated.coins, 6)
		equal(updatedInfo:GetMetadata().build, "7")
		equal(
			store:UpdateAsync("ana", function()
				return nil
			end),
			nil,
			"nil cancels the update"
		)
		equal(store:GetAsync("ana").coins, 6)

		local options = env.Instance.new("DataStoreSetOptions")
		options:SetMetadata({ from = "test" })
		store:SetAsync("options", 1, nil, options)
		local _, optionsInfo = store:GetAsync("options")
		equal(optionsInfo:GetMetadata().from, "test")

		equal(store:IncrementAsync("visits"), 1)
		equal(store:IncrementAsync("visits", 4), 5)
		equal(store:RemoveAsync("visits"), 5, "RemoveAsync returns the old value")
		equal(store:GetAsync("visits"), nil)
	end)

	session.epoch += 3700 -- one version is kept per hour
	session:run(5)
	session.server:exec(function(env)
		local DataStoreService = env.game:GetService("DataStoreService")
		local store = DataStoreService:GetDataStore("Players")
		store:SetAsync("ana", { coins = 100 })
		local pages = store:ListVersionsAsync("ana", env.Enum.SortDirection.Descending)
		local versions = pages:GetCurrentPage()
		equal(#versions, 2)
		check(pages.IsFinished and not versions[1].IsDeleted)
		equal(store:GetVersionAsync("ana", versions[2].Version).coins, 6)
		equal(store:GetVersionAtTimeAsync("ana", versions[2].CreatedTime + 1000).coins, 6)
		fails("not valid", store.GetVersionAsync, store, "ana", "no such version")
		fails("No pages to advance to", pages.AdvanceToNextPageAsync, pages)

		local names = {}
		local keyPages = store:ListKeysAsync("", 2, "")
		while true do
			for _, key in keyPages:GetCurrentPage() do
				table.insert(names, key.KeyName)
			end
			if keyPages.IsFinished then
				break
			end
			keyPages:AdvanceToNextPageAsync()
		end
		equal(table.concat(names, " "), "ana options visits")
		equal(#store:ListKeysAsync("", 0, "", true):GetCurrentPage(), 2, "without the deleted key")
		equal(DataStoreService:ListDataStoresAsync("Pl", 0, ""):GetCurrentPage()[1].DataStoreName, "Players")
	end)
	noErrors(session)

	Engine.launch({}).server:exec(function(env)
		local store = env.game:GetService("DataStoreService"):GetDataStore("Players")
		equal(store:GetAsync("ana").coins, 100, "the next session finds it")
	end)
end)

test("DataStoreService refuses what Roblox refuses", function()
	local session = launch()
	session.server:exec(function(env)
		local DataStoreService = env.game:GetService("DataStoreService")
		local store = DataStoreService:GetDataStore("Rules")
		fails(
			"104: Cannot store Dictionary in data store",
			store.SetAsync,
			store,
			"a",
			{ part = env.workspace }
		)
		fails("104: Cannot store function in data store", store.SetAsync, store, "a", function() end)
		fails("104", store.SetAsync, store, "a", { position = env.Vector3.new() })
		fails("104", store.SetAsync, store, "a", "\255")
		fails("103: nil", store.SetAsync, store, "a")
		fails("105: Serialized value exceeds", store.SetAsync, store, "a", string.rep("x", 4194304))
		fails("101: Key name can't be empty", store.GetAsync, store, "")
		fails("102: Key name exceeds", store.GetAsync, store, string.rep("k", 51))
		fails("DataStore name", DataStoreService.GetDataStore, DataStoreService, "")
		fails("511: Metadata", function()
			env.Instance.new("DataStoreSetOptions"):SetMetadata({ note = string.rep("x", 251) })
		end)
		fails("Callbacks cannot yield", store.UpdateAsync, store, "a", function()
			env.task.wait()
			return 1
		end)
		store:SetAsync("text", "hello")
		fails("not an integer", store.IncrementAsync, store, "text", 1)
	end)
	local ana = addAna(session)
	ana:exec(function(env)
		local DataStoreService = env.game:GetService("DataStoreService")
		fails("can't be accessed from client", DataStoreService.GetDataStore, DataStoreService, "Rules")
	end)
	noErrors(session)
end)

test("DataStoreService can fail like Roblox does", function()
	local function firstError(options, api)
		local session = launch(options)
		return session.server:exec(function(env)
			local store = env.game:GetService("DataStoreService"):GetDataStore("Any")
			local ok, message = pcall(store[api or "GetAsync"], store, "key", if api then 1 else nil)
			return if ok then nil else message
		end)
	end
	local denied = "403: Cannot write to DataStore from studio if API access is not enabled."
	check(string.find(firstError({ studio = true, dataStore = { fail = true } }), denied, 1, true))
	check(
		string.find(
			firstError({ studio = false, dataStore = { fail = true } }),
			"502: API Services rejected",
			1,
			true
		)
	)
	check(string.find(firstError({ dataStore = { fail = "my text" } }), "my text", 1, true))
	fails("You must publish this place", firstError, { studio = true, dataStore = { fail = "unpublished" } })

	local onlyWrites = {
		fail = function(request)
			return request.api == "SetAsync" and request.key == "key"
		end,
	}
	equal(firstError({ dataStore = onlyWrites }), nil, "reading works")
	check(firstError({ dataStore = onlyWrites }, "SetAsync"), "writing does not")
end)

test("DataStoreService slows down and drops requests over the limit", function()
	local session = launch()
	local store = service(session.server, "DataStoreService"):GetDataStore("Busy")
	local done, dropped = 0, 0
	for index = 1, 200 do
		session.server:spawn(function()
			local ok, message = pcall(store.SetAsync, store, `key{index}`, index)
			done += 1
			if not ok then
				check(string.find(message, "302: SetAsync request dropped", 1, true), message)
				dropped += 1
			end
		end)
	end
	session:run(1)
	check(done < 200, "some requests have to wait")
	check(dropped > 0 and warned(session, "DataStore request was added to queue"))
	check(session:runUntil(function()
		return done == 200
	end, 120))
	local budget = service(session.server, "DataStoreService")
	session:run(60)
	local Enum = session.server:exec(function(env)
		return env.Enum
	end)
	check(budget:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardWrite) > 0)
	noErrors(session)
end)

test("two servers update one key without losing anything", function()
	local first, second = launch({ jobId = "one" }), Engine.launch({ jobId = "two" })
	local finished = 0
	for _, session in { first, second } do
		session.server:spawn(function(env)
			local store = env.game:GetService("DataStoreService"):GetDataStore("Race")
			for _ = 1, 5 do
				store:UpdateAsync("count", function(old)
					return (old or 0) + 1
				end)
			end
			finished += 1
		end)
	end
	for _ = 1, 300 do
		first:run(0.05)
		second:run(0.05)
	end
	equal(finished, 2)
	first.server:exec(function(env)
		equal(env.game:GetService("DataStoreService"):GetDataStore("Race"):GetAsync("count"), 10)
	end)
	noErrors(first)
	noErrors(second)
end)

test("OrderedDataStore sorts and pages", function()
	local session = launch()
	session.server:exec(function(env)
		local DataStoreService = env.game:GetService("DataStoreService")
		local best = DataStoreService:GetOrderedDataStore("Best")
		for name, score in { ana = 30, ben = 28, cleo = 41, dan = 35 } do
			best:SetAsync(name, score)
		end
		local pages = best:GetSortedAsync(true, 3)
		local page = pages:GetCurrentPage()
		equal(#page, 3)
		check(page[1].key == "ben" and page[1].value == 28 and page[3].key == "dan")
		check(not pages.IsFinished)
		pages:AdvanceToNextPageAsync()
		equal(pages:GetCurrentPage()[1].key, "cleo")
		check(pages.IsFinished)
		equal(#best:GetSortedAsync(false, 10, 29, 35):GetCurrentPage(), 2, "between 29 and 35")
		equal(best:BatchGetAsync({ "ana", "nobody" }).ana.value, 30)
		fails("only integers", best.SetAsync, best, "ana", 1.5)
		fails("only integers", best.SetAsync, best, "ana", { 1 })
		fails("PageSize", best.GetSortedAsync, best, true, 101)
		local value, info = best:GetAsync("ana")
		check(value == 30 and info == nil, "ordered stores have no key info")
	end)
	noErrors(session)
end)

-- ------------------------------------------------------------ memory stores and messages

test("MemoryStoreService hash maps", function()
	local session = launch()
	session.server:exec(function(env)
		local MemoryStoreService = env.game:GetService("MemoryStoreService")
		local rooms = MemoryStoreService:GetHashMap("Rooms")
		equal(rooms:GetAsync("ABCD"), nil)
		rooms:SetAsync("ABCD", { host = 101 }, 60)
		equal(rooms:GetAsync("ABCD").host, 101)
		equal(
			rooms:UpdateAsync("ABCD", function(old)
				old.players = 2
				return old
			end, 60).players,
			2
		)
		equal(
			rooms:UpdateAsync("ABCD", function()
				return nil
			end, 60),
			nil,
			"nil cancels"
		)
		rooms:SetAsync("EFGH", 1, 1000)
		local listed = 0
		local pages = rooms:ListItemsAsync(200)
		for _, item in pages:GetCurrentPage() do
			listed += 1
			check(item.key == "ABCD" or item.key == "EFGH")
		end
		equal(listed, 2)
	end)
	session:run(61)
	session.server:exec(function(env)
		local rooms = env.game:GetService("MemoryStoreService"):GetHashMap("Rooms")
		equal(rooms:GetAsync("ABCD"), nil, "expired")
		rooms:RemoveAsync("EFGH")
		equal(rooms:GetAsync("EFGH"), nil)

		fails("expiration", rooms.SetAsync, rooms, "ABCD", 1, 3888001)
		fails("ItemValueSizeTooLarge", rooms.SetAsync, rooms, "ABCD", string.rep("x", 33000), 1)
		fails("InvalidRequest", rooms.SetAsync, rooms, string.rep("k", 129), 1, 1)
		fails("InvalidRequest", rooms.ListItemsAsync, rooms, 201)
	end)
	local ana = addAna(session)
	ana:exec(function(env)
		local MemoryStoreService = env.game:GetService("MemoryStoreService")
		fails("must be called from server", MemoryStoreService.GetHashMap, MemoryStoreService, "Rooms")
	end)
	noErrors(session)
end)

test("MemoryStoreService sorted maps, queues and counters", function()
	local session = launch()
	session.server:exec(function(env)
		local MemoryStoreService = env.game:GetService("MemoryStoreService")
		local board = MemoryStoreService:GetSortedMap("Board")
		for name, strokes in { ana = 31, ben = 28, cleo = 35 } do
			board:SetAsync(name, { strokes = strokes }, 600, strokes)
		end
		local top = board:GetRangeAsync(env.Enum.SortDirection.Ascending, 2)
		equal(#top, 2)
		check(top[1].key == "ben" and top[1].value.strokes == 28 and top[2].key == "ana")
		equal(
			#board:GetRangeAsync(env.Enum.SortDirection.Descending, 10, { sortKey = 31 }),
			1,
			"worse than 31"
		)
		local value, sortKey = board:GetAsync("cleo")
		check(value.strokes == 35 and sortKey == 35)
		equal(board:GetSizeAsync(), 3)

		local queue = MemoryStoreService:GetQueue("Waiting", 30)
		queue:AddAsync("first", 60)
		queue:AddAsync("important", 60, 5)
		local items, readId = queue:ReadAsync(2, false, 0)
		check(items[1] == "important" and items[2] == "first")
		equal(#queue:ReadAsync(1, false, 0), 0, "invisible while someone works on them")
		queue:RemoveAsync(readId)
		env.task.wait(31)
		equal(queue:GetSizeAsync(), 0)
	end)
	noErrors(session)
end)

test("MemoryStoreService can be down", function()
	local session = launch({ memoryStore = { fail = true } })
	session.server:exec(function(env)
		local map = env.game:GetService("MemoryStoreService"):GetHashMap("Rooms")
		fails("InternalError", map.GetAsync, map, "a")
		session.options.memoryStore.fail = "unpublished"
		fails("UnpublishedPlace", map.GetAsync, map, "a")
		session.options.memoryStore.fail = nil
		equal(map:GetAsync("a"), nil, "works again")
	end)
end)

test("MessagingService reaches every server", function()
	local first, second = launch(), Engine.launch({})
	local received = {}
	local connection
	second.server:exec(function(env)
		connection = env.game:GetService("MessagingService"):SubscribeAsync("rooms", function(message)
			table.insert(received, message)
		end)
	end)
	first.server:exec(function(env)
		local MessagingService = env.game:GetService("MessagingService")
		MessagingService:PublishAsync("rooms", { code = "ABCD" })
		fails(
			"less than 1024 bytes",
			MessagingService.PublishAsync,
			MessagingService,
			"rooms",
			string.rep("x", 1025)
		)
	end)
	second:run(3)
	equal(#received, 1)
	equal(received[1].Data.code, "ABCD")
	equal(type(received[1].Sent), "number")

	check(connection.Connected)
	connection:Disconnect()
	first.server:exec(function(env)
		env.game:GetService("MessagingService"):PublishAsync("rooms", "again")
		first.options.messaging = { fail = true }
		local MessagingService = env.game:GetService("MessagingService")
		fails("HTTP 500", MessagingService.PublishAsync, MessagingService, "rooms", "x")
	end)
	second:run(3)
	equal(#received, 1, "disconnected")
end)

-- ------------------------------------------------------------ friends, invites, parties

test("friends, names and thumbnails", function()
	local session = launch({
		people = {
			[500] = { name = "Ola", displayName = "Ola N", online = true, placeId = 1, jobId = "elsewhere" },
		},
	})
	local ana, ben = addAna(session), addBen(session)
	session:run(1)
	ana:exec(function(env)
		local Players = env.game:GetService("Players")
		local me = Players.LocalPlayer
		check(me:IsFriendsWithAsync(102) and not me:IsFriendsWithAsync(999))
		local online = me:GetFriendsOnlineAsync(10)
		equal(#online, 2)
		equal(online[2].DisplayName, "Ola N")
		equal(online[2].GameId, "elsewhere")
		equal(me:GetFriendsInServerAsync()[1], Players:GetPlayerByUserId(102))
		equal(#me:GetFriendsInUniverseAsync(), 2)
		equal(#me:GetFriendsWhoPlayedAsync(), 1, "Ola never played")

		equal(#Players:GetFriendsAsync(101):GetCurrentPage(), 2)
		equal(Players:GetNameFromUserIdAsync(500), "Ola")
		equal(Players:GetUserIdFromNameAsync("ola"), 500, "names ignore upper and lower case")
		fails("Unknown user", Players.GetNameFromUserIdAsync, Players, 12345)
		local image, ready = Players:GetUserThumbnailAsync(
			101,
			env.Enum.ThumbnailType.HeadShot,
			env.Enum.ThumbnailSize.Size150x150
		)
		check(ready and string.find(image, "rbxthumb://type=AvatarHeadShot&id=101", 1, true), image)
		local other = Players:GetPlayerByUserId(102)
		fails("local player", other.GetFriendsOnlineAsync, other, 10)

		session.options.friends = { fail = true }
		fails("HTTP 500", me.IsFriendsWithAsync, me, 102)
	end)
	noErrors(session)
end)

test("UserService names many users at once", function()
	local session = launch({ people = { [500] = { name = "Ola", displayName = "Ola N" } } })
	addAna(session)
	session:run(0.1)
	session.server:exec(function(env)
		local UserService = env.game:GetService("UserService")
		local infos = UserService:GetUserInfosByUserIdsAsync({ 500, 12345, 101 })
		equal(#infos, 2, "nobody has the id 12345")
		check(infos[1].Id == 101 and infos[1].Username == "Ana" and infos[1].DisplayName == "Ana")
		check(infos[2].Id == 500 and infos[2].DisplayName == "Ola N")
		equal(UserService:GetUserFromGlobalUserIdAsync(500).Id, 500)
		fails("not a number", UserService.GetUserInfosByUserIdsAsync, UserService, { "Ana" })

		local many = table.create(248, 101)
		fails("HTTP 429", UserService.GetUserInfosByUserIdsAsync, UserService, many)
		session.options.friends = { fail = true }
	end)
	session:run(60)
	session.server:exec(function(env)
		local UserService = env.game:GetService("UserService")
		fails("HTTP 500", UserService.GetUserInfosByUserIdsAsync, UserService, { 101 })
	end)
	noErrors(session)
end)

test("a new friendship is announced to both", function()
	local session = launch()
	local ana, ben = addAna(session, { friends = {} }), addBen(session)
	session:run(1)
	local heard = {}
	ana:exec(function(env)
		local StarterGui = env.game:GetService("StarterGui")
		StarterGui:GetCore("PlayerFriendedEvent").Event:Connect(function(player)
			table.insert(heard, player.Name)
		end)
		StarterGui:SetCore("PromptSendFriendRequest", env.game:GetService("Players"):GetPlayerByUserId(102))
	end)
	local asked = session.friendRequests[1]
	check(asked.from == 101 and asked.to == 102 and asked.kind == "request")
	session:setFriends(101, 102, true)
	session:run(0.1)
	equal(heard[1], "Ben")
	ben:exec(function(env)
		check(env.game:GetService("Players").LocalPlayer:IsFriendsWithAsync(101))
	end)
	noErrors(session)
end)

test("SocialService invites and parties", function()
	local session =
		launch({ people = { [500] = { name = "Ola", partyId = "P1", placeId = 1, jobId = "x" } } })
	local ana, ben = addAna(session, { partyId = "P1" }), addBen(session, { partyId = "P1" })
	session:run(1)
	local closed = false
	ana:exec(function(env)
		local SocialService = env.game:GetService("SocialService")
		local me = env.game:GetService("Players").LocalPlayer
		check(SocialService:CanSendGameInviteAsync(me))
		local options = env.Instance.new("ExperienceInviteOptions")
		options.PromptMessage = "Play with me!"
		options.LaunchData = "room=ABCD"
		options.InviteUser = 500
		SocialService.GameInvitePromptClosed:Connect(function(player)
			closed = player == me
		end)
		SocialService:PromptGameInvite(me, options)
		fails("longer than 200", function()
			options.LaunchData = string.rep("x", 201)
		end)
		equal(me.PartyId, "P1")
		equal(#SocialService:GetPlayersByPartyId("P1"), 2)
	end)
	session:run(2)
	check(closed)
	local invite = session.invites[1]
	check(invite.message == "Play with me!" and invite.launchData == "room=ABCD" and invite.inviteUser == 500)
	session.server:exec(function(env)
		local SocialService = env.game:GetService("SocialService")
		equal(#SocialService:GetPartyAsync("P1"), 3, "two here, one on another server")
		local player = env.game:GetService("Players"):GetPlayerByUserId(101)
		fails("from the client", SocialService.PromptGameInvite, SocialService, player)
		ana:setParty("")
		equal(#SocialService:GetPlayersByPartyId("P1"), 1)
	end)
	session.options.social = { fail = true }
	ben:exec(function(env)
		local SocialService = env.game:GetService("SocialService")
		fails(
			"HTTP 500",
			SocialService.CanSendGameInviteAsync,
			SocialService,
			env.game:GetService("Players").LocalPlayer
		)
	end)
	noErrors(session)
end)

test("TeleportService sends players away", function()
	local session = launch({ studio = false, placeId = 700, gameId = 7 })
	local ana = addAna(session)
	addBen(session)
	session:run(1)
	local states = {}
	ana:exec(function(env)
		env.game:GetService("Players").LocalPlayer.OnTeleport:Connect(function(state, placeId)
			table.insert(states, `{state.Name} {placeId}`)
		end)
	end)
	session.server:exec(function(env)
		local TeleportService = env.game:GetService("TeleportService")
		local Players = env.game:GetService("Players")
		local code, serverId = TeleportService:ReserveServerAsync(700)
		check(code ~= "" and serverId ~= "")
		local options = env.Instance.new("TeleportOptions")
		options.ReservedServerId = serverId
		options:SetTeleportData({ room = "ABCD" })
		local result = TeleportService:TeleportAsync(700, Players:GetPlayers(), options)
		equal(result.PrivateServerId, serverId)
		fails("Players empty", TeleportService.TeleportAsync, TeleportService, 700, {})
		options.ServerInstanceId = "job"
		fails(
			"Incompatible Parameters",
			TeleportService.TeleportAsync,
			TeleportService,
			700,
			Players:GetPlayers(),
			options
		)
	end)
	session:run(3)
	equal(#session.clients, 0, "everybody left")
	equal(states[1], "RequestedFromServer 700")
	local trip = session.teleports[1]
	equal(#trip.userIds, 2)

	local other = Engine.launch({ placeId = trip.placeId, privateServerId = trip.privateServerId })
	other:addClient({ name = "Ana", userId = 101, joinData = trip.joinData }):exec(function(env)
		local TeleportService = env.game:GetService("TeleportService")
		local _, data = TeleportService.LocalPlayerArrivedFromTeleport:Wait()
		equal(data.room, "ABCD")
		equal(TeleportService:GetLocalPlayerTeleportData().room, "ABCD")
	end)
	other.server:exec(function(env)
		local player = env.game:GetService("Players"):GetPlayerByUserId(101)
		local data = player:GetJoinData()
		equal(data.TeleportData.room, "ABCD")
		equal(data.SourcePlaceId, 700)
	end)
	noErrors(session)
	noErrors(other)
end)

test("TeleportService can fail", function()
	local session = launch({ studio = true, teleport = { initFailed = "GameFull" } })
	local ana = addAna(session)
	session:run(1)
	local results = {}
	for _, peer in { session.server, ana } do
		peer:exec(function(env)
			env.game:GetService("TeleportService").TeleportInitFailed:Connect(function(player, result)
				table.insert(results, `{player.Name} {result.Name}`)
			end)
		end)
	end
	session.server:exec(function(env)
		local TeleportService = env.game:GetService("TeleportService")
		local players = env.game:GetService("Players"):GetPlayers()
		TeleportService:TeleportAsync(1, players)
		fails("does not work in Studio", TeleportService.GetPlayerPlaceInstanceAsync, TeleportService, 101)
		session.options.teleport.fail = true
		fails("HTTP 500", TeleportService.TeleportAsync, TeleportService, 1, players)
	end)
	session:run(3)
	equal(table.concat(results, ", "), "Ana GameFull, Ana GameFull")
	equal(#session.clients, 1, "still here")
	noErrors(session)
end)

test("StarterGui core calls", function()
	local session = launch()
	local ana = addAna(session)
	ana:exec(function(env)
		local StarterGui = env.game:GetService("StarterGui")
		fails(
			"SetCore: ResetButtonCallback has not been registered by the CoreScripts",
			StarterGui.SetCore,
			StarterGui,
			"ResetButtonCallback",
			false
		)
		env.task.wait(1)
		StarterGui:SetCore("ResetButtonCallback", false)
		equal(StarterGui:GetCore("ResetButtonCallback"), false)
		fails("has not been registered", StarterGui.SetCore, StarterGui, "NoSuchThing", 1)
		fails("has not been registered", StarterGui.GetCore, StarterGui, "NoSuchThing")
		fails("expects a UDim2", StarterGui.SetCore, StarterGui, "ChatWindowSize", 5)
		StarterGui:SetCore("SendNotification", { Title = "Hole in one", Text = "Nice!" })
		fails("needs Title", StarterGui.SetCore, StarterGui, "SendNotification", { Text = "Nice!" })
		StarterGui:SetCoreGuiEnabled(env.Enum.CoreGuiType.PlayerList, false)
		check(not StarterGui:GetCoreGuiEnabled(env.Enum.CoreGuiType.PlayerList))
		check(StarterGui:GetCoreGuiEnabled(env.Enum.CoreGuiType.Chat))
	end)
	equal(session.notifications[1].title, "Hole in one")
	session.server:exec(function(env)
		local StarterGui = env.game:GetService("StarterGui")
		fails("from the client", StarterGui.SetCore, StarterGui, "TopbarEnabled", false)
	end)
	noErrors(session)
end)

-- ------------------------------------------------------------ shop, badges, analytics, policy, languages

test("MarketplaceService sells nothing", function()
	local session = launch()
	local ana = addAna(session)
	session:run(1)
	ana:exec(function(env)
		local MarketplaceService = env.game:GetService("MarketplaceService")
		local me = env.game:GetService("Players").LocalPlayer
		equal(MarketplaceService:UserOwnsGamePassAsync(101, 5), false)
		local bought
		MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(_, _, wasPurchased)
			bought = wasPurchased
		end)
		MarketplaceService:PromptGamePassPurchase(me, 5)
		env.task.wait(2)
		equal(bought, false)
		session.options.marketplace = { fail = true }
		fails("HTTP 500", MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, 101, 5)
	end)
	equal(session.purchases[1].id, 5)
	noErrors(session)
end)

test("BadgeService awards once", function()
	local session = launch({ badges = { known = { [9] = { Name = "Ace" }, [8] = { IsEnabled = false } } } })
	addAna(session)
	session:run(1)
	session.server:exec(function(env)
		local BadgeService = env.game:GetService("BadgeService")
		equal(BadgeService:AwardBadgeAsync(101, 9), true)
		equal(BadgeService:AwardBadgeAsync(101, 9), false, "only once")
		check(BadgeService:UserHasBadgeAsync(101, 9))
		equal(BadgeService:GetBadgeInfoAsync(9).Name, "Ace")
		equal(BadgeService:AwardBadgeAsync(101, 8), false, "switched off")
		equal(BadgeService:AwardBadgeAsync(555, 9), false, "not in this server")
		fails("does not exist", BadgeService.AwardBadgeAsync, BadgeService, 101, 7)
		equal(BadgeService:CheckUserBadgesAsync(101, { 7, 8, 9 })[1], 9)
		session.options.badges.fail = true
		fails("HTTP 500", BadgeService.UserHasBadgeAsync, BadgeService, 101, 9)
	end)
	noErrors(session)
end)

test("AnalyticsService records events", function()
	local session = launch()
	local ana = addAna(session)
	session:run(1)
	session.server:exec(function(env)
		local AnalyticsService = env.game:GetService("AnalyticsService")
		local player = env.game:GetService("Players"):GetPlayerByUserId(101)
		AnalyticsService:LogCustomEvent(player, "HoleInOne", 1, {
			[env.Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = "Pirate Bay",
			other = "ignored",
		})
		AnalyticsService:LogOnboardingFunnelStepEvent(player, 1, "Joined")
		AnalyticsService:LogOnboardingFunnelStepEvent(player, 101, "Too far")
		for _ = 1, 300 do
			AnalyticsService:LogCustomEvent(player, "Spam")
		end
	end)
	local first = session.analytics[1]
	check(
		first.eventName == "HoleInOne"
			and first.userId == 101
			and first.customFields.CustomField01 == "Pirate Bay"
	)
	equal(session.analytics[2].step, 1)
	check(warned(session, "custom field other is ignored") and warned(session, "step must be 1 to 100"))
	check(warned(session, "events are dropped") and #session.analytics < 200)
	ana:exec(function(env)
		local AnalyticsService = env.game:GetService("AnalyticsService")
		local me = env.game:GetService("Players").LocalPlayer
		fails("from the server", AnalyticsService.LogCustomEvent, AnalyticsService, me, "Cheat")
	end)
	noErrors(session)
end)

test("PolicyService and LocalizationService", function()
	local session = launch()
	addAna(session, { policy = { IsContentSharingAllowed = false }, locale = "nb-no", country = "NO" })
	local ben = addBen(session)
	session:run(1)
	session.server:exec(function(env)
		local Players = env.game:GetService("Players")
		local ana, benPlayer = Players:GetPlayerByUserId(101), Players:GetPlayerByUserId(102)
		local PolicyService = env.game:GetService("PolicyService")
		equal(PolicyService:GetPolicyInfoForPlayerAsync(ana).IsContentSharingAllowed, false)
		equal(PolicyService:GetPolicyInfoForPlayerAsync(benPlayer).IsContentSharingAllowed, true)

		local LocalizationService = env.game:GetService("LocalizationService")
		equal(LocalizationService:GetCountryRegionForPlayerAsync(ana), "NO")
		local words = env.Instance.new("LocalizationTable")
		words:SetEntries({ { Key = "welcome", Source = "Welcome {1}!", Values = { nb = "Velkommen {1}!" } } })
		words.Parent = LocalizationService
		local translator = LocalizationService:GetTranslatorForPlayerAsync(ana)
		equal(translator:FormatByKey("welcome", { "Ana" }), "Velkommen Ana!")
		equal(
			LocalizationService:GetTranslatorForPlayerAsync(benPlayer):FormatByKey("welcome", { "Ben" }),
			"Welcome Ben!"
		)
		fails("do not contain a translation", translator.FormatByKey, translator, "nothing")

		session.options.policy = { fail = true }
		fails("HTTP 500", PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, ana)
	end)
	ben:exec(function(env)
		local PolicyService = env.game:GetService("PolicyService")
		local ana = env.game:GetService("Players"):GetPlayerByUserId(101)
		fails("non-local player", PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, ana)
	end)
	noErrors(session)
end)

-- ------------------------------------------------------------ ProfileStore, the module that saves our players

local PROFILE_STORE = "src/server/Vendor/ProfileStore/init.luau"
local ITS_OWN_TEST = "tests/vendor/ProfileStoreTest.server.luau" -- from the same authors, see the licence next to it

local function launchWithProfileStore(options, selfTest)
	local scripts = {
		{
			c = "ModuleScript",
			n = "ProfileStore",
			p = { Source = host.readFile(PROFILE_STORE) },
		},
	}
	if selfTest then
		local source = host.readFile(ITS_OWN_TEST)
		table.insert(scripts, { c = "Script", n = "ProfileStoreTest", p = { Source = source } })
	end
	options.placeId, options.gameId = 100, 7
	options.place = { c = "DataModel", k = { { c = "ServerScriptService", k = scripts } } }
	return Engine.launch(options)
end

local function passesItsOwnTests(options)
	local session = launchWithProfileStore(options, true)
	session:clearCloud()
	local result
	check(
		session:runUntil(function()
			for _, line in session.prints do
				result = result or string.match(line.message, "Test complete! .+")
			end
			return result ~= nil
		end, 300),
		"the self test of ProfileStore did not finish"
	)
	check(string.find(result, "FAIL [^=]*= 0"), result)
	noErrors(session)
end

-- Runs several servers side by side until finished() is true.
local function together(sessions, seconds, finished)
	for _ = 1, seconds * 10 do
		for _, session in sessions do
			session:run(0.1)
		end
		if finished() then
			return true
		end
	end
	return false
end

local function openProfile(session)
	local result = {}
	session.server:spawn(function(env)
		local ProfileStore = env.require(env.game.ServerScriptService.ProfileStore)
		result.profile = ProfileStore.New("Players", { coins = 0 }):StartSessionAsync("101")
	end)
	return result
end

if host.exists(PROFILE_STORE) then
	test("ProfileStore passes its own tests: Studio, Studio without API access, live", function()
		passesItsOwnTests({ studio = true })
		passesItsOwnTests({ studio = true, dataStore = { fail = true } })
		passesItsOwnTests({ studio = false })
	end)

	test("ProfileStore keeps a profile on one server at a time", function()
		local first = launchWithProfileStore({ studio = false, jobId = "one", seed = 1 })
		local second = launchWithProfileStore({ studio = false, jobId = "two", seed = 2 })
		first:clearCloud()
		local onFirst = openProfile(first)
		check(together({ first }, 10, function()
			return onFirst.profile ~= nil
		end))
		onFirst.profile.Data.coins = 5

		local onSecond = openProfile(second)
		check(
			together({ first, second }, 60, function()
				return onSecond.profile ~= nil
			end),
			"the second server gets the profile"
		)
		check(not onFirst.profile:IsActive(), "the first server let go")
		equal(onSecond.profile.Data.coins, 5, "and saved before")

		onSecond.profile.Data.coins = 7
		local third = launchWithProfileStore({ studio = false, jobId = "three", seed = 3 })
		local onThird = openProfile(third)
		check(
			together({ third }, 120, function()
				return onThird.profile ~= nil
			end),
			"a crashed server loses its lock"
		)
		equal(onThird.profile.Data.coins, 5, "what was saved last")
		noErrors(first)
		noErrors(second)
		noErrors(third)
	end)
else
	print(`  skip  ProfileStore: {PROFILE_STORE} is not there`)
end

-- ------------------------------------------------------------ text and chat

test("TextService measures and filters", function()
	local session = launch({ blockedWords = { "bogus" } })
	addAna(session)
	session:run(1)
	session.server:exec(function(env)
		local TextService = env.game:GetService("TextService")
		local everything = env.Vector2.new(math.huge, math.huge)
		local short = TextService:GetTextSize("Hole 1", 20, env.Enum.Font.SourceSans, everything)
		local long = TextService:GetTextSize("Hole 1 of 18", 20, env.Enum.Font.SourceSans, everything)
		check(short.X > 20 and long.X > short.X and short.Y == long.Y, `{short} {long}`)
		local params = env.Instance.new("GetTextBoundsParams")
		params.Text, params.Size, params.Width = "one two three four five six", 20, 80
		params.Font = env.Font.fromEnum(env.Enum.Font.SourceSans)
		local wrapped = TextService:GetTextBoundsAsync(params)
		check(wrapped.X <= 80 and wrapped.Y >= 40, `{wrapped}`)

		local result = TextService:FilterStringAsync("a bogus name", 101)
		equal(result:GetNonChatStringForBroadcastAsync(), "a ##### name")
		equal(result:GetNonChatStringForUserAsync(101), "a ##### name")
		fails("not online", TextService.FilterStringAsync, TextService, "hello", 555)
		session.options.text = { fail = true }
		fails("internal error", TextService.FilterStringAsync, TextService, "hello", 101)
	end)
	noErrors(session)
end)

test("TextChatService carries messages between players", function()
	local session = launch({ blockedWords = { "bogus" } })
	local ana, ben = addAna(session), addBen(session)
	session:run(1)
	local heard = {}
	ben:exec(function(env)
		local TextChatService = env.game:GetService("TextChatService")
		local channel = TextChatService:WaitForChild("TextChannels"):WaitForChild("RBXGeneral")
		channel.MessageReceived:Connect(function(message)
			table.insert(heard, `{message.PrefixText} {message.Text} {message.TextSource.UserId}`)
		end)
		TextChatService.OnIncomingMessage = function(message)
			local properties = env.Instance.new("TextChatMessageProperties")
			properties.PrefixText = "[Golfer] " .. message.PrefixText
			return properties
		end
	end)
	ana:chat("what a bogus shot")
	session:run(1)
	equal(heard[1], "[Golfer] Ana: what a ##### shot 101")
	equal(#session.chatLog, 2, "both see it")

	ana:exec(function(env)
		local TextChannels = env.game:GetService("TextChatService").TextChannels
		TextChannels.RBXGeneral:DisplaySystemMessage("Hole 3 begins", "")
		equal(session.chatLog[3].text, "Hole 3 begins")
		check(session.chatLog[3].system)
		local refused = TextChannels.RBXSystem:SendAsync("hello", "")
		equal(refused.Status, env.Enum.TextChatMessageStatus.InvalidTextChannelPermissions)
		session.options.chat = { fail = true }
		local failed = TextChannels.RBXGeneral:SendAsync("hello", "")
		equal(failed.Status, env.Enum.TextChatMessageStatus.TextFilterFailed)
	end)
	equal(#session.chatLog, 3, "neither of the two was shown")
	noErrors(session)
end)

test("TextChatService: a place that makes its own channels", function()
	local place = {
		c = "DataModel",
		k = {
			{
				c = "TextChatService",
				p = { CreateDefaultTextChannels = false },
				k = { { c = "TextChannel", n = "Clubhouse" } },
			},
		},
	}
	local session = launch({ place = place })
	local ana = addAna(session)
	session:run(1)
	ana:exec(function(env)
		local TextChatService = env.game:GetService("TextChatService")
		check(not TextChatService:FindFirstChild("TextChannels"), "no default channels")
		check(TextChatService:FindFirstChild("Clubhouse"))
	end)
	noErrors(session)
end)

test("TextChatService commands and players without chat", function()
	local session = launch()
	local ana = addAna(session)
	addBen(session, { canChat = false })
	local triggered = {}
	session.server:exec(function(env)
		local TextChatService = env.game:GetService("TextChatService")
		local command = env.Instance.new("TextChatCommand")
		command.PrimaryAlias = "/skip"
		command.Triggered:Connect(function(source, text)
			table.insert(triggered, `{source.UserId} {text}`)
		end)
		command.Parent = TextChatService
	end)
	session:run(1)
	ana:chat("/skip this hole")
	session:run(1)
	equal(triggered[1], "101 /skip this hole")
	equal(#session.chatLog, 0, "commands are not shown")
	session.server:exec(function(env)
		local TextChatService = env.game:GetService("TextChatService")
		check(TextChatService:CanUserChatAsync(101))
		check(not TextChatService:CanUserChatAsync(102))
	end)
	noErrors(session)
end)

test("TextChatService keeps chat groups apart", function()
	local session = launch({ studio = false })
	local ana = addAna(session, { chatGroups = { "9-12" } })
	addBen(session, { chatGroups = { "9-12", "13-15" } })
	session:addClient({ name = "Cleo", userId = 103, chatGroups = { "13-15" } })
	session:run(1)
	session.server:exec(function(env)
		local TextChatService = env.game:GetService("TextChatService")
		check(TextChatService:CanUsersChatAsync(101, 102) and TextChatService:CanUsersChatAsync(102, 103))
		check(not TextChatService:CanUsersChatAsync(101, 103))
		equal(#TextChatService:CanUsersDirectChatAsync(102, { 101, 103, 555 }), 2)
		local Players = env.game:GetService("Players")
		local groups = TextChatService:GetChatGroupsAsync({ Players:GetPlayerByUserId(102) })
		equal(table.concat(groups[1], " "), "9-12 13-15")
	end)
	ana:chat("hello")
	session:run(1)
	local readers = {}
	for _, entry in session.chatLog do
		table.insert(readers, entry.peer.name)
	end
	table.sort(readers)
	equal(table.concat(readers, " "), "Ana Ben")
	noErrors(session)
end)

-- ------------------------------------------------------------ assets and the player's device

test("ContentProvider preloads and reports what is missing", function()
	local session = launch({
		badAssets = { "rbxassetid://13" },
		slowAssets = { "rbxassetid://14" },
		assetLatency = 0.2,
	})
	local ana = addAna(session)
	ana:exec(function(env)
		local sound = env.Instance.new("Sound")
		sound.SoundId = "rbxassetid://13"
		local picture = env.Instance.new("Decal")
		picture.Texture = "rbxassetid://7"
		picture.Parent = sound
		local status = {}
		local before = session.now
		local list = { sound, "rbxassetid://8", "rbxassetid://14" }
		env.game:GetService("ContentProvider"):PreloadAsync(list, function(id, result)
			status[id] = result.Name
		end)
		check(session.now - before > 0.19, "takes time")
		env.task.wait()
		equal(status["rbxassetid://13"], "Failure")
		equal(status["rbxassetid://7"], "Success")
		equal(status["rbxassetid://8"], "Success")
		equal(status["rbxassetid://14"], "TimedOut")
		local again = session.now
		env.game:GetService("ContentProvider"):PreloadAsync({ "rbxassetid://8" })
		check(session.now - again < 0.1, "loaded already")
	end)
	check(warned(session, "Failed to load rbxassetid://13"))
	noErrors(session)
end)

test("AssetService: facts about sounds, surfaces from pictures", function()
	local session = launch({ badAssets = { 13 }, assetLengths = { ["rbxassetid://7"] = 120 } })
	local ana = addAna(session)
	ana:exec(function(env)
		local AssetService = env.game:GetService("AssetService")
		local rows = AssetService:GetAudioMetadataAsync({ 7, "rbxassetid://13" })
		check(rows[1].AssetId == "7" and rows[1].Duration == 120 and rows[1].Title ~= nil)
		check(rows[2].AssetId == "13" and rows[2].Title == nil, "missing sounds have no more than an id")
		fails("at most 30", AssetService.GetAudioMetadataAsync, AssetService, table.create(31, 7))

		local create = AssetService.CreateSurfaceAppearanceAsync
		local surface = create(AssetService, { ColorMap = env.Content.fromUri("rbxassetid://7") })
		equal(surface.ClassName, "SurfaceAppearance")
		equal(surface.ColorMapContent.Uri, "rbxassetid://7")
		equal(surface.Parent, nil)
		fails("not a Content", create, AssetService, { ColorMap = "rbxassetid://7" })
		session.options.assets = { fail = true }
		fails("HTTP 500", create, AssetService, {})
	end)
	noErrors(session)
end)

test("UserSettings: what a player chose in the menu of Roblox", function()
	local session = launch()
	local ana = addAna(session, {
		gameSettings = { MouseSensitivity = 2.5, SavedQualityLevel = "QualityLevel3", CameraYInverted = true },
	})
	local ben = addBen(session)
	local function settingsOf(env)
		return env.UserSettings():GetService("UserGameSettings")
	end
	ana:exec(function(env)
		local settings = settingsOf(env)
		equal(settings.MouseSensitivity, 2.5)
		equal(settings.SavedQualityLevel, env.Enum.SavedQualitySetting.QualityLevel3)
		equal(settings:GetCameraYInvertValue(), -1)
		check(settings:InStudioMode() and not settings:InFullScreen())
		fails("not a valid Service name", env.UserSettings().GetService, env.UserSettings(), "Players")
	end)
	ben:exec(function(env)
		equal(settingsOf(env).MouseSensitivity, 1)
		equal(settingsOf(env).SavedQualityLevel, env.Enum.SavedQualitySetting.Automatic)
		equal(settingsOf(env):GetCameraYInvertValue(), 1)
	end)
	noErrors(session)
end)

test("GuiService tells the player's settings", function()
	local session = launch()
	local ana = addAna(session, { reducedMotion = true, preferredTextSize = "Large" })
	session:run(1)
	local changed = {}
	ana:exec(function(env)
		local GuiService = env.game:GetService("GuiService")
		check(GuiService.ReducedMotionEnabled)
		equal(GuiService.PreferredTextSize, env.Enum.PreferredTextSize.Large)
		equal(GuiService.PreferredTransparency, 1)
		check(not GuiService:IsTenFootInterface())
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
			table.insert(changed, GuiService.ReducedMotionEnabled)
		end)
		GuiService.MenuOpened:Connect(function()
			table.insert(changed, "menu")
		end)
		equal(GuiService.ViewportDisplaySize, env.Enum.DisplaySize.Medium)
		GuiService:GetPropertyChangedSignal("ViewportDisplaySize"):Connect(function()
			table.insert(changed, GuiService.ViewportDisplaySize.Name)
		end)
	end)
	ana:setAccessibility({ reducedMotion = false })
	ana:openMenu(true)
	session:run(0.1)
	check(changed[1] == false and changed[2] == "menu")
	ana.options.viewport = { 844, 390 } -- a small window
	session:run(0.1)
	equal(changed[3], "Small")
	session.server:exec(function(env)
		local GuiService = env.game:GetService("GuiService")
		fails("from the client", GuiService.SendNotification, GuiService, { Title = "Hi", Text = "there" })
	end)
	noErrors(session)
end)

test("haptics and VR", function()
	local session = launch()
	local ana, ben = addAna(session, { input = "Gamepad" }), addBen(session)
	session:run(1)
	local ended = 0
	for _, client in { ana, ben } do
		client:exec(function(env)
			local effect = env.Instance.new("HapticEffect")
			effect.Type = env.Enum.HapticEffectType.GameplayCollision
			effect.Parent = env.workspace
			effect.Ended:Connect(function()
				ended += 1
			end)
			effect:Play()
			fails("not Custom", effect.SetWaveformKeys, effect, {})
			local HapticService = env.game:GetService("HapticService")
			local Gamepad1 = env.Enum.UserInputType.Gamepad1
			equal(HapticService:IsVibrationSupported(Gamepad1), client == ana)
			equal(env.game:GetService("VRService").VREnabled, false)
		end)
	end
	session:run(1)
	equal(#session.hapticLog, 1, "only the gamepad shakes")
	check(session.hapticLog[1].kind == "GameplayCollision" and session.hapticLog[1].peer == ana)
	equal(ended, 2)
	noErrors(session)
end)

-- ------------------------------------------------------------ sound, particles, animation

local SPLASH = "rbxasset://sounds/impact_water.mp3"

test("Sound plays on virtual time", function()
	local session = launch({ assetLengths = { ["rbxassetid://5"] = 3 } })
	local ana = addAna(session)
	session:run(1)
	local events = {}
	local sound
	ana:exec(function(env)
		sound = env.Instance.new("Sound")
		sound.Name = "Music"
		sound.SoundId = "rbxassetid://5"
		check(not sound.IsLoaded and sound.TimeLength == 0)
		sound.Parent = env.game:GetService("SoundService")
		for _, name in { "Played", "Paused", "Resumed", "Stopped", "Ended", "DidLoop" } do
			sound[name]:Connect(function()
				table.insert(events, name)
			end)
		end
		sound:Play()
		check(sound.IsPlaying and sound.Playing)
		sound.Loaded:Wait()
		near(sound.TimeLength, 3, 1e-6)
		env.task.wait(1)
		near(sound.TimePosition, 1, 0.1)
		sound:Pause()
		env.task.wait(1)
		near(sound.TimePosition, 1, 0.1, "stays while paused")
		check(not sound.IsPlaying)
		sound:Resume()
		sound.PlaybackSpeed = 2
		sound.Ended:Wait()
		near(session.now, 1 + 0.1 + 1 + 1 + 1, 0.2, "the rest at double speed")
		equal(sound.TimePosition, 0)

		sound.Looped = true
		sound:Play()
		env.task.wait(4)
		sound:Stop()
		check(not sound.Playing and sound.TimePosition == 0)
		env.task.wait()
	end)
	equal(table.concat(events, " "), "Played Paused Resumed Ended Played DidLoop DidLoop Stopped")
	equal(#session.soundLog, 3, "two starts and a resume")
	noErrors(session)
end)

test("Sound: missing files, packed files, volume and distance", function()
	local session = launch({ badAssets = { 6 }, assetLengths = { ["rbxassetid://9"] = 120 } })
	local ana = addAna(session)
	session:run(1)
	ana:exec(function(env)
		local function play(id, setUp)
			local sound = env.Instance.new("Sound")
			sound.SoundId = id
			sound.Parent = env.workspace
			if setUp then
				setUp(sound)
			end
			sound:Play()
			env.task.wait(0.2)
			return sound
		end
		check(not play("rbxasset://sounds/no_such_file.mp3").IsLoaded, "not a file of the client")
		check(not play("rbxassetid://6").IsLoaded, "in the list of bad assets")
		equal(#session.soundLog, 0)
		check(play(SPLASH).IsLoaded)
		equal(session.soundLog[1].id, SPLASH)

		local packed = play("rbxassetid://9", function(sound)
			sound.PlaybackRegionsEnabled = true
			sound.PlaybackRegion = env.NumberRange.new(60, 60.5)
		end)
		near(packed.TimePosition, 60.1, 0.05)
		check(packed.Playing)
		env.task.wait(0.5)
		check(not packed.Playing, "ends with its region")
		equal(session.soundLog[2].region.Min, 60)

		local group = env.Instance.new("SoundGroup")
		group.Volume = 0.5
		group.Parent = env.game:GetService("SoundService")
		env.workspace.CurrentCamera.CFrame = env.CFrame.new(0, 0, 0)
		local part = env.Instance.new("Part")
		part.Anchored = true
		part.Position = env.Vector3.new(30, 0, 0)
		part.Parent = env.workspace
		play(SPLASH, function(sound)
			sound.SoundGroup = group
			sound.Volume = 0.8
			sound.RollOffMode = env.Enum.RollOffMode.Linear
			sound.RollOffMinDistance, sound.RollOffMaxDistance = 10, 50
			sound.Parent = part
		end)
		local heard = session.soundLog[3]
		near(heard.volume, 0.4, 1e-6)
		near(heard.gain, 0.5, 1e-6)
		near(heard.distance, 30, 1e-6)
	end)
	check(warned(session, "Failed to load sound rbxassetid://6"))
	noErrors(session)
end)

test("a sound started by the server is heard once by everybody", function()
	local session = launch()
	local ana, ben = addAna(session), addBen(session)
	session:run(1)
	session.server:exec(function(env)
		local sound = env.Instance.new("Sound")
		sound.Name = "Splash"
		sound.SoundId = SPLASH
		sound.Parent = env.workspace
		env.task.wait(1)
		sound:Play()
		env.task.wait(3)
		check(not sound.Playing, "it ended")
		sound:Play()
	end)
	session:run(1)
	local count = { [ana] = 0, [ben] = 0 }
	for _, entry in session.soundLog do
		equal(entry.soundName, "Splash")
		count[entry.peer] += 1
	end
	check(count[ana] == 2 and count[ben] == 2, `{count[ana]} and {count[ben]} times`)
	noErrors(session)
end)

test("SoundService", function()
	local session = launch()
	local ana = addAna(session)
	session:run(1)
	ana:exec(function(env)
		local SoundService = env.game:GetService("SoundService")
		local sound = env.Instance.new("Sound")
		sound.Name, sound.SoundId = "Click", SPLASH
		SoundService:PlayLocalSound(sound)
		env.task.wait(0.2)
		equal(session.soundLog[1].soundName, "Click")
		SoundService:SetListener(env.Enum.ListenerType.CFrame, env.CFrame.new(5, 0, 0))
		local kind, target = SoundService:GetListener()
		check(kind == env.Enum.ListenerType.CFrame and target.X == 5)
		fails("needs a CFrame", SoundService.SetListener, SoundService, env.Enum.ListenerType.CFrame, 5)
	end)
	session.server:exec(function(env)
		local SoundService = env.game:GetService("SoundService")
		fails("from the client", SoundService.PlayLocalSound, SoundService, env.Instance.new("Sound"))
	end)
	noErrors(session)
end)

test("particles are logged where they appear", function()
	local session = launch()
	local ana = addAna(session)
	session:run(1)
	session.server:exec(function(env)
		local part = env.Instance.new("Part")
		part.Anchored = true
		part.Position = env.Vector3.new(1, 2, 3)
		part.Parent = env.workspace
		local confetti = env.Instance.new("ParticleEmitter")
		confetti.Name = "Confetti"
		confetti.Enabled = false
		confetti.Parent = part
		env.task.wait(0.5)
		confetti:Emit(40)
		env.task.wait(0.5)
		confetti.Enabled = true
	end)
	session:run(1)
	equal(#session.vfxLog, 2)
	local burst = session.vfxLog[1]
	check(burst.name == "Confetti" and burst.count == 40 and burst.kind == "Emit" and burst.peer == ana)
	equal(burst.position.Y, 2)
	equal(session.vfxLog[2].kind, "Enabled")
	noErrors(session)
end)

test("animations load, play, loop and end", function()
	local session = launch({ badAssets = { 3 }, assetLengths = { [4] = 0.5 } })
	local ana = addAna(session)
	session:run(1)
	ana:exec(function(env)
		local rig = env.Instance.new("Model")
		rig.Name = "Rig"
		local controller = env.Instance.new("AnimationController")
		controller.Parent = rig
		local animator = env.Instance.new("Animator")
		animator.Parent = controller
		local wave = env.Instance.new("Animation")
		wave.Name, wave.AnimationId = "Wave", "rbxassetid://4"
		fails("Cannot load the AnimationClipProvider Service", animator.LoadAnimation, animator, wave)
		rig.Parent = env.workspace

		local track = animator:LoadAnimation(wave)
		equal(track.Length, 0, "not loaded yet")
		local started = session.now
		track:Play()
		check(track.IsPlaying and animator:GetPlayingAnimationTracks()[1] == track)
		track.Stopped:Wait()
		near(track.Length, 0.5, 1e-6)
		near(session.now - started, 0.6, 0.1)
		check(not track.IsPlaying)

		track.Looped = true
		track:Play()
		env.task.wait(2)
		check(track.IsPlaying)
		track:Stop()
		check(not track.IsPlaying)

		wave.AnimationId = "rbxassetid://3"
		local broken = animator:LoadAnimation(wave)
		env.task.wait(1)
		equal(broken.Length, 0)
	end)
	equal(#session.animationLog, 2)
	check(session.animationLog[1].name == "Wave" and session.animationLog[1].character == "Rig")
	check(warned(session, "Failed to load animation"))
	noErrors(session)
end)

test("emotes need a HumanoidDescription", function()
	local session = launch()
	session.server:exec(function(env)
		local model = env.Instance.new("Model")
		local humanoid = env.Instance.new("Humanoid")
		humanoid.Parent = model
		env.Instance.new("Animator").Parent = humanoid
		model.Parent = env.workspace
		fails("is not in the HumanoidDescription", humanoid.PlayEmoteAsync, humanoid, "Wave")
		local description = env.Instance.new("HumanoidDescription")
		description:AddEmote("Wave", 77)
		equal(description:GetEmotes().Wave[1], 77)
		description.Parent = humanoid
		check(humanoid:PlayEmoteAsync("Wave"))
	end)
	equal(session.animationLog[1].id, "rbxassetid://77")
	noErrors(session)
end)

-- ------------------------------------------------------------ the less common members

test("data and memory stores: options, limits, counters", function()
	local session = launch()
	session.server:exec(function(env)
		local DataStoreService = env.game:GetService("DataStoreService")
		local options = env.Instance.new("DataStoreOptions")
		options:SetExperimentalFeatures({ v2 = true })
		local store = DataStoreService:GetDataStore("Options", "global", options)
		local increment = env.Instance.new("DataStoreIncrementOptions")
		increment:SetMetadata({ reason = "test" })
		equal(increment:GetMetadata().reason, "test")
		equal(store:IncrementAsync("visits", 2, { 101 }, increment), 2)
		local _, info = store:GetAsync("visits")
		check(info:GetMetadata().reason == "test" and info:GetUserIds()[1] == 101)
		local set = env.Instance.new("DataStoreSetOptions")
		set:SetMetadata({ a = 1 })
		equal(set:GetMetadata().a, 1)
		check(DataStoreService:GetGlobalDataStore() ~= nil)

		local Read = env.Enum.DataStoreRequestType.StandardRead
		DataStoreService:SetRateLimitForRequestType(Read, 100, 0)
		check(DataStoreService:GetRequestBudgetForRequestType(Read) > 0)

		local MemoryStoreService = env.game:GetService("MemoryStoreService")
		local counter = MemoryStoreService:GetDistributedCounter("Playing")
		counter:IncrementAsync(3, 60)
		equal(counter:IncrementAsync(-1, 60), 2)
		equal(counter:GetAsync(), 2)
		local board = MemoryStoreService:GetSortedMap("Board")
		local value, sortKey = board:UpdateAsync("ana", function(old, oldKey)
			check(old == nil and oldKey == nil)
			return "Ana", 31
		end, 60)
		check(value == "Ana" and sortKey == 31)
		board:RemoveAsync("ana")
		equal(board:GetSizeAsync(), 0)
	end)
	noErrors(session)
end)

test("social: links, events, ratings, party calls", function()
	local session = launch({ studio = false })
	local ana = addAna(session)
	session:run(1)
	session.server:exec(function(env)
		local SocialService = env.game:GetService("SocialService")
		local player = env.game:GetService("Players"):GetPlayerByUserId(101)
		local Result = env.Enum.PromptLinkSharingResult
		equal(SocialService:PromptLinkSharingAsync(player, { LaunchData = "room=1" }), Result.Success)
		local tooLong = { LaunchData = string.rep("x", 201) }
		equal(SocialService:PromptLinkSharingAsync(player, tooLong), Result.InvalidLaunchData)
		equal(player:IsInGroupAsync(5), false)
		equal(player:IsVerified(), false)
	end)
	equal(session.shareLinks[1].launchData, "room=1")
	ana:exec(function(env)
		local SocialService = env.game:GetService("SocialService")
		equal(SocialService:GetEventRsvpStatusAsync("1"), env.Enum.RsvpStatus.None)
		equal(SocialService:PromptRsvpToEventAsync("1"), env.Enum.RsvpStatus.None)
		equal(SocialService:PromptRateExperienceAsync(), env.Enum.ExperienceRatingResult.Dismissed)
		equal(#SocialService:GetUpcomingExperienceEventsAsync(), 0)
		SocialService:PromptFeedbackSubmissionAsync()
		equal(#session.feedbackPrompts, 1)
	end)
	noErrors(session)
end)

test("teleports from the client and settings that travel along", function()
	local session = launch({ studio = false, placeId = 700 })
	local ana = addAna(session)
	session:run(1)
	ana:exec(function(env)
		local TeleportService = env.game:GetService("TeleportService")
		TeleportService:SetTeleportSetting("camera", "close")
		TeleportService:Teleport(701, nil, { from = "lobby" })
	end)
	session:run(3)
	local trip = session.teleports[1]
	check(trip.placeId == 701 and trip.joinData.TeleportData.from == "lobby" and trip.userIds[1] == 101)
	equal(#session.clients, 0)
	local other = Engine.launch({ placeId = 701 })
	addAna(other, { joinData = trip.joinData }):exec(function(env)
		equal(env.game:GetService("TeleportService"):GetTeleportSetting("camera"), "close")
	end)
	noErrors(session)
end)

test("shop prompts end with a cancel", function()
	local session = launch()
	local ana = addAna(session)
	session:run(1)
	ana:exec(function(env)
		local MarketplaceService = env.game:GetService("MarketplaceService")
		local me = env.game:GetService("Players").LocalPlayer
		local answers = {}
		MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, purchased)
			table.insert(answers, `product {userId} {productId} {purchased}`)
		end)
		MarketplaceService.PromptPurchaseFinished:Connect(function(player, assetId, purchased)
			table.insert(answers, `asset {player.Name} {assetId} {purchased}`)
		end)
		MarketplaceService:PromptProductPurchase(me, 1)
		MarketplaceService:PromptPurchase(me, 2)
		env.task.wait(1.5)
		equal(table.concat(answers, ", "), "product 101 1 false, asset Ana 2 false")
		equal(MarketplaceService:PlayerOwnsAssetAsync(me, 2), false)
		equal(MarketplaceService:PlayerOwnsBundleAsync(me, 2), false)
		equal(#MarketplaceService:GetDeveloperProductsAsync():GetCurrentPage(), 0)
		equal(MarketplaceService:GetUserSubscriptionStatusAsync(me, "EXP-1").IsSubscribed, false)
		fails(
			"HTTP 400",
			MarketplaceService.GetProductInfoAsync,
			MarketplaceService,
			1,
			env.Enum.InfoType.Asset
		)
	end)
	noErrors(session)
end)

test("every kind of analytics event", function()
	local session = launch()
	addAna(session)
	session:run(1)
	session.server:exec(function(env)
		local AnalyticsService = env.game:GetService("AnalyticsService")
		local player = env.game:GetService("Players"):GetPlayerByUserId(101)
		local Flow = env.Enum.AnalyticsEconomyFlowType
		AnalyticsService:LogEconomyEvent(player, Flow.Source, "Coins", 25, 125, "Gameplay", "Hole")
		AnalyticsService:LogFunnelStepEvent(player, "Shop", "session-1", 2, "Preview")
		AnalyticsService:LogJourneyEvent(player, "Party", "Invite", "session-1")
		AnalyticsService:LogProgressionStartEvent(player, "Meadow", 1, "First hole")
		AnalyticsService:LogProgressionCompleteEvent(player, "Meadow", 1, "First hole")
		AnalyticsService:LogProgressionFailEvent(player, "Meadow", 2, "Windmill")
		local Start = env.Enum.AnalyticsProgressionType.Start
		AnalyticsService:LogProgressionEvent(player, "Meadow", Start, 3, "Loop")
		equal(AnalyticsService:GetPlayerSegmentsAsync(player).HasData, false)
	end)
	local kinds = {}
	for index, entry in session.analytics do
		kinds[index] = entry.kind
	end
	local expected = "Economy FunnelStep Journey Progression Progression Progression Progression"
	equal(table.concat(kinds, " "), expected)
	local economy, failure = session.analytics[1], session.analytics[6]
	check(economy.amount == 25 and economy.endingBalance == 125 and economy.itemSku == "Hole")
	check(failure.status.Name == "Fail" and failure.level == 2 and failure.levelName == "Windmill")
	noErrors(session)
end)

test("languages: editing a table", function()
	local session = launch()
	session.server:exec(function(env)
		local words = env.Instance.new("LocalizationTable")
		words:SetEntryValue("cup", "Cup", "", "de", "Loch")
		words:SetEntryValue("cup", "Cup", "", "fr", "Trou")
		equal(#words:GetEntries(), 1)
		local german = words:GetTranslator("de")
		equal(german:FormatByKey("cup"), "Loch")
		equal(german:Translate(env.workspace, "Cup"), "Loch")
		equal(german:Translate(env.workspace, "Unknown"), "Unknown")
		words:RemoveEntryValue("cup", "Cup", "", "de")
		equal(german:FormatByKey("cup"), "Cup", "falls back to the source text")
		words:RemoveEntry("cup", "Cup", "")
		equal(#words:GetEntries(), 0)
		local LocalizationService = env.game:GetService("LocalizationService")
		equal(LocalizationService:GetTranslatorForLocaleAsync("de").LocaleId, "de")
	end)
	noErrors(session)
end)

test("chat: adding people to a channel, whispers, bubbles", function()
	local session = launch()
	local ana = addAna(session)
	addBen(session, { canChat = false })
	session:run(1)
	session.server:exec(function(env)
		local TextChatService = env.game:GetService("TextChatService")
		local channel = env.Instance.new("TextChannel")
		channel.Name = "Team"
		channel.Parent = TextChatService
		local source, isNew = channel:AddUserAsync(101)
		check(source.UserId == 101 and source.Parent == channel and isNew)
		local again, isNewAgain = channel:AddUserAsync(101)
		check(again == source and not isNewAgain)
		equal((channel:AddUserAsync(102)), nil, "may not chat")
		channel:SetDirectChatRequester(env.game:GetService("Players"):GetPlayerByUserId(101))
		equal(channel.DirectChatRequester.Name, "Ana")
	end)
	session:run(1)
	ana:exec(function(env)
		local TextChatService = env.game:GetService("TextChatService")
		local bubbles = {}
		TextChatService.BubbleDisplayed:Connect(function(_, message)
			table.insert(bubbles, message.Text)
		end)
		TextChatService:DisplayBubble(env.workspace, "Nice putt!")
		env.task.wait()
		equal(bubbles[1], "Nice putt!")
	end)
	ana:chat("over here", "Team")
	session:run(1)
	equal(session.chatLog[1].channel, "Team")
	noErrors(session)
end)

test("menus, notifications, text size, motors", function()
	local session = launch()
	local ana = addAna(session, { input = "Gamepad", preferredTextSize = "Largest" })
	session:run(1)
	ana:exec(function(env)
		local GuiService = env.game:GetService("GuiService")
		for _, name in { "EmotesMenuOpen", "InspectMenuEnabled", "GameplayPausedNotificationEnabled" } do
			local before = GuiService[`Get{name}`](GuiService)
			GuiService[`Set{name}`](GuiService, not before)
			equal(GuiService[`Get{name}`](GuiService), not before, name)
		end
		local id = GuiService:SendNotification({ Title = "Your turn", Text = "Hole 3" })
		check(GuiService:DismissNotification(id) and not GuiService:DismissNotification(id))
		local font = env.Font.fromEnum(env.Enum.Font.BuilderSans)
		check(env.game:GetService("TextService"):GetTextSizeOffsetAsync(14, font) > 0)

		local HapticService = env.game:GetService("HapticService")
		local pad, motor = env.Enum.UserInputType.Gamepad1, env.Enum.VibrationMotor.Large
		check(HapticService:IsMotorSupported(pad, motor))
		HapticService:SetMotor(pad, motor, 0.5)
		equal(HapticService:GetMotor(pad, motor), 0.5)
		local effect = env.Instance.new("HapticEffect")
		effect.Type = env.Enum.HapticEffectType.UIClick
		effect.Ended:Connect(function()
			error("a stopped effect does not end")
		end)
		effect:Play()
		effect:Stop()
		env.task.wait(1)
	end)
	equal(session.notifications[1].title, "Your turn")
	check(session.hapticLog[1].kind == "Motor" and session.hapticLog[2].kind == "UIClick")
	noErrors(session)
end)

test("asset status, track details, emote lists", function()
	local session = launch({ assetLengths = { [4] = 5 } })
	local ana = addAna(session)
	session:run(1)
	ana:exec(function(env)
		local ContentProvider = env.game:GetService("ContentProvider")
		local Status = env.Enum.AssetFetchStatus
		local seen = {}
		equal(ContentProvider:GetAssetFetchStatus("rbxassetid://8"), Status.None)
		ContentProvider:GetAssetFetchStatusChangedSignal("rbxassetid://8"):Connect(function(status)
			table.insert(seen, status.Name)
		end)
		ContentProvider:PreloadAsync({ "rbxassetid://8" })
		env.task.wait()
		equal(table.concat(seen, " "), "Loading Success")

		local model = env.Instance.new("Model")
		local humanoid = env.Instance.new("Humanoid")
		humanoid.Parent = model
		local animator = env.Instance.new("Animator")
		animator.Parent = humanoid
		model.Parent = env.workspace
		local swing = env.Instance.new("Animation")
		swing.AnimationId = "rbxassetid://4"
		local track = animator:LoadAnimation(swing)
		track:Play(0.1, 0.5, 2)
		equal(animator:GetTrackByAnimationId("rbxassetid://4"), track)
		env.task.wait(1.1)
		near(track.TimePosition, 2, 0.1, "double speed")
		track:AdjustSpeed(1)
		track:AdjustWeight(1)
		check(track.Speed == 1 and track.WeightTarget == 1)
		check(track:GetMarkerReachedSignal("Hit") ~= nil)
		fails("Could not find a keyframe", track.GetTimeOfKeyframe, track, "Hit")

		local description = env.Instance.new("HumanoidDescription")
		description:SetEmotes({ Wave = { 1 }, Cheer = { 2 } })
		description:RemoveEmote("Wave")
		check(description:GetEmotes().Wave == nil and description:GetEmotes().Cheer[1] == 2)
		description:SetEquippedEmotes({ "Cheer" })
		equal(description:GetEquippedEmotes()[1].Name, "Cheer")
	end)
	noErrors(session)
end)

test("calls that do nothing do not fail", function()
	local session = launch()
	local ana = addAna(session)
	session:run(1)
	ana:exec(function(env)
		env.Instance.new("Trail"):Clear()
		env.Instance.new("Beam"):SetTextureOffset(0.5)
		env.Instance.new("ParticleEmitter"):Clear()
		local VRService = env.game:GetService("VRService")
		VRService:RecenterUserHeadCFrame()
		equal(VRService:GetUserCFrameEnabled(env.Enum.UserCFrame.Head), false)
		equal(VRService:GetUserCFrame(env.Enum.UserCFrame.Head), env.CFrame.identity)
		equal(env.game:GetService("SoundService"):GetMixerTime(), session.now)
		local TeleportService = env.game:GetService("TeleportService")
		TeleportService:SetTeleportGui(env.Instance.new("ScreenGui"))
		equal(TeleportService:GetArrivingTeleportGui(), nil)
		local SocialService = env.game:GetService("SocialService")
		SocialService:HideSelfView()
		SocialService:ShowSelfView()
		env.game:GetService("GuiService"):CloseInspectMenu()
	end)
	noErrors(session)
end)

T.finish()
