--!strict
--[[
	Finds a controller when it is needed, not when this file loads. The screen talks to the menu, the
	camera, the friends list and so on, and some of them talk to the screen: requiring each other at the
	top would go round in circles. Returns nil when that part of the game could not be loaded.
]]

local controllers = script.Parent.Parent.Controllers

local found: { [string]: any } = {}

local function others(name: string): any
	local known = found[name]
	if known == nil then
		local module = controllers:FindFirstChild(name)
		local ok, result = false, nil
		if module then
			ok, result = pcall(require :: any, module)
		end
		known = if ok then result else false
		found[name] = known
	end
	return known or nil
end

return others
