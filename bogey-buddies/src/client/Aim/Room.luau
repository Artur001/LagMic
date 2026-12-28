--!strict
--[[
	Where the buttons and cards of the game lie, so that signs drawn into the picture can stay clear of them. The
	interface lies above this layer and would hide them.

	Reads the places from the interface itself: whatever is visible directly in the root of its two screens. A
	holder without a face of its own counts by what is in it: signs of keys hang over the edge of their button.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local Overlay = require(script.Parent.Overlay)

type Box = { left: number, top: number, right: number, bottom: number }

local Room = {}

local SCREENS = { "HudTop", "Hud" }
local EVERY = 0.2 -- seconds between two looks
local MARGIN = 5 -- units around everything, for edges and shadows

local boxes: { Box } = {}
local count = 0
local looked = -math.huge
local screen: Box = { left = 0, top = 0, right = 0, bottom = 0 } -- without the notch and the bar at the bottom

local function add(object: GuiObject, from: Vector2, scale: number)
	local at, size = (object.AbsolutePosition - from) / scale, object.AbsoluteSize / scale
	if size.X < 1 or size.Y < 1 then
		return
	end
	count += 1
	local box = boxes[count]
	if not box then
		box = { left = 0, top = 0, right = 0, bottom = 0 }
		boxes[count] = box
	end
	box.left, box.top = at.X - MARGIN, at.Y - MARGIN
	box.right, box.bottom = at.X + size.X + MARGIN, at.Y + size.Y + MARGIN
end

-- Call before asking. Looks at the interface again now and then.
function Room.look(overlay: Overlay.Overlay)
	local root = overlay.root
	local area = GuiService:GetInsetArea(Enum.ScreenInsets.DeviceSafeInsets)
	local first = (area.Min - root.AbsolutePosition) / overlay.scale
	local last = (area.Max - root.AbsolutePosition) / overlay.scale
	screen.left, screen.top, screen.right, screen.bottom = first.X, first.Y, last.X, last.Y
	local time = os.clock()
	if time - looked < EVERY then
		return
	end
	looked, count = time, 0
	local gui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	for _, name in SCREENS do
		local layer = gui and gui:FindFirstChild(name)
		local holder = layer and layer:FindFirstChild("Root")
		if not layer or not holder or not (layer :: ScreenGui).Enabled then
			continue
		end
		for _, object in holder:GetChildren() do
			if not object:IsA("GuiObject") or not object.Visible then
				continue
			elseif object.BackgroundTransparency < 1 then
				add(object, root.AbsolutePosition, overlay.scale)
			else
				for _, inside in object:GetChildren() do
					if inside:IsA("GuiObject") and inside.Visible then
						add(inside, root.AbsolutePosition, overlay.scale)
					end
				end
			end
		end
	end
end

-- Whether nothing lies over this part of the screen, in units of the overlay, and all of it can be seen.
function Room.free(left: number, top: number, right: number, bottom: number): boolean
	if
		left < screen.left + MARGIN
		or top < screen.top + MARGIN
		or right > screen.right - MARGIN
		or bottom > screen.bottom - MARGIN
	then
		return false
	end
	for index = 1, count do
		local box = boxes[index]
		if left < box.right and right > box.left and top < box.bottom and bottom > box.top then
			return false
		end
	end
	return true
end

return Room
