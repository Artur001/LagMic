--!nonstrict
--[[
	A call to one of Roblox's web services: it takes a moment and it can fail. Tests steer each group
	of services through session.options[group], at launch or at any time later:

		latency   seconds one call takes (default 0.1)
		fail      true: every call fails with the usual error
		          a text: every call fails with this text
		          function(api): decide per call, return nil, true or a text
]]

local DEFAULT_LATENCY = 0.1

return function(engine)
	local WebCall = {}

	function WebCall.options(group: string)
		return engine.session.options[group] or {}
	end

	-- The error a call should raise now, or nil when it works.
	function WebCall.problem(group: string, api: any, usualError: string): string?
		local fail = WebCall.options(group).fail
		if type(fail) == "function" then
			fail = fail(api)
		end
		return if fail == true then usualError else fail or nil
	end

	function WebCall.wait(peer, group: string)
		engine.yieldFor(peer, WebCall.options(group).latency or DEFAULT_LATENCY)
	end

	-- Yields like a real request, then raises the error a test asked for.
	function WebCall.call(peer, group: string, api: string, usualError: string?)
		WebCall.wait(peer, group)
		local problem =
			WebCall.problem(group, api, usualError or `{api} failed: HTTP 500 (Internal Server Error)`)
		if problem then
			engine.fail(problem)
		end
	end

	return WebCall
end
