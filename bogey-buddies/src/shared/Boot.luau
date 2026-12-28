--!strict
--[[
	Starts one side of the game. Every module in `folder` is one part of it. All of them are loaded first, then `init`
	connects them to each other (must not wait), then `start` sets them in motion. If one fails, the others go on: a
	broken leaderboard must never stop a round of golf. One line in the Output window says how it went.
]]

local Config = require(script.Parent.Config)

local Boot = {}

function Boot.run(side: string, folder: Instance)
	local parts: { [string]: any } = {}
	local count = 0
	local failed: { string } = {}

	local function attempt(name: string, step: string, run: () -> any): any
		local ok, result = xpcall(run, debug.traceback)
		if ok then
			return result
		end
		if not table.find(failed, name) then
			table.insert(failed, name)
		end
		warn(`[{name}] {step} failed: {result}`)
		return nil
	end

	for _, module in folder:GetChildren() do
		if module:IsA("ModuleScript") then
			count += 1
			parts[module.Name] = attempt(module.Name, "loading", function()
				return (require :: any)(module)
			end)
		end
	end
	for name, part in parts do
		if part.init then
			attempt(name, "init", part.init)
		end
	end
	for name, part in parts do
		if part.start then
			task.spawn(attempt, name, "start", part.start)
		end
	end

	if #failed == 0 then
		print(`{Config.GAME_NAME}: {side} started, all {count} parts are running`)
	else
		table.sort(failed)
		warn(
			`{Config.GAME_NAME}: {side} started, but {#failed} of {count} parts failed: {table.concat(
				failed,
				", "
			)}. The lines above say why.`
		)
	end
end

return Boot
