--!strict
--[[
	Threads on virtual time. Every peer (server or client) owns a queue of deferred work and a heap of sleeping threads;
	both are run by the peer's frame loop (session.luau) at the points where Roblox runs them.
	Nothing in here reads the real clock, so a run repeats exactly.
]]

return function(engine)
	local Scheduler = {}
	local create, resume, running, status =
		coroutine.create, coroutine.resume, coroutine.running, coroutine.status

	-- How often events may trigger each other within one resumption point (Roblox: 10), and task.defer (Roblox: 80).
	local EVENT_DEPTH, DEFER_DEPTH = 10, 80

	local session = engine.session

	-- Called with the message when that thread dies of an error, for modules and client:exec().
	Scheduler.onError = setmetatable({}, { __mode = "k" })

	-- Records an uncaught error. The simulation goes on, as it does in Roblox.
	function Scheduler.report(peer, thread, message)
		local text = if type(message) == "string"
			then message
			else `(error object is a {typeof(message)} value)`
		local trace = if thread then debug.traceback(thread) else ""
		session:recordError(peer, text, (string.gsub(trace, "%[engine%][^\n]*\n?", "")))
		session:armDeadline()
		if thread and Scheduler.onError[thread] then
			Scheduler.onError[thread](text)
		end
	end

	local function run(peer, thread, ...)
		local ok, message = resume(thread, ...)
		if not ok then
			Scheduler.report(peer, thread, message)
		end
	end
	Scheduler.resume = run

	local function toThread(value, functionName)
		if type(value) == "function" then
			return create(value)
		elseif type(value) == "thread" then
			return value
		end
		engine.fail(
			`invalid argument #1 to '{functionName}' (function or thread expected, got {typeof(value)})`
		)
	end

	-- ------------------------------------------------------------ deferred queue
	-- Entries are { thread or connection, depth, owner, argument count, arguments... }. The owner is the script that
	-- asked for it: a script that was destroyed or disabled gets nothing more to do.

	local function enqueue(peer, target, depth, owner, ...)
		local tail = peer.deferredTail + 1
		peer.deferredTail = tail
		peer.deferred[tail] = { target, depth, owner or false, select("#", ...), ... }
	end

	-- Resumes a waiting thread at the next resumption point.
	function Scheduler.enqueueThread(peer, thread, ...)
		enqueue(peer, thread, peer.depth + 1, false, ...)
	end

	function Scheduler.enqueueEvent(peer, connection, name, ...)
		local depth = peer.depth + 1
		if depth > EVENT_DEPTH then
			Scheduler.report(peer, nil, `Maximum event re-entrancy depth exceeded for {name}`)
			return
		end
		enqueue(peer, connection.thread or connection, depth, connection.owner, ...)
	end

	-- Runs everything that is queued, including what gets queued meanwhile: one "resumption point".
	function Scheduler.flush(peer)
		if peer.deferredTail == 0 then
			return
		end
		local queue = peer.deferred
		local head = 0
		while head < peer.deferredTail do
			head += 1
			local entry = queue[head]
			queue[head] = false
			local target, owner = entry[1], entry[3]
			peer.depth = entry[2]
			if owner and owner.stopped then
				continue
			elseif type(target) == "thread" then
				if status(target) == "suspended" then
					run(peer, target, unpack(entry, 5, entry[4] + 4))
				end
			elseif not target.dropped then
				if target.once then
					target.Connected = false
				end
				run(peer, create(target.callback), unpack(entry, 5, entry[4] + 4))
			end
		end
		peer.depth = 0
		peer.deferredTail = 0
		table.clear(queue)
	end

	-- ------------------------------------------------------------ sleeping threads: a binary heap by time, then age

	local function before(a, b)
		return a[1] < b[1] or (a[1] == b[1] and a[2] < b[2])
	end

	function Scheduler.push(heap, entry)
		local index = #heap + 1
		while index > 1 do
			local parent = index // 2
			if not before(entry, heap[parent]) then
				break
			end
			heap[index] = heap[parent]
			index = parent
		end
		heap[index] = entry
	end

	function Scheduler.pop(heap)
		local top, size = heap[1], #heap
		local last = heap[size]
		heap[size] = nil
		size -= 1
		if size > 0 then
			local index = 1
			while true do
				local child = index * 2
				if child > size then
					break
				end
				if child < size and before(heap[child + 1], heap[child]) then
					child += 1
				end
				if not before(heap[child], last) then
					break
				end
				heap[index] = heap[child]
				index = child
			end
			heap[index] = last
		end
		return top
	end

	local sequence = 0

	-- Puts { time, age, ... } into a heap; equal times come out in the order they went in.
	function Scheduler.schedule(heap, time, ...)
		sequence += 1
		Scheduler.push(heap, { time, sequence, ... })
	end

	-- list: "timers" (task library) or "legacyTimers" (wait, delay, spawn), which resume earlier in the frame.
	local function sleep(peer, list, seconds, thread, owner, ...)
		local time = session.now + math.max(seconds, 0)
		Scheduler.schedule(peer[list], time, thread, owner or false, select("#", ...), ...)
	end

	function Scheduler.runTimers(peer, list)
		local heap = peer[list]
		local now = session.now + 1e-9
		if not heap[1] or heap[1][1] > now then
			return
		end
		-- Collect first: a thread that sleeps again for 0 seconds belongs to the next frame.
		local due = {}
		while heap[1] and heap[1][1] <= now do
			table.insert(due, Scheduler.pop(heap))
		end
		for _, entry in due do
			local thread, owner = entry[3], entry[4]
			if status(thread) == "suspended" and not (owner and owner.stopped) then
				run(peer, thread, unpack(entry, 6, entry[5] + 5))
			end
		end
		Scheduler.flush(peer)
	end

	-- ------------------------------------------------------------ the task library, one table per script

	local function seconds(value, functionName)
		if value == nil then
			return 0
		end
		local number = tonumber(value)
		if not number then
			engine.fail(`invalid argument #1 to '{functionName}' (number expected, got {typeof(value)})`)
		end
		return if number == number then number else 0
	end

	function Scheduler.taskLibrary(peer, owner)
		local task = {}

		function task.spawn(target, ...)
			local thread = toThread(target, "spawn")
			if status(thread) ~= "suspended" then
				engine.fail(`cannot resume {status(thread)} coroutine`)
			end
			run(peer, thread, ...)
			return thread
		end

		function task.defer(target, ...)
			local thread = toThread(target, "defer")
			local depth = peer.depth + 1
			if depth > DEFER_DEPTH then
				engine.fail(`Maximum re-entrancy depth ({DEFER_DEPTH}) exceeded calling task.defer`)
			end
			enqueue(peer, thread, depth, owner, ...)
			return thread
		end

		function task.delay(duration, target, ...)
			local time = seconds(duration, "delay")
			local thread = toThread(target, "delay")
			sleep(peer, "timers", time, thread, owner, ...)
			return thread
		end

		function task.wait(duration)
			local started = session.now
			sleep(peer, "timers", seconds(duration, "wait"), running(), owner)
			coroutine.yield()
			return session.now - started
		end

		function task.cancel(thread)
			if type(thread) ~= "thread" then
				engine.fail(`invalid argument #1 to 'cancel' (thread expected, got {typeof(thread)})`)
			end
			if thread == running() or status(thread) == "normal" then
				engine.fail("cannot cancel thread")
			end
			coroutine.close(thread)
		end

		local function onlyInActors()
			engine.fail("This function can only be called from a script under an Actor (not simulated)")
		end
		task.synchronize = onlyInActors
		task.desynchronize = onlyInActors
		return table.freeze(task)
	end

	-- wait, delay and spawn: the old, throttled versions. They never resume twice within 1/30 second.
	local LEGACY_STEP = 1 / 30

	function Scheduler.legacyLibrary(peer, owner)
		return {
			wait = function(duration)
				local started = session.now
				sleep(
					peer,
					"legacyTimers",
					math.max(seconds(duration, "wait"), LEGACY_STEP),
					running(),
					owner
				)
				coroutine.yield()
				return session.now - started, session.now
			end,
			delay = function(duration, target)
				local time = math.max(seconds(duration, "delay"), LEGACY_STEP)
				sleep(peer, "legacyTimers", time, toThread(target, "delay"), owner)
			end,
			spawn = function(target)
				sleep(peer, "legacyTimers", LEGACY_STEP, toThread(target, "spawn"), owner)
			end,
		}
	end

	-- ------------------------------------------------------------ for engine code

	engine.resume = run
	engine.running = running

	function engine.yieldFor(peer, duration)
		sleep(peer, "timers", duration, running(), false)
		coroutine.yield()
	end

	function engine.spawn(peer, callback, ...)
		local thread = create(callback)
		run(peer, thread, ...)
		return thread
	end

	function engine.defer(peer, callback, ...)
		local thread = create(callback)
		enqueue(peer, thread, peer.depth + 1, false, ...)
		return thread
	end

	function engine.delay(peer, duration, callback, ...)
		local thread = create(callback)
		sleep(peer, "timers", duration, thread, false, ...)
		return thread
	end

	return Scheduler
end
