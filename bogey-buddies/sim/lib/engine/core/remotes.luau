--!strict
--[[
	RemoteEvent, UnreliableRemoteEvent, RemoteFunction, BindableEvent and BindableFunction.

	Arguments are copied by Roblox's rules. Whatever Roblox changes or loses silently on the way (functions, the string
	keys of a mixed table, everything behind a hole in an array) is recorded in session.warnings, because it is practically
	always a mistake.
]]

return function(engine, Instances, scheduler, signals)
	local Remotes = {}
	local RAW = "\0raw"
	local fail = engine.fail
	local session = engine.session
	local network = engine.network

	-- ------------------------------------------------------------ copying arguments
	-- encode() makes a tree that holds nothing the sender could still change and estimates its size on the wire.
	-- decode() builds fresh values from it for one receiver. Tables, buffers and instances become small boxes.

	local TABLE, BUFFER, INSTANCE = 1, 2, 3
	local MAX_UNRELIABLE = 1000 -- bytes

	-- Rough sizes in bytes, with one byte for the type.
	local SIZES = {
		["nil"] = 1,
		boolean = 2,
		number = 9,
		vector = 13,
		Vector3 = 13,
		Vector2 = 9,
		CFrame = 20,
		Color3 = 13,
		UDim = 9,
		UDim2 = 17,
		Rect = 17,
		Ray = 25,
		BrickColor = 3,
		EnumItem = 5,
		Enum = 3,
		NumberRange = 9,
		NumberSequence = 26,
		NumberSequenceKeypoint = 13,
		ColorSequence = 34,
		ColorSequenceKeypoint = 17,
		Region3 = 25,
		Region3int16 = 13,
		Vector3int16 = 7,
		Vector2int16 = 5,
		PhysicalProperties = 21,
		PathWaypoint = 18,
		DateTime = 9,
		Font = 24,
		Axes = 2,
		Faces = 2,
		Content = 24,
	}
	local ENVELOPE = 9 -- which remote, how many arguments

	local encodeValue

	local function problem(context, text)
		engine.warn(context.peer, `{context.remote}: {text}`)
	end

	-- Roblox sends a table either as an array (1, 2, 3, ...) or as a dictionary with string keys.
	local function encodeTable(value, context)
		if context.open[value] then
			fail("tables cannot be cyclic")
		end
		context.open[value] = true
		context.size += 3
		local out = {}
		local length = 0
		while rawget(value, length + 1) ~= nil do
			length += 1
			out[length] = encodeValue(rawget(value, length), context)
		end
		local lostNumber, lostKey, converted = nil, nil, nil
		for key, item in next, value do
			local isNumber = type(key) == "number"
			if isNumber and key >= 1 and key <= length and key % 1 == 0 then
				continue
			elseif length > 0 then
				if isNumber then
					lostNumber = key
				else
					lostKey = key
				end
			else
				if type(key) ~= "string" then
					converted = key
				end
				key = tostring(key)
				context.size += #key + 1
				out[key] = encodeValue(item, context)
			end
		end
		if lostNumber then
			problem(
				context,
				`an array with a hole was passed, everything after the first nil is lost (index {lostNumber})`
			)
		end
		if lostKey ~= nil then
			problem(
				context,
				`a mixed table was passed, its non-array part is lost (key "{tostring(lostKey)}")`
			)
		end
		if converted ~= nil then
			problem(
				context,
				`a table key of type {typeof(converted)} arrives as a string ({tostring(converted)})`
			)
		end
		context.open[value] = nil
		return { TABLE, out }
	end

	function encodeValue(value, context)
		local kind = typeof(value)
		if kind == "string" then
			context.size += #value + 2
			return value
		elseif kind == "table" then
			return encodeTable(value, context)
		elseif kind == "buffer" then
			local length = buffer.len(value)
			context.size += length + 3
			local copy = buffer.create(length)
			buffer.copy(copy, 0, value)
			return { BUFFER, copy }
		elseif kind == "Instance" then
			if context.isLocal then
				return value
			end
			context.size += 6
			return { INSTANCE, value[RAW].id }
		elseif SIZES[kind] then
			context.size += SIZES[kind]
			return value
		elseif context.isLocal then
			return value
		end
		problem(context, `a {kind} was passed, it arrives as nil`)
		return nil
	end

	local function encode(peer, remote, isLocal, ...)
		local context = {
			peer = peer,
			remote = Instances.fullName(remote),
			isLocal = isLocal,
			open = {},
			size = ENVELOPE,
		}
		local values = table.pack(...)
		for index = 1, values.n do
			values[index] = encodeValue(values[index], context)
		end
		return values, context.size
	end

	local function decodeValue(value, receiver)
		if type(value) ~= "table" then
			return value
		end
		local kind, content = value[1], value[2]
		if kind == INSTANCE then
			local raw = if content then receiver.byId[content] else nil
			return if raw then raw.instance else nil
		elseif kind == BUFFER then
			local copy = buffer.create(buffer.len(content))
			buffer.copy(copy, 0, content)
			return copy
		end
		local out = {}
		for key, item in content do
			out[key] = decodeValue(item, receiver)
		end
		return out
	end

	local function decode(values, receiver)
		local out = table.create(values.n)
		for index = 1, values.n do
			out[index] = decodeValue(values[index], receiver)
		end
		return unpack(out, 1, values.n)
	end

	-- ------------------------------------------------------------ arriving events

	local QUEUE_LIMIT = 256 -- events that wait for a first handler

	local function withSender(sender, values, receiver)
		return sender, decode(values, receiver)
	end

	local function emit(raw, eventName, sender, values)
		local signal = raw.events[eventName]
		if sender then
			signals.fireEach(signal, withSender, sender, values, raw.peer)
		else
			signals.fireEach(signal, decode, values, raw.peer)
		end
	end

	local function hasHandler(raw, eventName)
		local signal = if raw.events then raw.events[eventName] else nil
		return signal ~= nil and signal.connections[1] ~= nil
	end

	local function arrived(raw, eventName, sender, values)
		if hasHandler(raw, eventName) then
			emit(raw, eventName, sender, values)
		elseif raw.className == "RemoteEvent" then
			raw.waitingEvents = raw.waitingEvents or {}
			if #raw.waitingEvents < QUEUE_LIMIT then
				table.insert(raw.waitingEvents, { sender, values })
			elseif not raw.queueWarned then
				raw.queueWarned = true
				engine.warn(
					raw.peer,
					`Remote event invocation queue exhausted for {Instances.fullName(raw)}; did you forget to implement {eventName}?`
				)
			end
		end
	end

	local function flushWaiting(eventName)
		return function(_, self)
			local raw = self[RAW]
			while raw.waitingEvents and raw.waitingEvents[1] and hasHandler(raw, eventName) do
				local entry = table.remove(raw.waitingEvents, 1)
				emit(raw, eventName, entry[1], entry[2])
			end
		end
	end

	-- A message for a remote that has not been replicated to this client yet waits for it.
	local function whenKnown(client, id, callback, ...)
		local raw = client.byId[id]
		if raw then
			callback(raw, ...)
		else
			client.waitingRemotes[id] = client.waitingRemotes[id] or {}
			table.insert(client.waitingRemotes[id], { callback, ... })
		end
	end

	local function ifKnown(client, id, callback, ...)
		local raw = client.byId[id]
		if raw then
			callback(raw, ...)
		end
	end

	function Remotes.instanceArrived(client, raw)
		local waiting = client.waitingRemotes[raw.id]
		if waiting then
			client.waitingRemotes[raw.id] = nil
			for _, message in waiting do
				message[1](raw, unpack(message, 2))
			end
		end
	end

	engine.onPeer(function(peer)
		peer.waitingRemotes = {}
		peer.invocations = {} -- RemoteFunction calls that wait for an answer
	end)

	-- ------------------------------------------------------------ limits for clients

	local RATE_LIMIT = 500 -- messages per second, per client and type of remote

	-- Returns how long the message is held back, or nil when it is dropped.
	local function throttle(client, className)
		client.sentRates = client.sentRates or {}
		local rate = client.sentRates[className]
		if not rate or session.now >= rate.from + 1 then
			rate = { from = session.now, count = 0 }
			client.sentRates[className] = rate
		end
		rate.count += 1
		if rate.count <= RATE_LIMIT then
			return 0
		elseif rate.count == RATE_LIMIT + 1 then
			engine.warn(
				client,
				`{client.name} fired {className}s more than {RATE_LIMIT} times in one second; Roblox delays or drops the rest`
			)
		end
		return if className == "UnreliableRemoteEvent" then nil else rate.count // RATE_LIMIT
	end

	-- ------------------------------------------------------------ RemoteEvent and UnreliableRemoteEvent

	local function serverOnly(peer, raw, method)
		if not peer.isServer then
			fail(`{method} can only be called from the server`)
		end
		return raw
	end

	local function clientOnly(peer, raw, method)
		if peer.isServer then
			fail(`{method} can only be called from the client`)
		end
		return raw
	end

	local function fitsUnreliable(peer, raw, size)
		if raw.className == "UnreliableRemoteEvent" and size > MAX_UNRELIABLE then
			engine.warn(
				peer,
				`{Instances.fullName(raw)}: the event was dropped, its payload (about {size} bytes) exceeds the limit of {MAX_UNRELIABLE} bytes by {size - MAX_UNRELIABLE}`
			)
			return false
		end
		return true
	end

	local function channelOf(raw)
		return if raw.className == "RemoteEvent" then "remotes" else "unreliable"
	end

	local function sendToClient(raw, client, values)
		if not client.onServer or client.disconnected then
			return
		end
		if raw.scope == nil or (raw.scope ~= "everyone" and raw.scope ~= client) then
			return -- the client cannot see this remote
		end
		local channel = channelOf(raw)
		local handler = if channel == "remotes" then whenKnown else ifKnown
		network.deliver(
			session.server,
			client,
			channel,
			handler,
			client,
			raw.id,
			arrived,
			"OnClientEvent",
			false,
			values
		)
	end

	local function fireClient(peer, self, player, ...)
		local raw = serverOnly(peer, self[RAW], "FireClient")
		local values, size = encode(peer, raw, false, ...)
		if fitsUnreliable(peer, raw, size) then
			sendToClient(raw, player[RAW].client, values)
		end
	end

	local function fireAllClients(peer, self, ...)
		local raw = serverOnly(peer, self[RAW], "FireAllClients")
		local values, size = encode(peer, raw, false, ...)
		if fitsUnreliable(peer, raw, size) then
			for _, client in session.clients do
				sendToClient(raw, client, values)
			end
		end
	end

	local function receiveFromClient(client, id, values)
		local raw = session.server.byId[id]
		if raw and client.serverPlayer then
			arrived(raw, "OnServerEvent", client.serverPlayer, values)
		end
	end

	local function sendToServer(peer, raw, values)
		if not raw.id then
			engine.warn(
				peer,
				`{Instances.fullName(raw)} was created by this client, the server will never see what it sends`
			)
			return
		end
		network.deliver(peer, session.server, channelOf(raw), receiveFromClient, peer, raw.id, values)
	end

	local function fireServer(peer, self, ...)
		local raw = clientOnly(peer, self[RAW], "FireServer")
		local values, size = encode(peer, raw, false, ...)
		if not fitsUnreliable(peer, raw, size) then
			return
		end
		local held = throttle(peer, raw.className)
		if held == 0 then
			sendToServer(peer, raw, values)
		elseif held then
			engine.delay(peer, held, sendToServer, peer, raw, values)
		end
	end

	local function sideOnly(isServer, name)
		return function(peer)
			if peer.isServer ~= isServer then
				fail(`{name} can only be used on the {if isServer then "server" else "client"}`)
			end
		end
	end

	for _, className in { "RemoteEvent", "UnreliableRemoteEvent" } do
		engine.methods(className, {
			FireClient = fireClient,
			FireAllClients = fireAllClients,
			FireServer = fireServer,
		})
		local flushServer, flushClient = flushWaiting("OnServerEvent"), flushWaiting("OnClientEvent")
		local checkServer, checkClient = sideOnly(true, "OnServerEvent"), sideOnly(false, "OnClientEvent")
		engine.connected(className, {
			OnServerEvent = function(peer, self)
				checkServer(peer)
				flushServer(peer, self)
			end,
			OnClientEvent = function(peer, self)
				checkClient(peer)
				flushClient(peer, self)
			end,
		})
	end

	-- ------------------------------------------------------------ RemoteFunction

	local nextCall = 0

	-- Back on the calling side.
	local function answered(caller, callId, ok, values)
		local call = caller.invocations[callId]
		if not call then
			return
		end
		caller.invocations[callId] = nil
		if ok then
			scheduler.resume(caller, call.thread, true, decode(values, caller))
		else
			scheduler.resume(caller, call.thread, false, values)
		end
	end

	-- Runs the callback in a thread of its own; an error goes back to the caller.
	local function answer(receiver, caller, callId, callback, remote, sender, values)
		local function reply(ok, result)
			network.deliver(receiver, caller, "functions", answered, caller, callId, ok, result)
		end
		local thread = coroutine.create(function()
			local results
			if sender then
				results = table.pack(callback(sender, decode(values, receiver)))
			else
				results = table.pack(callback(decode(values, receiver)))
			end
			reply(true, (encode(receiver, remote, false, unpack(results, 1, results.n))))
		end)
		scheduler.onError[thread] = function(message)
			reply(false, message)
		end
		scheduler.resume(receiver, thread)
	end

	local function request(raw, callbackName, caller, callId, sender, values)
		local receiver = raw.peer
		local callback = if raw.callbacks then raw.callbacks[callbackName] else nil
		if callback then
			answer(receiver, caller, callId, callback, raw, sender, values)
			return
		end
		raw.waitingCalls = raw.waitingCalls or {}
		if #raw.waitingCalls < QUEUE_LIMIT then
			table.insert(raw.waitingCalls, { caller, callId, sender, values })
		end
	end

	local function callbackAssigned(name, side)
		local check = sideOnly(side == "server", name)
		return function(peer, self, callback)
			check(peer)
			local raw = self[RAW]
			local waiting = raw.waitingCalls
			if callback and waiting then
				raw.waitingCalls = nil
				for _, entry in waiting do
					request(raw, name, unpack(entry, 1, 4))
				end
			end
		end
	end
	engine.callbacks("RemoteFunction", {
		OnServerInvoke = callbackAssigned("OnServerInvoke", "server"),
		OnClientInvoke = callbackAssigned("OnClientInvoke", "client"),
	})

	-- Suspends the caller until answered() resumes it. `partner`: the client on the other end, if the server calls.
	local function awaitAnswer(caller, partner)
		nextCall += 1
		local callId = nextCall
		caller.invocations[callId] = { thread = coroutine.running(), partner = partner }
		return callId
	end

	local function unwrap(ok, ...)
		if not ok then
			fail((...))
		end
		return ...
	end

	engine.methods("RemoteFunction", {
		InvokeServer = function(peer, self, ...)
			local raw = clientOnly(peer, self[RAW], "InvokeServer")
			local values = encode(peer, raw, false, ...)
			local callId = awaitAnswer(peer, nil)
			local id = raw.id
			network.deliver(peer, session.server, "functions", function()
				local target = if id then session.server.byId[id] else nil
				if target and peer.serverPlayer then
					request(target, "OnServerInvoke", peer, callId, peer.serverPlayer, values)
				end
			end)
			return unwrap(coroutine.yield())
		end,
		InvokeClient = function(peer, self, player, ...)
			local raw = serverOnly(peer, self[RAW], "InvokeClient")
			local client = player[RAW].client
			local values = encode(peer, raw, false, ...)
			if client.gone or client.disconnected then
				fail("Player disconnected during remote call")
			end
			local callId = awaitAnswer(peer, client)
			network.deliver(
				peer,
				client,
				"functions",
				whenKnown,
				client,
				raw.id,
				request,
				"OnClientInvoke",
				peer,
				callId,
				false,
				values
			)
			return unwrap(coroutine.yield())
		end,
	})

	engine.onPeerRemoved(function(client)
		local server = session.server
		for callId, call in server.invocations do
			if call.partner == client then
				server.invocations[callId] = nil
				engine.defer(server, function()
					scheduler.resume(server, call.thread, false, "Player disconnected during remote call")
				end)
			end
		end
	end)

	-- ------------------------------------------------------------ bindables

	engine.methods("BindableEvent", {
		Fire = function(peer, self, ...)
			local raw = self[RAW]
			if hasHandler(raw, "Event") then
				emit(raw, "Event", nil, (encode(peer, raw, true, ...)))
			end
		end,
	})

	engine.methods("BindableFunction", {
		Invoke = function(peer, self, ...)
			local raw = self[RAW]
			local values = encode(peer, raw, true, ...)
			local callback = if raw.callbacks then raw.callbacks.OnInvoke else nil
			if not callback then
				raw.waitingThreads = raw.waitingThreads or {}
				table.insert(raw.waitingThreads, coroutine.running())
				callback = coroutine.yield()
			end
			local results = table.pack(callback(decode(values, peer)))
			return decode((encode(peer, raw, true, unpack(results, 1, results.n))), peer)
		end,
	})
	engine.callbacks("BindableFunction", {
		OnInvoke = function(peer, self, callback)
			local raw = self[RAW]
			local waiting = raw.waitingThreads
			if callback and waiting then
				raw.waitingThreads = nil
				for _, thread in waiting do
					scheduler.enqueueThread(peer, thread, callback)
				end
			end
		end,
	})

	return Remotes
end
