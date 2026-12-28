--!strict
--[[
	Script environments, require(), and the rules when a Script or LocalScript runs.

	Every script gets a flat table of globals of its own. Peers never share modules, _G or shared, so state that leaks
	between server and client in a test would be a bug here, not in the game.
]]

return function(engine, Instances, scheduler)
	local Scripts = {}
	local RAW = "\0raw"
	local OWNER = "\0owner" -- see signals.luau
	local fail = engine.fail
	local session = engine.session
	local datatypes = engine.datatypes
	local fullName = Instances.fullName

	-- ------------------------------------------------------------ globals

	local extraGlobals = {}
	function engine.globals(values)
		for name, value in values do
			extraGlobals[name] = value
		end
	end

	local BUILTINS = {
		"assert",
		"bit32",
		"buffer",
		"coroutine",
		"debug",
		"error",
		"getfenv",
		"getmetatable",
		"ipairs",
		"newproxy",
		"next",
		"pairs",
		"pcall",
		"rawequal",
		"rawget",
		"rawlen",
		"rawset",
		"select",
		"setfenv",
		"setmetatable",
		"string",
		"table",
		"tonumber",
		"tostring",
		"type",
		"typeof",
		"unpack",
		"utf8",
		"vector",
		"xpcall",
		"_VERSION",
	}
	local VALUES = {
		"Axes",
		"BrickColor",
		"CFrame",
		"Color3",
		"ColorSequence",
		"ColorSequenceKeypoint",
		"Content",
		"Enum",
		"Faces",
		"Font",
		"NumberRange",
		"NumberSequence",
		"NumberSequenceKeypoint",
		"OverlapParams",
		"PathWaypoint",
		"PhysicalProperties",
		"Ray",
		"RaycastParams",
		"Rect",
		"Region3",
		"Region3int16",
		"TweenInfo",
		"UDim",
		"UDim2",
		"Vector2",
		"Vector2int16",
		"Vector3",
		"Vector3int16",
	}

	local function join(...)
		local parts = table.pack(...)
		for index = 1, parts.n do
			parts[index] = tostring(parts[index])
		end
		return table.concat(parts, " ", 1, parts.n)
	end

	-- What all scripts of one peer have in common.
	local function peerGlobals(peer)
		local globals = {}
		local builtins = getfenv(0) :: any
		for _, name in BUILTINS do
			globals[name] = builtins[name]
		end
		for _, name in VALUES do
			globals[name] = datatypes[name]
		end
		globals.game, globals.Game = peer.game, peer.game
		globals.workspace, globals.Workspace = peer.workspace, peer.workspace
		globals._G, globals.shared = {}, {}
		globals.Instance = table.freeze({
			new = function(className, parent)
				return Instances.scriptNew(peer, className, parent)
			end,
			fromExisting = function(existing)
				if typeof(existing) ~= "Instance" then
					fail("Unable to cast to Instance")
				end
				local copy = Instances.create(peer, existing.ClassName)
				for name, value in existing[RAW].props do
					if name ~= "Parent" then
						copy.props[name] = value
					end
				end
				Instances.applySetters(copy)
				return copy.instance
			end,
		})
		globals.print = function(...)
			session:recordPrint(peer, join(...))
		end
		globals.warn = function(...)
			engine.warn(peer, join(...))
		end

		-- Clocks. os.clock moves on a little with every call, so a loop that waits for it to pass ends. On a busy device
		-- work takes time: there it moves on by more, and the next frame does not begin before this one is over.
		local lastClock = 0
		local function clock()
			local busy = peer.options.busy or 0
			lastClock = math.max(lastClock + math.max(busy, 1e-6), session.now)
			if busy > 0 then
				peer.busyUntil = lastClock
			end
			return lastClock
		end
		local function now()
			return engine.unixTime(peer)
		end
		globals.os = table.freeze({
			clock = clock,
			time = function(date)
				return if date then os.time(date) else math.floor(now())
			end,
			date = function(format, time)
				return os.date(format, time or math.floor(now()))
			end,
			difftime = os.difftime,
		})
		globals.tick = now
		globals.time = function()
			return session.now
		end
		globals.elapsedTime = globals.time
		globals.ElapsedTime = globals.time
		globals.gcinfo = gcinfo
		globals.collectgarbage = function(option)
			if option ~= "count" then
				fail("collectgarbage must be called with 'count'; use gcinfo() instead")
			end
			return gcinfo()
		end

		local dateTime = table.clone(datatypes.DateTime)
		dateTime.now = function()
			return datatypes.newDateTime(now() * 1000)
		end
		globals.DateTime = table.freeze(dateTime)

		-- Unseeded random numbers still have to repeat from run to run.
		local mathLibrary = table.clone(math) :: any
		mathLibrary.random, mathLibrary.randomseed = host.seededMath(math.floor(engine.random() * 2 ^ 31))
		globals.math = table.freeze(mathLibrary)
		globals.Random = table.freeze({
			new = function(seed)
				return datatypes.Random.new(
					if seed == nil then math.floor(engine.random() * 2 ^ 31) else seed
				)
			end,
		})

		globals.loadstring = function()
			return nil, "loadstring() is not available"
		end
		globals.UserSettings = function()
			return peer.userSettings or fail("UserSettings() is not simulated")
		end
		globals.version = function()
			return engine.apiVersion
		end
		for name, value in extraGlobals do
			globals[name] = value
		end
		return globals
	end

	engine.onPeer(function(peer)
		peer.globals = peerGlobals(peer)
		peer.modules = {}
	end)

	-- The globals of one script. `raw` is nil for code that a test runs; `run` ({ stopped }) exists for scripts that can be
	-- stopped, which modules cannot.
	local function environment(peer, raw, run)
		local env = table.clone(peer.globals)
		env.script = if raw then raw.instance else nil
		env[OWNER] = run
		env.task = scheduler.taskLibrary(peer, run)
		for name, value in scheduler.legacyLibrary(peer, run) do
			env[name] = value
		end
		env.Wait, env.Delay, env.Spawn = env.wait, env.delay, env.spawn
		env.require = function(target)
			return Scripts.require(peer, raw, target)
		end
		return env
	end

	function Scripts.testEnvironment(peer)
		if not peer.testGlobals then
			peer.testGlobals = environment(peer, nil)
		end
		return peer.testGlobals
	end

	-- ------------------------------------------------------------ compiling

	local function compile(peer, raw, run)
		local source = raw.props.Source
		local env = environment(peer, raw, run)
		host.markSafeEnv(env)
		local native = string.find(source, "^%s*%-%-!native") ~= nil
			or string.find(source, "\n%-%-!native") ~= nil
		local chunk, message = host.compile(source, `={fullName(raw)}`, env, {
			native = native,
			optimize = 2,
			debug = 1,
			overrideTypeof = false, -- typeof() of the VM already knows all types
		})
		return chunk, message
	end

	-- ------------------------------------------------------------ require

	-- "./x", "../x", "@self/x", "@game/x" as documented for string requires.
	local function resolvePath(peer, caller, path)
		if not caller then
			fail("require() by path needs a script")
		end
		local parts = string.split(path, "/")
		local prefix = parts[1]
		local current
		if prefix == "." then
			current = caller.parent
		elseif prefix == ".." then
			current = caller.parent and caller.parent.parent
		elseif prefix == "@self" then
			current = caller
		elseif prefix == "@game" then
			current = peer.game[RAW]
		else
			fail(
				`error requiring module "{path}": require path must start with a valid prefix: ./, ../, or @`
			)
		end
		for index = 2, #parts do
			local part = parts[index]
			if part == "" or part == "." then
				continue
			end
			local found
			if current then
				found = if part == ".." then current.parent else Instances.findChild(current, part)
			end
			if not found then
				fail(`error requiring module "{path}": could not resolve child component "{part}"`)
			end
			current = found
		end
		return current
	end

	-- Module records: { state = "loading" | "loaded" | "failed", value, waiting = threads, requiring = record }

	local function waitsFor(module, target)
		while module do
			if module == target then
				return true
			end
			module = module.requiring
		end
		return false
	end

	local function finish(module, state, value)
		module.state = state
		module.value = value
		for _, thread in module.waiting do
			scheduler.enqueueThread(module.peer, thread)
		end
		table.clear(module.waiting)
	end

	-- Runs the module in a thread of its own, because it may yield.
	local function startModule(module, raw)
		local peer = module.peer
		local chunk, message = compile(peer, raw, nil)
		if not chunk then
			session:recordError(peer, message, "")
			module.state = "failed"
			return
		end
		local thread = coroutine.create(function()
			local results = table.pack(chunk())
			if results.n ~= 1 then
				module.reason = "Module code did not return exactly one value"
				error(`{fullName(raw)}: {module.reason}`, 0)
			end
			finish(module, "loaded", results[1])
		end)
		scheduler.onError[thread] = function()
			finish(module, "failed")
		end
		scheduler.resume(peer, thread)
	end

	function Scripts.require(peer, caller, target)
		local raw
		if type(target) == "string" then
			raw = resolvePath(peer, caller, target)
		elseif type(target) == "number" then
			fail("require() with an asset id needs the network, which is not simulated")
		elseif typeof(target) == "Instance" then
			raw = target[RAW]
		end
		if not raw or raw.className ~= "ModuleScript" then
			fail("Attempted to call require with invalid argument(s).")
		end

		local modules = peer.modules
		local calling = if caller then modules[caller] else nil
		local module = modules[raw]
		if not module then
			module = { state = "loading", waiting = {}, peer = peer }
			modules[raw] = module
			if calling then
				calling.requiring = module
			end
			startModule(module, raw)
		elseif module.state == "loading" and calling and waitsFor(module, calling) then
			fail("Requested module was required recursively")
		end
		if module.state == "loading" then
			if calling then
				calling.requiring = module
			end
			table.insert(module.waiting, coroutine.running())
			coroutine.yield()
		end
		if calling then
			calling.requiring = nil
		end
		if module.state == "failed" then
			fail(module.reason or "Requested module experienced an error while loading")
		end
		return module.value
	end

	-- ------------------------------------------------------------ running scripts

	local function isWithin(raw, containers)
		local current = raw.parent
		while current do
			if containers[current.className] then
				return true
			end
			current = current.parent
		end
		return false
	end

	local SERVER_LEGACY = { Workspace = true, ServerScriptService = true }
	local NOT_RUNNING = { ServerStorage = true }
	local LOCAL = { PlayerGui = true, PlayerScripts = true, Backpack = true, ReplicatedFirst = true }
	local FIRST = { ReplicatedFirst = true }

	local function isInOwnCharacter(raw)
		local player = raw.peer.player
		local character = if player then player.Character else nil
		return character ~= nil and raw.instance:IsDescendantOf(character)
	end

	local function mayRun(raw)
		if raw.props.Disabled or raw.destroyed or not raw.inGame then
			return false
		end
		local isServer = raw.peer.isServer
		if raw.className == "LocalScript" then
			return not isServer and (isWithin(raw, LOCAL) or isInOwnCharacter(raw))
		end
		local context = raw.props.RunContext.Name
		if context == "Legacy" then
			return isServer and isWithin(raw, SERVER_LEGACY)
		end
		return context == (if isServer then "Server" else "Client") and not isWithin(raw, NOT_RUNNING)
	end

	local function start(raw, run)
		if run.stopped then
			return
		end
		local peer = raw.peer
		local chunk, message = compile(peer, raw, run)
		if chunk then
			engine.spawn(peer, chunk)
		else
			session:recordError(peer, message, "")
		end
	end

	-- Starts the script if everything needed for that is true now. Called whenever something about it changed.
	function Scripts.consider(raw)
		if raw.run or not mayRun(raw) then
			return
		end
		local peer = raw.peer
		if peer.waitingScripts and not isWithin(raw, FIRST) then
			table.insert(peer.waitingScripts, raw)
			return
		end
		raw.run = { stopped = false }
		engine.defer(peer, start, raw, raw.run)
	end

	function Scripts.stop(raw)
		if raw.run then
			raw.run.stopped = true
			raw.run = nil
		end
	end

	-- A client's scripts outside ReplicatedFirst wait until the game has loaded.
	function Scripts.release(peer)
		local waiting = peer.waitingScripts
		peer.waitingScripts = nil
		for _, raw in waiting do
			Scripts.consider(raw)
		end
	end

	engine.onEnterGame("BaseScript", function(_, self)
		Scripts.consider(self[RAW])
	end)
	engine.onDestroy("BaseScript", function(_, self)
		Scripts.stop(self[RAW])
	end)
	engine.setters("BaseScript", {
		Disabled = function(_, self, value)
			local raw = self[RAW]
			Instances.touch(raw, "Enabled")
			if value then
				Scripts.stop(raw)
			else
				Scripts.consider(raw)
			end
		end,
		RunContext = function(_, self)
			Scripts.stop(self[RAW])
			Scripts.consider(self[RAW])
		end,
	})
	engine.derived("BaseScript", {
		Enabled = function(raw)
			return not raw.props.Disabled
		end,
	})
	engine.writers("BaseScript", {
		Enabled = function(raw, value)
			Instances.store(raw, raw.class.members.Disabled, not value)
		end,
	})

	return Scripts
end
