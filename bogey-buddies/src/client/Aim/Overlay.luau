--!strict
--[[
	The layer for what is drawn around the ball. Its things are made for a phone and grow with the screen like the rest of
	the interface; `scale` says how many pixels one of their units has. In a headset a point of the world is not at one
	place on a flat picture, so there the layer stays empty and Aim/Sign.luau takes over.
]]

local Players = game:GetService("Players")

local Device = require(script.Parent.Parent.Device)
local Screen = require(script.Parent.Parent.UI.Kit.Screen)

export type Overlay = { gui: ScreenGui, root: Frame, scale: number }

local Overlay = {}

-- `whole`: coordinates of the whole screen; otherwise it keeps clear of notches.
function Overlay.new(name: string, order: number, whole: boolean): Overlay
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.DisplayOrder = order
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = not Device.vr
	if whole then
		gui.ScreenInsets = Enum.ScreenInsets.None
	end
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	local factor = Instance.new("UIScale")
	factor.Parent = root
	root.Parent = gui

	local overlay: Overlay = { gui = gui, root = root, scale = 1 }
	local function update()
		overlay.scale = math.max(Screen.factor, 1)
		factor.Scale = overlay.scale
		root.Size = UDim2.fromScale(1 / overlay.scale, 1 / overlay.scale)
	end
	update()
	Screen.changed:connect(update)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return overlay
end

return Overlay
