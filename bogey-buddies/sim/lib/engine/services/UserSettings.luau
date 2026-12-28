--!nonstrict
--[[
	UserSettings():GetService("UserGameSettings"): what a player has chosen in Roblox's own menu. Camera and
	input code of a game has to respect it.

	Option per client (session:addClient), property names with their values:
		gameSettings = { MouseSensitivity = 2, SavedQualityLevel = "QualityLevel3", CameraYInverted = true, Fullscreen = true }
]]

-- 1 is the middle of the sliders in the menu.
local DEFAULTS = { MouseSensitivity = 1, GamepadCameraSensitivity = 1 }
local OWN_SERVICE = "UserGameSettings"

return function(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)

	engine.onPeer(function(peer)
		peer.userSettings = engine.new(peer, "UserSettings")
		local settings = engine.new(peer, OWN_SERVICE, peer.userSettings)
		settings.Name = "GameSettings"
		for _, values in { DEFAULTS, peer.options.gameSettings or {} } do
			for property, value in values do
				engine.setInternal(settings, property, value)
			end
		end
	end)

	-- Not a service of the game, so the normal GetService does not know it.
	engine.methods("UserSettings", {
		GetService = function(_, self, name)
			return self:FindFirstChildOfClass(name) or engine.fail(`'{name}' is not a valid Service name`)
		end,
	})

	engine.methods("UserGameSettings", {
		GetCameraYInvertValue = function(_, self)
			return if engine.raw(self).props.CameraYInverted then -1 else 1
		end,
		InFullScreen = function(_, self)
			return engine.raw(self).props.Fullscreen
		end,
		InStudioMode = function()
			return Guards.isStudio()
		end,
	})
end
