--!nonstrict
-- Runs the function a script gives to an UpdateAsync. Roblox forbids yielding in there.

return function(engine)
	return function(transform, ...): ...any
		local thread = coroutine.create(transform)
		local results = table.pack(coroutine.resume(thread, ...))
		if not results[1] then
			engine.fail(tostring(results[2]))
		elseif coroutine.status(thread) ~= "dead" then
			coroutine.close(thread)
			engine.fail("Callbacks cannot yield")
		end
		return table.unpack(results, 2, results.n)
	end
end
