--!nonstrict
--[[
	ReplicatedFirst: Roblox's own loading picture, which a game may take away. client.defaultLoadingScreen says whether it is
	still there; Roblox takes it away itself once the game has loaded.
]]

return function(engine)
	engine.onPeer(function(peer)
		peer.defaultLoadingScreen = not peer.isServer
	end)

	engine.methods("ReplicatedFirst", {
		RemoveDefaultLoadingScreen = function(peer)
			if peer.isServer then
				engine.fail("RemoveDefaultLoadingScreen can only be called from a client")
			end
			peer.defaultLoadingScreen = false
		end,
	})
end
