--!strict
--[[
	RBXScriptSignal and RBXScriptConnection with deferred delivery (Workspace.SignalBehavior = Deferred):
	firing only queues the handlers, they run at the end of the current resumption point in threads of their own.
	Disconnect() drops invocations that are still queued; destroying the instance does not.
]]

return function(engine, scheduler)
	local Signals = {}
	local SELF = "\0self"
	local OWNER = "\0owner" -- scripts.luau puts { stopped } into the environment of every script
	local LOCKED = "The metatable is locked"

	local signalMembers, connectionMembers = {}, {}

	local function unknownMember(typeName)
		return {
			__index = function(_, key)
				engine.fail(`{tostring(key)} is not a valid member of {typeName}`)
			end,
		}
	end
	local signalFallback, connectionFallback =
		unknownMember("RBXScriptSignal"), unknownMember("RBXScriptConnection")

	local function notWritable(_, key)
		engine.fail(`{tostring(key)} cannot be assigned to`)
	end

	local function recordOf(object, method)
		if typeof(object) ~= "RBXScriptSignal" then
			engine.fail(`Expected ':' not '.' calling member function {method}`)
		end
		return object[SELF]
	end

	local function remove(connection)
		local list = connection.signal.connections
		local index = table.find(list, connection)
		if index then
			table.remove(list, index)
		end
	end

	-- ------------------------------------------------------------ connections
	-- A connection record is also the metatable of the userdata that scripts hold.

	local function addConnection(signal, callback, once)
		local connection = setmetatable(table.clone(connectionMembers), connectionFallback)
		connection.signal = signal
		connection.callback = callback
		connection.once = once
		-- the script that wrote the handler; its connections end with it
		connection.owner = rawget(host.functionEnv(callback), OWNER) or false
		connection.Connected = true
		connection.dropped = false
		connection.thread = false
		connection[SELF] = connection
		connection.__index = connection
		connection.object = host.userdata(connection)
		table.insert(signal.connections, connection)
		if signal.onConnect then
			signal.onConnect()
		end
		return connection
	end

	function Signals.disconnect(connection)
		if connection.Connected then
			connection.Connected = false
			remove(connection)
		end
		connection.dropped = true
	end

	connectionMembers.__type = "RBXScriptConnection"
	connectionMembers.__metatable = LOCKED
	connectionMembers.__newindex = notWritable
	connectionMembers.__tostring = function()
		return "Connection"
	end
	connectionMembers.Disconnect = function(self)
		if typeof(self) ~= "RBXScriptConnection" then
			engine.fail("Expected ':' not '.' calling member function Disconnect")
		end
		Signals.disconnect(self[SELF])
	end
	connectionMembers.disconnect = connectionMembers.Disconnect

	-- ------------------------------------------------------------ signals

	local function connect(method, once)
		return function(self, callback)
			local signal = recordOf(self, method)
			if type(callback) ~= "function" then
				engine.fail("Attempt to connect failed: Passed value is not a function")
			end
			if signal.dead then
				local connection = addConnection(signal, callback, once)
				Signals.disconnect(connection)
				return connection.object
			end
			return addConnection(signal, callback, once).object
		end
	end

	signalMembers.__type = "RBXScriptSignal"
	signalMembers.__metatable = LOCKED
	signalMembers.__newindex = notWritable
	signalMembers.__tostring = function(self)
		return `Signal {self[SELF].name}`
	end
	signalMembers.Connect = connect("Connect", false)
	signalMembers.connect = signalMembers.Connect
	signalMembers.ConnectParallel = connect("ConnectParallel", false)
	signalMembers.Once = connect("Once", true)
	signalMembers.Wait = function(self)
		local signal = recordOf(self, "Wait")
		table.insert(signal.connections, { thread = coroutine.running(), once = true, owner = false })
		if signal.onConnect then
			signal.onConnect()
		end
		return coroutine.yield()
	end
	signalMembers.wait = signalMembers.Wait

	function Signals.new(peer, name)
		local signal = setmetatable(table.clone(signalMembers), signalFallback)
		signal.peer = peer
		signal.name = name
		signal.connections = {}
		signal.dead = false
		signal.onConnect = false
		signal[SELF] = signal
		signal.__index = signal
		signal.object = host.userdata(signal)
		return signal
	end

	local function dropOnce(connections, count)
		for index = count, 1, -1 do
			if connections[index].once then
				table.remove(connections, index)
			end
		end
	end

	-- Like fire, but every handler gets values of its own: make(...) is called once per handler.
	function Signals.fireEach(signal, make, ...)
		local connections = signal.connections
		local count = #connections
		for index = 1, count do
			scheduler.enqueueEvent(signal.peer, connections[index], signal.name, make(...))
		end
		dropOnce(connections, count)
	end

	-- Queues every handler. Handlers connected later do not see this firing.
	function Signals.fire(signal, ...)
		local connections = signal.connections
		local count = #connections
		if count == 0 then
			return
		end
		local peer, name = signal.peer, signal.name
		local onceSeen = false
		for index = 1, count do
			local connection = connections[index]
			onceSeen = onceSeen or connection.once
			scheduler.enqueueEvent(peer, connection, name, ...)
		end
		if onceSeen then
			dropOnce(connections, count)
		end
	end

	-- The instance was destroyed: queued invocations still run, nothing new arrives.
	function Signals.kill(signal)
		signal.dead = true
		for _, connection in signal.connections do
			connection.Connected = false
		end
		table.clear(signal.connections)
	end

	return Signals
end
