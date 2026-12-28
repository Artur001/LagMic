--!strict
--[[
	Asks the server for something on behalf of a button: ask("Buy", "skin:marble") waits and returns whether it worked,
	and the answer. The player hears about a failure in a friendly way. The same question is never on its way twice.
]]

local Controllers = script.Parent.Parent.Parent.Controllers
local State = require(Controllers.State)
local Toasts = require(Controllers.Toasts)

local FAILED = "That did not work. Try it again in a moment!"
local FRIENDLIER: { [string]: string } = {
	["No connection"] = "No connection right now. Try it again in a moment!",
	["Slow down a little"] = "One moment, that was very quick!",
	["Something went wrong"] = FAILED,
	["Unknown request"] = FAILED,
	["Unknown command"] = FAILED,
}

local underway: { [string]: boolean } = {}

local function write(argument: any): string
	if type(argument) ~= "table" then
		return tostring(argument)
	end
	local names = {}
	for name in argument do
		table.insert(names, tostring(name))
	end
	table.sort(names)
	return table.concat(names, ",")
end

local function ask(name: string, ...: any): (boolean, any)
	local key = name
	for _, argument in { ... } do
		key ..= " " .. write(argument)
	end
	if underway[key] then
		return false, nil
	end
	underway[key] = true
	local ok, answer = State.request(name, ...)
	underway[key] = nil
	if not ok then
		local reason = if type(answer) == "string" and answer ~= "" then answer else FAILED
		Toasts.show(FRIENDLIER[reason] or reason, "info", "info")
	end
	return ok, answer
end

return ask
