--!nonstrict
--[[
	Repeats on the clients what the server just did to an instance (sound:Play(), emitter:Emit()), one
	network delay later. An instance that was created a moment ago may still be on its way, so this waits
	for it a little.
]]

local PATIENCE_SECONDS = 3

return function(engine)
	local session = engine.session
	local OnClients = {}

	type Action = (client: any, copy: any) -> () -- copy: the client's own version of the instance

	function OnClients.one(client: any, instance: any, action: Action)
		engine.delay(client, client.options.latency or 0, function()
			local giveUpAt = session.now + PATIENCE_SECONDS
			local copy = engine.counterpart(instance, client)
			while not copy and session.now < giveUpAt and not engine.raw(instance).destroyed do
				engine.yieldFor(client, 0)
				copy = engine.counterpart(instance, client)
			end
			if copy then
				action(client, copy)
			end
		end)
	end

	function OnClients.all(instance: any, action: Action)
		for _, client in session.clients do
			OnClients.one(client, instance, action)
		end
	end

	return OnClients
end
