--!strict
--[[
	Playing without a cursor. Whoever opens a window calls `Focus.enter` with it: on a gamepad the first
	button is selected, B calls `onBack`, and when the window closes the old selection comes back. The
	latest window wins.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Signal)
local Theme = require(script.Parent.Theme)
local make = require(script.Parent.Make)

type Window = {
	gui: GuiObject,
	first: GuiObject?,
	onBack: () -> (),
	before: GuiObject?,
	waits: boolean, -- selects nothing by itself
}

local Focus = {
	entered = Signal.new(), -- a window opens
}

local ACTION = "BogeyBack"
local windows: { Window } = {}

-- The ring around the selected element, for the whole interface.
local ring = make("Frame", {
	Name = "SelectionRing",
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(-5, -5),
	Size = UDim2.new(1, 10, 1, 10),
}, {
	make("UICorner", { CornerRadius = UDim.new(0, Theme.round) }),
	make("UIStroke", { Color = Theme.info, Thickness = 5 }),
})
local inner = make("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Parent = ring,
}, {
	make("UICorner", { CornerRadius = UDim.new(0, Theme.round) }),
	make("UIStroke", {
		Color = Theme.white,
		Thickness = 2,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
	}),
})
inner.Name = "Inner"
(Players.LocalPlayer:WaitForChild("PlayerGui") :: any).SelectionImageObject = ring

function Focus.usesGamepad(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
end

local function firstButton(gui: GuiObject): GuiObject?
	local best: GuiObject? = nil
	for _, child in gui:GetDescendants() do
		if child:IsA("GuiButton") and child.Selectable and child.Visible then
			if
				not best
				or child.AbsolutePosition.Y < best.AbsolutePosition.Y - 4
				or (
					math.abs(child.AbsolutePosition.Y - best.AbsolutePosition.Y) <= 4
					and child.AbsolutePosition.X < best.AbsolutePosition.X
				)
			then
				best = child
			end
		end
	end
	return best
end

local function choose(window: Window)
	if Focus.usesGamepad() and not window.waits then
		GuiService.SelectedObject = window.first or firstButton(window.gui)
	end
end

local function back(_, state: Enum.UserInputState): Enum.ContextActionResult
	local window = windows[#windows]
	if state == Enum.UserInputState.Begin and window then
		window.onBack()
	end
	return Enum.ContextActionResult.Sink
end

--[[
	Call it when a window opens; `first` is what a gamepad starts at. Returns a function to call when
	the window closes. With `waits` nothing is selected: for something that appears while the player still plays, because a
	selected button takes A and the stick away from the game.
]]
function Focus.enter(gui: GuiObject, onBack: () -> (), first: GuiObject?, waits: boolean?): () -> ()
	local window: Window = {
		gui = gui,
		first = first,
		onBack = onBack,
		before = GuiService.SelectedObject,
		waits = waits == true,
	}
	-- The selection stays inside: a selected button of the game would take A and the stick away from whoever plays.
	local group = gui :: any
	group.SelectionGroup = true
	for _, side in { "Up", "Down", "Left", "Right" } do
		group[`SelectionBehavior{side}`] = Enum.SelectionBehavior.Stop
	end
	table.insert(windows, window)
	Focus.entered:fire()
	if #windows == 1 then
		ContextActionService:BindActionAtPriority(
			ACTION,
			back,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.ButtonB
		)
	end
	-- The layout of a new window is ready a moment later.
	task.defer(function()
		if windows[#windows] == window then
			choose(window)
		end
	end)
	return function()
		local index = table.find(windows, window)
		if not index then
			return
		end
		table.remove(windows, index)
		if #windows == 0 then
			ContextActionService:UnbindAction(ACTION)
		end
		local selected = GuiService.SelectedObject
		if selected and (#windows == 0 or selected:IsDescendantOf(window.gui)) then
			local before = window.before
			GuiService.SelectedObject = if before and before.Parent then before else nil
		end
	end
end

-- Somebody who picks up the gamepad while a window is open gets a selection.
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	local window = windows[#windows]
	if Focus.usesGamepad() then
		if window and not GuiService.SelectedObject then
			choose(window)
		end
	else
		GuiService.SelectedObject = nil
	end
end)

return Focus
