--!strict
--[[
	How much this device can take: 1 = phones that struggle, 2 = normal, 3 = plenty.
	Starts with a guess and goes down when frames take too long. It never goes up again by itself,
	so that the picture does not flicker between two levels. A headset needs twice as many frames to feel well.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Device = require(script.Parent.Device)
local Signal = require(ReplicatedStorage.Shared.Signal)

local Quality = {
	level = 3,
	changed = Signal.new(), -- (level)
}

local automatic = true
local ENOUGH = if Device.vr then 62 else 27 -- frames per second; phones that save their battery stop at 30
local looking = true -- nobody plays in a window without focus, and Roblox gives it fewer frames
local lookedAway = false

local function set(level: number)
	if level ~= Quality.level then
		Quality.level = level
		Quality.changed:fire(level)
	end
end

-- "auto", "low", "medium" or "high"
function Quality.choose(choice: string)
	automatic = choice == "auto"
	if choice == "low" then
		set(1)
	elseif choice == "medium" then
		set(2)
	elseif choice == "high" then
		set(3)
	end
end

if Device.vr or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled) then
	Quality.level = 2
end

UserInputService.WindowFocusReleased:Connect(function()
	looking, lookedAway = false, true
end)
UserInputService.WindowFocused:Connect(function()
	looking = true
end)

-- Watches the average frame time. Loading a hole causes short hiccups, those do not count.
task.spawn(function()
	local slow = 0
	while true do
		local frames = 0
		lookedAway = not looking
		local connection = RunService.Heartbeat:Connect(function()
			frames += 1
		end)
		task.wait(3)
		connection:Disconnect()
		slow = if frames / 3 < ENOUGH and not lookedAway then slow + 1 else 0
		if automatic and slow >= 3 and Quality.level > 1 then
			slow = 0
			set(Quality.level - 1)
		end
	end
end)

return Quality
