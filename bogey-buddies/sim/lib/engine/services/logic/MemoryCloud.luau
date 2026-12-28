--!strict
--[[
	The cloud side of memory stores: hash maps, sorted maps, queues and counters that forget their
	contents. Like DataStoreCloud this neither copies nor checks values. "now" is in seconds and may
	differ between simulated servers, so expired items are dropped when somebody looks at them.
]]

local MemoryCloud = {}

export type SortKey = number | string | nil
export type Item = { key: string, value: any, sortKey: SortKey, expires: number }
export type Map = { [string]: Item }
export type Bound = { key: string?, sortKey: SortKey }
export type QueueItem = {
	value: any,
	priority: number,
	expires: number,
	order: number,
	hiddenUntil: number,
	readId: string?,
}
export type Queue = { items: { QueueItem }, serial: number }

export type Cloud = {
	hashMaps: { [string]: Map },
	sortedMaps: { [string]: Map },
	queues: { [string]: Queue },
	counters: { [string]: { value: number, expires: number } },
}

function MemoryCloud.new(): Cloud
	return { hashMaps = {}, sortedMaps = {}, queues = {}, counters = {} }
end

-- ------------------------------------------------------------ maps

function MemoryCloud.get(map: Map, key: string, now: number): Item?
	local item = map[key]
	if item and item.expires <= now then
		map[key] = nil
		return nil
	end
	return item
end

-- Returns true when a live item was replaced.
function MemoryCloud.set(
	map: Map,
	key: string,
	value: any,
	expires: number,
	sortKey: SortKey,
	now: number
): boolean
	local replaced = MemoryCloud.get(map, key, now) ~= nil
	map[key] = { key = key, value = value, sortKey = sortKey, expires = expires }
	return replaced
end

local function sortRank(sortKey: SortKey): number
	return if type(sortKey) == "number" then 1 elseif type(sortKey) == "string" then 2 else 3
end

-- Numbers come first, then strings, then items without a sort key; equal sort keys go by key.
-- A bound without a key means "just before (or after) every key with this sort key".
function MemoryCloud.compare(sortKeyA: SortKey, keyA: string?, sortKeyB: SortKey, keyB: string?): number
	local rankA, rankB = sortRank(sortKeyA), sortRank(sortKeyB)
	if rankA ~= rankB then
		return rankA - rankB
	elseif sortKeyA ~= sortKeyB then
		return if (sortKeyA :: any) < (sortKeyB :: any) then -1 else 1
	elseif keyA == keyB or not keyA or not keyB then
		return 0
	end
	return if keyA < keyB then -1 else 1
end

function MemoryCloud.items(map: Map, now: number): { Item }
	local live = {}
	for key in table.clone(map) do
		local item = MemoryCloud.get(map, key, now)
		if item then
			table.insert(live, item)
		end
	end
	table.sort(live, function(a: Item, b: Item)
		return MemoryCloud.compare(a.sortKey, a.key, b.sortKey, b.key) < 0
	end)
	return live
end

-- Items strictly between two exclusive bounds, at most count of them.
function MemoryCloud.range(
	map: Map,
	now: number,
	ascending: boolean,
	count: number,
	lower: Bound?,
	upper: Bound?
): { Item }
	local found = {}
	local live = MemoryCloud.items(map, now)
	for step = 1, #live do
		local item = live[if ascending then step else #live + 1 - step]
		local aboveLower = not lower
			or MemoryCloud.compare(item.sortKey, item.key, lower.sortKey, lower.key) > 0
		local belowUpper = not upper
			or MemoryCloud.compare(item.sortKey, item.key, upper.sortKey, upper.key) < 0
		if aboveLower and belowUpper then
			table.insert(found, item)
			if #found == count then
				break
			end
		end
	end
	return found
end

-- ------------------------------------------------------------ queues

function MemoryCloud.queue(cloud: Cloud, name: string): Queue
	local queue = cloud.queues[name]
	if not queue then
		queue = { items = {}, serial = 0 }
		cloud.queues[name] = queue
	end
	return queue
end

local function dropExpired(queue: Queue, now: number)
	for index = #queue.items, 1, -1 do
		if queue.items[index].expires <= now then
			table.remove(queue.items, index)
		end
	end
end

function MemoryCloud.add(queue: Queue, value: any, expires: number, priority: number)
	queue.serial += 1
	table.insert(queue.items, {
		value = value,
		priority = priority,
		expires = expires,
		order = queue.serial,
		hiddenUntil = 0,
	})
	-- highest priority first, then first in first out
	table.sort(queue.items, function(a: QueueItem, b: QueueItem)
		if a.priority ~= b.priority then
			return a.priority > b.priority
		end
		return a.order < b.order
	end)
end

-- Read items stay in the queue but are invisible to other readers until they are removed or time is up.
function MemoryCloud.take(
	queue: Queue,
	now: number,
	count: number,
	allOrNothing: boolean,
	invisibility: number
): ({ any }, string?)
	dropExpired(queue, now)
	local visible = {}
	for _, item in queue.items do
		if item.hiddenUntil <= now and #visible < count then
			table.insert(visible, item)
		end
	end
	if #visible == 0 or (allOrNothing and #visible < count) then
		return {}, nil
	end
	queue.serial += 1
	local readId = `read-{queue.serial}`
	local values = {}
	for _, item in visible do
		item.hiddenUntil = now + invisibility
		item.readId = readId
		table.insert(values, item.value)
	end
	return values, readId
end

function MemoryCloud.finish(queue: Queue, readId: string)
	for index = #queue.items, 1, -1 do
		if queue.items[index].readId == readId then
			table.remove(queue.items, index)
		end
	end
end

function MemoryCloud.queueSize(queue: Queue, now: number, excludeInvisible: boolean): number
	dropExpired(queue, now)
	local size = 0
	for _, item in queue.items do
		if not (excludeInvisible and item.hiddenUntil > now) then
			size += 1
		end
	end
	return size
end

-- ------------------------------------------------------------ counters

function MemoryCloud.count(cloud: Cloud, name: string, now: number): number
	local counter = cloud.counters[name]
	return if counter and counter.expires > now then counter.value else 0
end

function MemoryCloud.addToCounter(
	cloud: Cloud,
	name: string,
	delta: number,
	expires: number,
	now: number
): number
	local value = MemoryCloud.count(cloud, name, now) + delta
	cloud.counters[name] = { value = value, expires = expires }
	return value
end

return MemoryCloud
