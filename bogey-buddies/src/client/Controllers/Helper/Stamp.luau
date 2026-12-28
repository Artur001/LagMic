--!strict
-- The stamp for the bold line of a hole: it comes down on the screen beside the ribbon with the result.

local Client = script.Parent.Parent.Parent
local Kit = require(Client.UI.Kit)

local make = Kit.make

local ORDER = 14
local SIZE = 92
local SECONDS = 2.4

local Stamp = {}

function Stamp.show(strokes: number)
	local theme = Kit.theme
	local screen = Kit.screen("Stamp", ORDER)
	local compact = Kit.display.isCompact()
	local gui = make("Frame", {
		Name = "BoldLine",
		AnchorPoint = Vector2.new(0.5, 0.5),
		-- On a phone the name of the ball one watches stands under the ribbon.
		Position = if compact
			then UDim2.new(0.5, -250, 0, Kit.display.top + 76)
			else UDim2.new(0.5, 0, 0, Kit.display.top + 226),
		Size = UDim2.fromOffset(SIZE, SIZE),
		Rotation = -11,
		BackgroundColor3 = theme.gold,
		Parent = screen.root,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		make("UIStroke", { Color = theme.white, Thickness = 5 }),
		Kit.icon("star", { size = 30, colour = theme.ink, plain = true }, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.27),
		}).gui,
		Kit.text("title", tostring(strokes), {
			TextSize = 38,
			TextColor3 = theme.ink,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.63),
		}),
	})
	Kit.stitch(gui, theme.ink, 6, SIZE / 2)
	make("Frame", {
		Name = "Banner",
		BackgroundColor3 = theme.ink,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, 6),
		Size = UDim2.fromOffset(100, 26),
		ZIndex = 4,
		Parent = gui,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Kit.text("title", "Bold line!", {
			TextSize = 16,
			TextColor3 = theme.gold,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			ZIndex = 5,
		}),
	})
	Kit.appear(gui, 0.35)
	task.delay(0.12, Kit.sound, "vote")
	task.delay(SECONDS, function()
		Kit.fade(gui, 0, 0.25)
		task.wait(0.3)
		screen.gui:Destroy()
	end)
end

return Stamp
