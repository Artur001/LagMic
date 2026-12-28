--!strict
--[[
	Watches the connection and says so calmly when it is bad: three small bars in a corner, nothing blinks, nothing stops.
	The game itself goes on; shots that were made meanwhile arrive later.
]]

local Kit = require(script.Parent.Parent.UI.Kit)
local State = require(script.Parent.State)

local make = Kit.make

local Connection = {
	slow = false,
}

local ORDER = 15
local EVERY = 2 -- seconds between two questions
local SLOW, LATE = 0.45, 1.4 -- an answer that takes this long is slow; one that is still missing after this is worse
local CALM_AFTER = 3 -- good answers in a row until the sign goes away

local asked: number? = nil -- when the question that waits for its answer was asked
local good, bad = 0, 0
local plate: Frame? = nil

local function build(): Frame
	local screen = Kit.screen("Connection", ORDER)
	local bars = make("Frame", {
		Name = "Bars",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.fromOffset(20, 18),
	})
	for index, height in { 7, 12, 18 } do
		make("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, (index - 1) * 7, 1, 0),
			Size = UDim2.fromOffset(5, height),
			BackgroundColor3 = if index == 1 then Kit.theme.bad else Kit.theme.edge,
			Parent = bars,
		}, { make("UICorner", { CornerRadius = UDim.new(0, 2) }) })
	end
	local gui = make("Frame", {
		Name = "Slow",
		BackgroundColor3 = Kit.theme.paper,
		Position = UDim2.fromOffset(12, Kit.display.top),
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		Parent = screen.root,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0, 12) }),
		bars,
		Kit.text("strong", "Slow connection", {
			TextSize = 14,
			Position = UDim2.fromOffset(38, 0),
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
		}),
		make("UIPadding", { PaddingRight = UDim.new(0, 12) }),
	})
	Kit.display.changed:connect(function()
		gui.Position = UDim2.fromOffset(12, Kit.display.top)
	end)
	return gui
end

local function show(slow: boolean)
	if slow == Connection.slow then
		return
	end
	Connection.slow = slow
	local gui = plate or build()
	plate = gui
	if slow then
		Kit.appear(gui)
	else
		gui.Visible = false
	end
end

local function answered(seconds: number)
	if seconds > SLOW then
		good, bad = 0, bad + 1
	else
		good, bad = good + 1, 0
	end
	if bad >= 2 then
		show(true)
	elseif good >= CALM_AFTER then
		show(false)
	end
end

local function ask()
	local time = os.clock()
	asked = time
	State.request("Echo")
	asked = nil
	answered(os.clock() - time)
end

function Connection.start()
	while true do
		local waiting = asked
		if not waiting then
			task.spawn(ask)
		elseif os.clock() - waiting > LATE then
			good, bad = 0, 2
			show(true)
		end
		task.wait(if Connection.slow or waiting then EVERY / 2 else EVERY)
	end
end

return Connection
