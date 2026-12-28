--!nonstrict
-- Members shared by every Pages class (data store listings, friend lists, ...). See logic/NewPages.luau.

return function(engine)
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)

	engine.getters("Pages", {
		IsFinished = function(_, self)
			return engine.raw(self).listing:isFinished()
		end,
	})

	engine.methods("Pages", {
		GetCurrentPage = function(_, self)
			return engine.raw(self).listing:current()
		end,
		AdvanceToNextPageAsync = function(peer, self)
			WebCall.wait(peer, "pages")
			if not engine.raw(self).listing:advance() then
				engine.fail("No pages to advance to")
			end
		end,
	})
end
