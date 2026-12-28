--!strict
--[[
	The player's settings on this device. They work at once and are saved with the profile; until the
	profile has arrived (or if saving is not possible) the defaults apply.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Profile = require(ReplicatedStorage.Shared.Profile)
local Quality = require(script.Parent.Parent.Quality)
local State = require(script.Parent.State)

local Settings = {}

local values: { [string]: any } = table.clone(Profile.new().settings) :: any
local watchers: { [string]: { (any) -> () } } = {}
local unsaved: { [string]: any } = {}
local saving = false

local function apply(name: string, value: any)
	if values[name] ~= value then
		values[name] = value
		for _, callback in watchers[name] or {} do
			task.spawn(callback, value)
		end
	end
end

function Settings.get(name: string): any
	return values[name]
end

-- Changes a setting and saves it a moment later (sliders change it many times).
function Settings.set(name: string, value: any)
	apply(name, value)
	unsaved[name] = value
	if not saving then
		saving = true
		task.delay(1, function()
			saving = false
			State.act("Settings", unsaved)
			unsaved = {}
		end)
	end
end

-- Calls the function now and whenever the setting changes.
function Settings.watch(name: string, callback: (any) -> ())
	watchers[name] = watchers[name] or {}
	table.insert(watchers[name], callback)
	task.spawn(callback, values[name])
end

function Settings.init()
	State.told:connect(function(name: string, payload: any)
		if name == "Profile" then
			for key, value in payload.settings do
				if unsaved[key] == nil then
					apply(key, value)
				end
			end
		end
	end)
	Settings.watch("quality", Quality.choose)
end

return Settings
