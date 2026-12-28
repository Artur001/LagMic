--!nonstrict
-- VRService: nobody plays in VR here. Everything answers "not enabled", so games take their normal path.

return function(engine)
	engine.getters("VRService", {
		VREnabled = function()
			return false
		end,
	})

	engine.methods("VRService", {
		GetUserCFrame = function()
			return engine.datatypes.CFrame.identity
		end,
		GetUserCFrameEnabled = function()
			return false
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
end
