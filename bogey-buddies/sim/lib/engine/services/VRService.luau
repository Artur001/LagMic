--!nonstrict
--[[
	VRService. A client joins with `vr = true` to play with a headset; its controllers arrive as a gamepad, so give it
	`input = "Gamepad"` too. Tests move the head and the hands: client:moveVr("RightHand", CFrame.new(...)), in studs
	relative to the camera as GetUserCFrame returns them. The picture itself is not simulated.
]]

return function(engine)
	local CFrame, UserCFrame = engine.datatypes.CFrame, engine.Enum.UserCFrame
	local places = setmetatable({}, { __mode = "k" }) -- peer -> UserCFrame -> CFrame

	local function vr(peer): boolean
		return peer.options.vr == true
	end

	engine.getters("VRService", { VREnabled = vr })
	engine.getters("UserInputService", { VREnabled = vr })

	engine.methods("VRService", {
		GetUserCFrame = function(peer, _, kind)
			return places[peer] and places[peer][kind] or CFrame.identity
		end,
		GetUserCFrameEnabled = function(peer)
			return vr(peer)
		end,
		GetTouchpadMode = function()
			return engine.Enum.VRTouchpadMode.Touch
		end,
		SetTouchpadMode = function() end,
		RecenterUserHeadCFrame = function() end,
		RequestNavigation = function(_, self, cframe, inputUserCFrame)
			engine.fire(self, "NavigationRequested", cframe, inputUserCFrame)
		end,
	})

	engine.clientMethods({
		moveVr = function(peer, name: string, place)
			places[peer] = places[peer] or {}
			places[peer][UserCFrame[name]] = place
			engine.fire(engine.service(peer, "VRService"), "UserCFrameChanged", UserCFrame[name], place)
		end,
	})
end
