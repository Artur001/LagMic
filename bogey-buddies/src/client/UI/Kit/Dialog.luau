--!strict
-- A question in the middle of the screen, and small explanations next to buttons.

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Button = require(script.Parent.Button)
local Focus = require(script.Parent.Focus)
local Icon = require(script.Parent.Icon)
local Motion = require(script.Parent.Motion)
local Screen = require(script.Parent.Screen)
local Surface = require(script.Parent.Surface)
local Theme = require(script.Parent.Theme)
local make = require(script.Parent.Make)
local playSound = require(script.Parent.Sound)
local text = require(script.Parent.Text)

local Dialog = {}

local DIALOG_ORDER, TOOLTIP_ORDER = 80, 90
local TOOLTIP_DELAY = 0.45

export type Choice = {
	text: string,
	kind: Button.Kind?,
	icon: string?,
	onClick: (() -> ())?, -- may wait; the dialog closes afterwards
}

--[[
	Asks something. A click outside, B or the last choice without `onClick` close it. Returns a function
	that closes it.
]]
function Dialog.open(options: {
	title: string,
	text: string,
	icon: string?,
	choices: { Choice },
	onClose: (() -> ())?,
}): () -> ()
	local shade = Screen.new("DialogShade", DIALOG_ORDER - 1, Enum.ScreenInsets.None)
	local screen = Screen.new("Dialog", DIALOG_ORDER)
	local closed = false
	local leave: () -> ()

	local function close()
		if not closed then
			closed = true
			leave()
			shade.gui:Destroy()
			screen.gui:Destroy()
			if options.onClose then
				options.onClose()
			end
		end
	end

	local backdrop = make("TextButton", {
		Name = "Backdrop",
		BackgroundColor3 = Theme.ink,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Selectable = false,
		Activated = close,
		Parent = shade.root,
	})
	Motion.tween(backdrop, 0.2, { BackgroundTransparency = 0.5 })

	local panel = Surface.panel({
		title = options.title,
		icon = options.icon,
		props = {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.47),
			Size = UDim2.fromOffset(400, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = screen.root,
		},
	})
	panel.body.Size = UDim2.new(1, -28, 0, 0)
	panel.body.AutomaticSize = Enum.AutomaticSize.Y
	make("UIPadding", { PaddingBottom = UDim.new(0, 18), Parent = panel.body })
	make("UIListLayout", { Padding = UDim.new(0, 16), Parent = panel.body })
	text("body", options.text, {
		Name = "Message",
		LayoutOrder = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextSize = 17,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = panel.body,
	})
	local row = make("Frame", {
		Name = "Choices",
		LayoutOrder = 2,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 48),
		Parent = panel.body,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 10),
		}),
	})
	local first: GuiObject? = nil
	for index, choice in options.choices do
		local button = Button({
			text = choice.text,
			icon = choice.icon,
			kind = choice.kind,
			props = { LayoutOrder = index, Parent = row },
			onClick = function()
				if choice.onClick then
					choice.onClick()
				end
				close()
			end,
		})
		first = button.gui
	end
	leave = Focus.enter(panel.gui, close, first)
	Motion.appear(panel.gui, 0.3)
	playSound("ui_open")
	return close
end

local tip: { screen: Screen.Screen, gui: Frame, label: TextLabel }? = nil

local function hideTip()
	if tip then
		tip.gui.Visible = false
	end
end

local function showTip(target: GuiObject, words: string, over: GuiObject?)
	if not tip then
		local screen = Screen.new("Tooltip", TOOLTIP_ORDER, Enum.ScreenInsets.None)
		local label = text("strong", "", { TextSize = Theme.small, TextColor3 = Theme.white })
		local gui = make("Frame", {
			Name = "Tip",
			BackgroundColor3 = Theme.ink,
			AutomaticSize = Enum.AutomaticSize.XY,
			Visible = false,
			Parent = screen.root,
		}, {
			make("UICorner", { CornerRadius = UDim.new(0, Theme.roundSmall) }),
			make("UIPadding", {
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, 10),
				PaddingTop = UDim.new(0, 6),
				PaddingBottom = UDim.new(0, 6),
			}),
			label,
		})
		tip = { screen = screen, gui = gui, label = label }
	end
	local shown = tip :: any
	shown.label.Text = words
	-- Above the element, or below it when there is no room. Kept inside the screen.
	local corner = target.AbsolutePosition - shown.screen.root.AbsolutePosition
	local size = target.AbsoluteSize
	if over then
		corner = Vector2.new(corner.X, over.AbsolutePosition.Y - shown.screen.root.AbsolutePosition.Y)
	end
	local below = corner.Y < 60 * Screen.factor
	local x = math.clamp((corner.X + size.X / 2) / Screen.factor, 70, math.max(Screen.size.X - 70, 70))
	local y = (if below then corner.Y + size.Y else corner.Y) / Screen.factor + (if below then 8 else -8)
	shown.gui.AnchorPoint = Vector2.new(0.5, if below then 0 else 1)
	shown.gui.Position = UDim2.fromOffset(x, y)
	shown.gui.Visible = true
end

-- Explains a button: when the mouse rests on it, or when a gamepad selects it.
-- `head`: something above the button that the words must not cover.
function Dialog.tooltip(target: GuiObject, words: string, head: GuiObject?)
	local over = false
	local function ask()
		over = true
		task.delay(TOOLTIP_DELAY, function()
			if over and target.Parent then
				showTip(target, words, head)
			end
		end)
	end
	local function stop()
		if over then
			over = false
			hideTip()
		end
	end
	target.MouseEnter:Connect(function()
		if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
			ask()
		end
	end)
	target.MouseLeave:Connect(stop)
	target.SelectionGained:Connect(ask)
	target.SelectionLost:Connect(stop)
	target.Destroying:Once(stop)
	if target:IsA("GuiButton") then
		target.Activated:Connect(stop)
	end
end

GuiService.MenuOpened:Connect(hideTip)

-- A picture for `Icon` names in running text would need rich text; this puts one before a line instead.
function Dialog.line(icon: string, words: string, props: make.Props?): Frame
	local row = make("Frame", {
		Name = "Line",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, {
		Icon.new(icon, { size = 24 }).gui,
		text("body", words, {
			Position = UDim2.fromOffset(34, 2),
			Size = UDim2.new(1, -34, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
	})
	for name, value in props or {} do
		row[name] = value
	end
	return row
end

return Dialog
