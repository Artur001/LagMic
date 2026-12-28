--!strict
--[[
	A small sign at the lower edge of a button: which key or gamepad button does the same. It shows the buttons of the
	gamepad that is connected, follows when the player takes another device, and stays away on touch screens.
]]

local Device = require(script.Parent.Parent.Parent.Device)
local Theme = require(script.Parent.Theme)
local make = require(script.Parent.Make)
local text = require(script.Parent.Text)

local SIZE, KEY_SIZE = 28, 20

-- For what a gamepad button is called when Roblox has no picture of it.
local ARROWS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.DPadUp] = 0,
	[Enum.KeyCode.DPadRight] = 90,
	[Enum.KeyCode.DPadDown] = 180,
	[Enum.KeyCode.DPadLeft] = 270,
}

local function cap(size: number): Frame
	return make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.ink,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0, 6) }),
		make("UIStroke", { Color = Theme.paper, Thickness = 2 }),
		make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5) }),
		make("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
end

-- `pad` nil: gamepads have no button for it. `key` is what stands on the keyboard. `at`: another place than the lower edge.
return function(parent: GuiObject, pad: Enum.KeyCode?, key: string?, at: UDim2?): Frame
	local gui = make("Frame", {
		Name = "Hint",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = at or UDim2.new(0.5, 0, 1, -1),
		Size = UDim2.fromOffset(SIZE, SIZE),
		ZIndex = 8,
		Parent = parent,
	})
	local keyCap = cap(KEY_SIZE)
	text("strong", key or "", { TextSize = 13, TextColor3 = Theme.white, Parent = keyCap })
	keyCap.Parent = gui
	local picture = make("ImageLabel", { Size = UDim2.fromScale(1, 1), Parent = gui })
	local padCap = cap(KEY_SIZE + 2)
	local name = text("strong", "", { TextSize = 13, TextColor3 = Theme.white, Parent = padCap })
	padCap.Parent = gui

	local function update()
		local withPad = pad ~= nil and Device.input == "Gamepad"
		local image = if withPad and pad then Device.pictureOf(pad) else nil
		keyCap.Visible = Device.input == "Mouse" and key ~= nil
		picture.Visible = image ~= nil
		picture.Image = image or ""
		padCap.Visible = withPad and image == nil
		if pad then
			name.Text = if ARROWS[pad] then "▲" else Device.nameOf(pad)
			name.Rotation = ARROWS[pad] or 0
		end
	end
	update()
	local connection = Device.changed:connect(update)
	gui.Destroying:Once(connection.disconnect)
	return gui
end
