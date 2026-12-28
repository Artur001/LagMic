--!nonstrict
-- session:clearCloud() forgets everything saved in data stores, memory stores and badges by any session of this
-- process, plus who listens to which message topic. Tests that need a clean start call it right after launch.

return function(engine)
	local Shared = engine.include("services/logic/SharedCloud.luau")

	engine.sessionMethods({
		clearCloud = function()
			table.clear(Shared)
		end,
	})
end
