--!nonstrict
-- The checks most services start with: called from the right side, with the right player.

return function(engine)
	local Guards = {}

	function Guards.server(peer, api: string)
		if not peer.isServer then
			engine.fail(`{api} can only be called from the server`)
		end
	end

	function Guards.client(peer, api: string)
		if peer.isServer then
			engine.fail(`{api} can only be called from the client`)
		end
	end

	function Guards.player(player, api: string)
		if not engine.isA(player, "Player") then
			engine.fail(`{api} needs a Player`)
		end
	end

	function Guards.localPlayer(peer, player, api: string)
		Guards.client(peer, api)
		if player ~= peer.player then
			engine.fail(`{api} can only be called for the local player`)
		end
	end

	-- Studio is the default, as for RunService:IsStudio().
	function Guards.isStudio(): boolean
		return engine.session.options.studio ~= false
	end

	return Guards
end
