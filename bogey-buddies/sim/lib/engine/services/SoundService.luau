--!nonstrict
-- SoundService: the listener and PlayLocalSound. Sounds themselves are in Sound.luau.

return function(engine)
	local Assets = engine.include("services/logic/Assets.luau")(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)
	local Hearing = engine.include("services/logic/Hearing.luau")(engine)

	local WANTED =
		{ Camera = "nil", CFrame = "CFrame", ObjectPosition = "Instance", ObjectCFrame = "Instance" }

	engine.methods("SoundService", {
		SetListener = function(peer, _, listenerType, target)
			Guards.client(peer, "SoundService:SetListener")
			local wanted = WANTED[listenerType.Name]
			if typeof(target) ~= wanted then
				engine.fail(
					`SoundService:SetListener: {listenerType.Name} needs a {wanted}, got {typeof(target)}`
				)
			end
			local listener = Hearing.listener(peer)
			listener.type, listener.target = listenerType, target
		end,

		GetListener = function(peer)
			local listener = Hearing.listener(peer)
			return listener.type, listener.target
		end,

		GetMixerTime = function()
			return engine.session.now
		end,

		-- Scripts never get to see the copy that plays, so only the log knows about it.
		PlayLocalSound = function(peer, _, sound)
			Guards.client(peer, "SoundService:PlayLocalSound")
			if not engine.isA(sound, "Sound") then
				engine.fail("SoundService:PlayLocalSound needs a Sound")
			end
			local id = Hearing.contentOf(sound)
			Assets.fetch(peer, id, "Sound", function(loaded)
				if loaded then
					Hearing.record(peer, sound, false)
				else
					engine.warn(peer, `Failed to load sound {id}: Unable to download sound data`)
				end
			end)
		end,
	})
end
