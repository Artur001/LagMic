--!strict
--[[
	Starts the client. Every module in Controllers is one part of the game. All of them are loaded
	first, then `init` connects them to each other (must not wait), then `start` sets them in motion.
	If one fails, the others go on: a broken shop window must never stop a round of golf.
]]

-- Everything that is part of the place has arrived after this, so no module needs to wait for another one.
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local controllers: { [string]: any } = {}

local function attempt(name: string, step: string)
	local run = controllers[name][step]
	if run then
		local ok, problem = xpcall(run, debug.traceback)
		if not ok then
			warn(`[{name}] {step} failed: {problem}`)
		end
	end
end

for _, module in script:WaitForChild("Controllers"):GetChildren() do
	if module:IsA("ModuleScript") then
		local ok, result = xpcall(function()
			return (require :: any)(module)
		end, debug.traceback)
		if ok then
			controllers[module.Name] = result
		else
			warn(`[{module.Name}] could not be loaded: {result}`)
		end
	end
end
for name in controllers do
	attempt(name, "init")
end
for name in controllers do
	task.spawn(attempt, name, "start")
end
