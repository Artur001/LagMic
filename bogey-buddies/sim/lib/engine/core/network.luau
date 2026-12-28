--!strict
--[[
	Messages between the server and a client. Each direction has ordered channels ("data" for replication, "remotes"),
	which never overtake themselves but may overtake each other, and "unreliable", which loses and reorders.
	That is what Roblox promises: remote events keep their order, but not relative to replicated changes.
]]

return function(engine, scheduler, options)
	local Network = {}
	local session = engine.session
	local LOSS = options.loss or 0

	local function delayFor(client)
		local settings = client.options
		return settings.latency + settings.jitter * engine.random()
	end

	-- Calls handler(...) on `to` when the message arrives.
	function Network.deliver(from, to, channel, handler, ...)
		local client = if from.isServer then to else from
		if client.gone or to.gone then
			return
		end
		local arrival = session.now + delayFor(client)
		if channel == "unreliable" then
			if engine.random() < LOSS then
				return
			end
		else
			local key = channel .. (if from.isServer then "Down" else "Up")
			arrival = math.max(arrival, client.arrivals[key] or 0)
			client.arrivals[key] = arrival
		end
		scheduler.schedule(to.inbox, arrival, handler, ...)
	end

	function Network.receive(peer)
		local inbox = peer.inbox
		local now = session.now + 1e-9
		if not inbox[1] or inbox[1][1] > now then
			return
		end
		while inbox[1] and inbox[1][1] <= now do
			local message = scheduler.pop(inbox)
			message[3](unpack(message, 4))
		end
		scheduler.flush(peer)
	end

	function Network.send(peer)
		if peer.isServer then
			engine.replication.send()
		else
			engine.characters.sendOwnMovement(peer)
		end
	end

	return Network
end
