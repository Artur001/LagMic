--!strict
--[[
	Starts the server. Every module in Services is one part of the game. All of them are loaded
	first, then `init` connects them to each other (must not wait), then `start` sets them in motion.
	If one fails, the others go on: a broken leaderboard must never stop a round of golf.
]]

local Players = game:GetService("Players")

-- Avatars appear when Gallery decides where.
Players.CharacterAutoLoads = false

local services: { [string]: any } = {}

local function attempt(name: string, step: string)
	local run = services[name][step]
	if run then
		local ok, problem = xpcall(run, debug.traceback)
		if not ok then
			warn(`[{name}] {step} failed: {problem}`)
		end
	end
end

for _, module in script.Services:GetChildren() do
	if module:IsA("ModuleScript") then
		local ok, result = xpcall(function()
			return (require :: any)(module)
		end, debug.traceback)
		if ok then
			services[module.Name] = result
		else
			warn(`[{module.Name}] could not be loaded: {result}`)
		end
	end
end
for name in services do
	attempt(name, "init")
end
for name in services do
	task.spawn(attempt, name, "start")
end
