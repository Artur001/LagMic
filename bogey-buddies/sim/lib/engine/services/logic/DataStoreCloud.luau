--!strict
--[[
	The cloud side of data stores: what Roblox keeps for one game, independent of any server.

	One "shelf" is one data store name; its keys are full keys ("scope/key"). An entry keeps its older
	versions like the real service: the last write of an earlier hour (UTC) survives, writes within the
	same hour replace each other, removing a key adds a "tombstone" and leaves the earlier version.

	Nothing here copies or checks values, the service does that before it calls in. Times are unix
	milliseconds and always passed in, because every simulated server has its own clock.
]]

local DataStoreCloud = {}

local HOUR = 3600 * 1000

export type Version = {
	id: string,
	time: number,
	created: number,
	value: any,
	userIds: { number },
	metadata: { [string]: any },
	deleted: boolean,
}
-- oldest first; the last one is the current one
export type Entry = { Version }
export type Shelf = { name: string, created: number, updated: number, entries: { [string]: Entry } }
export type Cloud = { shelves: { [string]: Shelf }, serial: number }
export type SortedItem = { key: string, value: number }

function DataStoreCloud.new(): Cloud
	return { shelves = {}, serial = 0 }
end

-- The full key of a new object in a store that spans all scopes must name its scope.
function DataStoreCloud.fullKey(scope: string, key: string): string
	return `{scope}/{key}`
end

local function entryOf(cloud: Cloud, store: string, key: string): Entry?
	local shelf = cloud.shelves[store]
	return shelf and shelf.entries[key]
end

-- The current version including a tombstone; tells whether anything was written in between.
function DataStoreCloud.latest(cloud: Cloud, store: string, key: string): Version?
	local entry = entryOf(cloud, store, key)
	return entry and entry[#entry]
end

function DataStoreCloud.read(cloud: Cloud, store: string, key: string): Version?
	local latest = DataStoreCloud.latest(cloud, store, key)
	return if latest and not latest.deleted then latest else nil
end

type Content = { value: any, userIds: { number }, metadata: { [string]: any }, deleted: boolean }

local function push(cloud: Cloud, store: string, key: string, now: number, content: Content): Version
	local shelf = cloud.shelves[store]
	if not shelf then
		shelf = { name = store, created = now, updated = now, entries = {} }
		cloud.shelves[store] = shelf
	end
	shelf.updated = now
	local entry = shelf.entries[key]
	if not entry then
		entry = {}
		shelf.entries[key] = entry
	end
	local previous = entry[#entry]
	cloud.serial += 1
	local version: Version = {
		id = string.format("%016X.%010X.%016X.01", now, cloud.serial, now),
		time = now,
		created = if previous and not previous.deleted then previous.created else now,
		value = content.value,
		userIds = content.userIds,
		metadata = content.metadata,
		deleted = content.deleted,
	}

	local sameHour = previous and previous.time // HOUR == now // HOUR
	if sameHour and not previous.deleted and not version.deleted then
		entry[#entry] = version
	else
		table.insert(entry, version)
	end
	return version
end

function DataStoreCloud.write(
	cloud: Cloud,
	store: string,
	key: string,
	now: number,
	value: any,
	userIds: { number },
	metadata: { [string]: any }
): Version
	return push(cloud, store, key, now, {
		value = value,
		userIds = userIds,
		metadata = metadata,
		deleted = false,
	})
end

-- Returns the version that was current before, or nil when there was nothing to remove.
function DataStoreCloud.remove(cloud: Cloud, store: string, key: string, now: number): Version?
	local previous = DataStoreCloud.read(cloud, store, key)
	if previous then
		push(cloud, store, key, now, { value = nil, userIds = {}, metadata = {}, deleted = true })
	end
	return previous
end

function DataStoreCloud.stores(cloud: Cloud, prefix: string): { Shelf }
	local found: { Shelf } = {}
	for name, shelf in cloud.shelves do
		if string.sub(name, 1, #prefix) == prefix then
			table.insert(found, shelf)
		end
	end
	table.sort(found, function(a: Shelf, b: Shelf)
		return a.name < b.name
	end)
	return found
end

function DataStoreCloud.keys(cloud: Cloud, store: string, prefix: string, excludeDeleted: boolean): { string }
	local found = {}
	local shelf = cloud.shelves[store]
	for key, entry in if shelf then shelf.entries else {} do
		if string.sub(key, 1, #prefix) == prefix and not (excludeDeleted and entry[#entry].deleted) then
			table.insert(found, key)
		end
	end
	table.sort(found)
	return found
end

function DataStoreCloud.versions(
	cloud: Cloud,
	store: string,
	key: string,
	ascending: boolean,
	minTime: number,
	maxTime: number
): { Version }
	local found = {}
	for _, version in entryOf(cloud, store, key) or {} do
		if version.time >= minTime and version.time <= maxTime then
			table.insert(found, if ascending then #found + 1 else 1, version)
		end
	end
	return found
end

function DataStoreCloud.version(cloud: Cloud, store: string, key: string, id: string): Version?
	for _, version in entryOf(cloud, store, key) or {} do
		if version.id == id then
			return version
		end
	end
	return nil
end

-- The version that was current at the given time.
function DataStoreCloud.versionAt(cloud: Cloud, store: string, key: string, time: number): Version?
	local before = DataStoreCloud.versions(cloud, store, key, false, 0, time)
	return before[1]
end

-- For ordered stores, whose values are all integers.
function DataStoreCloud.sorted(
	cloud: Cloud,
	store: string,
	ascending: boolean,
	minValue: number?,
	maxValue: number?
): { SortedItem }
	local found: { SortedItem } = {}
	local shelf = cloud.shelves[store]
	for key, entry in if shelf then shelf.entries else {} do
		local value = entry[#entry].value
		if value and value >= (minValue or -math.huge) and value <= (maxValue or math.huge) then
			table.insert(found, { key = key, value = value })
		end
	end
	table.sort(found, function(a: SortedItem, b: SortedItem)
		if a.value ~= b.value then
			return (a.value < b.value) == ascending
		end
		return a.key < b.key
	end)
	return found
end

return DataStoreCloud
