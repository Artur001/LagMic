--!strict
--[[
	What this player sits in front of. `screen` says how large and how far away the picture is, `input` what the hands
	hold at the moment: somebody can pick up a gamepad or tap the screen in the middle of a match, then `changed` fires.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")

local Signal = require(ReplicatedStorage.Shared.Signal)

export type Screen = "Phone" | "Tablet" | "Computer" | "TV" | "Headset"
export type Input = "Touch" | "Mouse" | "Gamepad"

local Device = {
	screen = "Computer" :: Screen,
	input = "Mouse" :: Input, -- "Mouse" includes the keyboard
	vr = VRService.VREnabled,
	changed = Signal.new(), -- ()
}

local PHONE_SIDE = 520 -- a shorter side below this many pixels is a phone

local function readScreen(): Screen
	if Device.vr then
		return "Headset"
	elseif GuiService.ViewportDisplaySize == Enum.DisplaySize.Large then
		return "TV"
	elseif not UserInputService.TouchEnabled then
		return "Computer"
	end
	local size = workspace.CurrentCamera.ViewportSize
	return if math.min(size.X, size.Y) < PHONE_SIDE then "Phone" else "Tablet"
end

local function readInput(): Input
	local preferred = UserInputService.PreferredInput
	return if preferred == Enum.PreferredInput.Touch
		then "Touch"
		elseif preferred == Enum.PreferredInput.Gamepad then "Gamepad"
		else "Mouse"
end

local function update()
	local screen, input = readScreen(), readInput()
	if screen ~= Device.screen or input ~= Device.input then
		Device.screen, Device.input = screen, input
		Device.changed:fire()
	end
end

-- What a button of the connected gamepad is called: "Cross" on some, "A" on others. Keys are called by their letter.
function Device.nameOf(code: Enum.KeyCode): string
	local ok, name = pcall(function(): string
		return UserInputService:GetStringForKeyCode(code)
	end)
	if not ok or type(name) ~= "string" or name == "" then
		name = code.Name
	end
	local short = string.gsub(name, "^Button", "")
	return short
end

-- The picture of a button on the connected gamepad, nil when Roblox has none.
function Device.pictureOf(code: Enum.KeyCode): string?
	local ok, picture = pcall(function(): any
		return UserInputService:GetImageForKeyCode(code)
	end)
	return if ok and picture ~= "" then picture else nil
end

update()
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(update)
GuiService:GetPropertyChangedSignal("ViewportDisplaySize"):Connect(update)
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(update)

return Device
