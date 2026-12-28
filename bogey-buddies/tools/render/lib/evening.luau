-- Prints the light of the clubhouse as JSON for hole.mjs: rosim tools/render/lib/evening.luau
-- It is a plain table, but the file asks for the type of a course, so the few names it needs are given here.
local path = "src/client/Avatars/Club/Evening.luau"
local nothing = setmetatable({}, {
	__index = function(self)
		return self
	end,
	__call = function(self)
		return self
	end,
})
local env = setmetatable({
	game = nothing,
	require = function()
		return nothing
	end,
}, { __index = getfenv() })
host.write(host.jsonEncode(assert(host.compile(host.readFile(path), `={path}`, env))()))
