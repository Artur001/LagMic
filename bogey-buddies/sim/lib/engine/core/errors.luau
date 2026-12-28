--!strict
--[[
	Raises an API error that points at the script line which used the API, like the engine does.
	Engine files are compiled with chunk names that start with "[engine]", so the first other frame is the caller.
]]

local function fail(message: string): never
	for level = 2, 60 do
		local source, line = debug.info(level, "sl")
		if not source then
			break
		end
		if line > 0 and string.sub(source, 1, 8) ~= "[engine]" then
			error(`{source}:{line}: {message}`, 0)
		end
	end
	error(message, 0)
end

return { fail = fail }
