--!strict
--[[
	The session: one server and its clients ("peers"), each with a frame loop of its own on one virtual clock.
	session:run() always picks the peer whose next frame is due first, so frames interleave as on real machines.

	One frame, in Roblox's order: network, input, PreRender (clients), wait/spawn/delay, PreAnimation, PreSimulation,
	PostSimulation, task.wait/task.delay, Heartbeat, sending. Deferred event handlers run after each of these steps.
]]

return function(engine, options)
	local Session = {}
	Session.__index = Session
	local session = setmetatable({
		now = 0, -- virtual seconds since launch
		options = options,
		errors = {}, -- { peer, script, message, trace, time }
		warnings = {}, -- { peer, script, message, time }
		prints = {}, -- { peer, script, message, time }
		clients = {},
		epoch = options.startTime or 1798761600, -- unix time of launch; 1 January 2027 unless told otherwise
	}, Session)
	engine.session = session

	local PeerMethods, ClientMethods = {}, {}
	PeerMethods.__index = PeerMethods
	ClientMethods.__index = setmetatable(ClientMethods, PeerMethods)

	local hooks = { onPeer = {}, onPeerRemoved = {}, onFrame = {} }
	local phases = {
		Input = {},
		PreRender = {},
		PreAnimation = {},
		PreSimulation = {},
		PostSimulation = {},
		Heartbeat = {},
	}

	-- ------------------------------------------------------------ registry

	function engine.onPeer(callback)
		table.insert(hooks.onPeer, callback)
	end
	function engine.onPeerRemoved(callback)
		table.insert(hooks.onPeerRemoved, callback)
	end
	function engine.onFrame(callback)
		table.insert(hooks.onFrame, callback)
	end
	function engine.onPhase(phase, callback)
		if not phases[phase] then
			error(`rosim: there is no phase {phase}`, 2)
		end
		table.insert(phases[phase], callback)
	end

	local function extend(target)
		return function(methods)
			for name, method in methods do
				if rawget(target, name) ~= nil then
					error(`rosim: the method {name} exists already`, 2)
				end
				target[name] = method
			end
		end
	end
	engine.sessionMethods = extend(Session)
	engine.peerMethods = extend(PeerMethods)
	engine.clientMethods = extend(ClientMethods)

	-- ------------------------------------------------------------ what scripts report

	local function record(list, label)
		return function(peer, message, script, trace)
			table.insert(list, {
				peer = peer.name,
				script = script or string.match(message, "^([^:\n]+):%d+:") or "?",
				message = message,
				trace = trace,
				time = session.now,
			})
			if options.print then
				local text = if trace and trace ~= "" then `{message}\n{trace}` else message
				host.write(`[{string.format("%8.3f", session.now)} {peer.name}] {label}{text}\n`)
			end
		end
	end
	local recordError = record(session.errors, "ERROR ")
	local recordWarning = record(session.warnings, "WARN ")
	local recordPrint = record(session.prints, "")

	-- The script whose code is running right now, as its full name.
	local function currentScript()
		for level = 2, 40 do
			local source = debug.info(level, "s")
			if not source then
				break
			elseif string.sub(source, 1, 8) ~= "[engine]" and source ~= "[C]" then
				return source
			end
		end
		return "engine"
	end

	function Session:recordError(peer, message, trace)
		recordError(peer, message, nil, trace)
	end
	function Session:recordPrint(peer, message)
		recordPrint(peer, message, currentScript())
	end
	function engine.warn(peer, message)
		recordWarning(peer, message, currentScript())
	end

	-- ------------------------------------------------------------ clocks

	-- Seconds since 1970 on the peer's own clock; a client's clock is off by its clockSkew.
	function engine.unixTime(peer)
		return session.epoch + session.now + (if peer then peer.options.clockSkew or 0 else 0)
	end

	local random = engine.datatypes.Random.new(options.seed or 1)
	function engine.random()
		return random:NextNumber()
	end

	-- A script may run this many real seconds without yielding before it is stopped.
	local TIME_LIMIT = options.scriptTimeout or 10
	function Session:armDeadline()
		host.setDeadline(TIME_LIMIT)
	end

	-- ------------------------------------------------------------ peers

	-- prepare(peer) runs when the DataModel exists, before engine.onPeer callbacks see the peer.
	function Session:newPeer(name, isServer, peerOptions, prepare)
		local peer = setmetatable({
			name = name,
			isServer = isServer,
			options = peerOptions,
			frameRate = if isServer then 60 else peerOptions.fps or 60,
			firstFrame = self.now,
			frames = 0,
			lastFrame = self.now,
			nextFrame = self.now,
			deferred = {},
			deferredTail = 0,
			depth = 0,
			timers = {},
			legacyTimers = {},
			inbox = {},
			byId = {}, -- network id -> raw record
			services = {},
			renderSteps = {},
			treeVersion = 0, -- grows with every change of a Parent
		}, if isServer then PeerMethods else ClientMethods)
		if isServer then
			self.server = peer
		end
		engine.createDataModel(peer)
		if prepare then
			prepare(peer)
		end
		for _, callback in hooks.onPeer do
			callback(peer)
		end
		return peer
	end

	function Session:dropPeer(peer)
		for _, callback in hooks.onPeerRemoved do
			callback(peer)
		end
		peer.gone = true
	end

	-- ------------------------------------------------------------ frames

	local function phase(peer, name, dt)
		for _, callback in phases[name] do
			callback(peer, dt)
		end
	end

	local function frame(peer)
		local scheduler, run = engine.scheduler, engine.runService
		local dt = session.now - peer.lastFrame
		peer.lastFrame = session.now
		peer.frames += 1
		session:armDeadline()

		engine.network.receive(peer)
		phase(peer, "Input", dt)
		scheduler.flush(peer)
		if not peer.isServer then
			for _, callback in hooks.onFrame do
				callback(peer, dt)
			end
			phase(peer, "PreRender", dt)
			run.beforeRender(peer, dt)
			scheduler.flush(peer)
		end
		scheduler.runTimers(peer, "legacyTimers")
		phase(peer, "PreAnimation", dt)
		run.fire(peer, "PreAnimation", dt)
		scheduler.flush(peer)
		phase(peer, "PreSimulation", dt)
		run.fire(peer, "PreSimulation", dt)
		run.fire(peer, "Stepped", session.now, dt)
		scheduler.flush(peer)
		phase(peer, "PostSimulation", dt)
		run.fire(peer, "PostSimulation", dt)
		scheduler.flush(peer)
		scheduler.runTimers(peer, "timers")
		if peer.isServer then
			for _, callback in hooks.onFrame do
				callback(peer, dt)
			end
		end
		phase(peer, "Heartbeat", dt)
		run.fire(peer, "Heartbeat", dt)
		scheduler.flush(peer)
		engine.network.send(peer)
	end

	local function nextPeer()
		local best = session.server
		for _, client in session.clients do
			if client.nextFrame < best.nextFrame then
				best = client
			end
		end
		return best
	end

	local running = false

	-- Runs frames until `finished()` is true or the clock reaches `target`.
	local function advance(target, finished)
		if running then
			error("rosim: the session is already running; code inside it can only wait with task.wait", 3)
		elseif session.closed then
			error("rosim: the session was shut down", 3)
		end
		running = true
		local done = false
		while true do
			if finished and finished() then
				done = true
				break
			end
			local peer = nextPeer()
			if peer.nextFrame > target + 1e-9 then
				break
			end
			session.now = math.max(session.now, peer.nextFrame)
			frame(peer)
			peer.nextFrame = peer.firstFrame + peer.frames / peer.frameRate
			local late = (peer.busyUntil or 0) - peer.nextFrame
			if late > 0 then
				peer.firstFrame += late
				peer.nextFrame += late
			end
		end
		host.setDeadline()
		running = false
		return done
	end

	-- Advances virtual time. 0 runs what is due right now.
	function Session:run(seconds)
		local target = self.now + (seconds or 0)
		advance(target)
		self.now = target
	end

	-- Advances until condition() is true, at most `timeout` virtual seconds (default 30). Says whether it became true.
	function Session:runUntil(condition, timeout)
		return advance(self.now + (timeout or 30), condition)
	end

	-- ------------------------------------------------------------ running code from a test

	-- Runs callback(env, ...) as this peer and returns its results. If it yields, the session runs on until it is done
	-- (at most 60 virtual seconds). Errors are raised here, not recorded.
	function PeerMethods:exec(callback, ...)
		local scheduler = engine.scheduler
		local results, failure = nil, nil
		local env = engine.scripts.testEnvironment(self)
		local thread = coroutine.create(function(...)
			results = table.pack(callback(env, ...))
		end)
		local ok, message = coroutine.resume(thread, ...)
		if not ok then
			error(message, 0)
		end
		scheduler.onError[thread] = function(text)
			failure = text
			table.remove(session.errors) -- it is raised below instead
		end
		if not results then
			local finished = self.session:runUntil(function()
				return results ~= nil or failure ~= nil
			end, 60)
			if failure then
				error(failure, 0)
			elseif not finished then
				error("rosim: exec() did not finish within 60 virtual seconds", 2)
			end
		end
		return table.unpack(results, 1, results.n)
	end

	-- Like exec, but does not wait: errors are recorded like those of a script.
	function PeerMethods:spawn(callback, ...)
		return engine.spawn(self, callback, engine.scripts.testEnvironment(self), ...)
	end
	PeerMethods.session = session

	return session
end
