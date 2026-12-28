--!strict
--[[
	Controls that hold a value: toggle, slider, tabs. They show what they are set to and report what the
	player does; setting them from code does not report anything.
]]

local UserInputService = game:GetService("UserInputService")

local Button = require(script.Parent.Button)
local Icon = require(script.Parent.Icon)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local make = require(script.Parent.Make)
local playSound = require(script.Parent.Sound)
local text = require(script.Parent.Text)

local Choice = {}

local ROUND = UDim.new(0.5, 0)

export type Toggle = { gui: TextButton, set: (on: boolean) -> () }

-- A switch. The knob shows a check mark when it is on, so it does not depend on colour alone.
function Choice.toggle(options: {
	on: boolean?,
	onChange: ((on: boolean) -> ())?,
	props: make.Props?,
}): Toggle
	local on = options.on == true
	local mark = Icon.new("check", { size = 16, colour = Theme.good, cut = Theme.white }, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
	})
	local knob = make(
		"Frame",
		{ Name = "Knob", BackgroundColor3 = Theme.white, Size = UDim2.fromOffset(28, 28) },
		{
			make("UICorner", { CornerRadius = ROUND }),
			make("UIStroke", { Color = Theme.ink, Transparency = 0.8, Thickness = 1.5 }),
			mark.gui,
		}
	)
	local track = make("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(62, 34),
	}, { make("UICorner", { CornerRadius = ROUND }), knob })
	local gui = make("TextButton", { Name = "Toggle", Size = UDim2.fromOffset(66, 44) }, { track })
	for name, value in options.props or {} do
		gui[name] = value
	end
	local function show(seconds: number)
		mark.gui.Visible = on
		Motion.spring(knob, { Position = UDim2.fromOffset(if on then 31 else 3, 3) }, seconds)
		Motion.tween(track, seconds, { BackgroundColor3 = if on then Theme.good else Theme.edge })
	end
	show(0)
	gui.Activated:Connect(function()
		on = not on
		playSound(if on then "ui_toggle_on" else "ui_toggle_off")
		show(0.2)
		if options.onChange then
			options.onChange(on)
		end
	end)
	return {
		gui = gui,
		set = function(value: boolean)
			if value ~= on then
				on = value
				show(0.2)
			end
		end,
	}
end

export type Slider = { gui: Frame, set: (value: number) -> () }

--[[
	A slider with a minus and a plus button, which also make it work with a gamepad. `write` turns the
	value into the text at the right; percent by default.
]]
function Choice.slider(options: {
	value: number,
	min: number?,
	max: number?,
	step: number?,
	write: ((value: number) -> string)?,
	onChange: ((value: number) -> ())?,
	props: make.Props?,
}): Slider
	local min, max = options.min or 0, options.max or 1
	local step = options.step or (max - min) / 10
	local write = options.write or function(value: number)
		return `{math.round(value * 100)} %`
	end
	local value = options.value

	local fill = make("Frame", { Name = "Fill" }, { make("UICorner", { CornerRadius = ROUND }) })
	Theme.follow(fill, function(accent)
		fill.BackgroundColor3 = accent.base
	end)
	local knob = make("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.white,
		Size = UDim2.fromOffset(28, 28),
		ZIndex = 3,
	}, {
		make("UICorner", { CornerRadius = ROUND }),
		make("UIStroke", { Color = Theme.ink, Transparency = 0.6, Thickness = 2 }),
	})
	local rail = make("Frame", {
		Name = "Rail",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.new(1, -28, 0, 12),
		BackgroundColor3 = Theme.edge,
	}, { make("UICorner", { CornerRadius = ROUND }), fill, knob })
	local track = make("TextButton", {
		Name = "Track",
		Size = UDim2.new(1, -168, 1, 0),
		Position = UDim2.fromOffset(52, 0),
		Selectable = false,
	}, { rail })
	local label = text("strong", "", {
		Name = "Value",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 56, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local function show()
		local share = (value - min) / (max - min)
		fill.Size = UDim2.fromScale(share, 1)
		knob.Position = UDim2.fromScale(share, 0.5)
		label.Text = write(value)
	end
	local function change(new: number)
		new = math.clamp(math.round((new - min) / step) * step + min, min, max)
		if math.abs(new - value) > 1e-6 then
			value = new
			show()
			if options.onChange then
				options.onChange(value)
			end
		end
	end
	local function nudge(icon: string, position: UDim2, direction: number): TextButton
		return Button({
			icon = icon,
			round = true,
			props = {
				Name = icon,
				Position = position,
				Size = UDim2.fromOffset(44, 44),
			},
			onClick = function()
				change(value + direction * step)
			end,
		}).gui
	end
	local gui = make("Frame", {
		Name = "Slider",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 44),
	}, {
		nudge("minus", UDim2.fromOffset(0, 0), -1),
		track,
		nudge("plus", UDim2.new(1, -108, 0, 0), 1),
		label,
	})
	for name, setting in options.props or {} do
		gui[name] = setting
	end
	show()

	local dragging: any = nil
	local function follow(position: Vector3)
		local share = (position.X - rail.AbsolutePosition.X) / math.max(rail.AbsoluteSize.X, 1)
		change(min + math.clamp(share, 0, 1) * (max - min))
	end
	track.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = input
			follow(input.Position)
		end
	end)
	local moved = UserInputService.InputChanged:Connect(function(input: any)
		if dragging and (input == dragging or input.UserInputType == Enum.UserInputType.MouseMovement) then
			follow(input.Position)
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input: any)
		if input == dragging then
			dragging = nil
		end
	end)
	gui.Destroying:Once(function()
		moved:Disconnect()
		ended:Disconnect()
	end)
	return {
		gui = gui,
		set = function(new: number)
			if not dragging then
				value = math.clamp(new, min, max)
				show()
			end
		end,
	}
end

export type Tab = { id: string, text: string, icon: string? }
export type Tabs = { gui: Frame, select: (id: string) -> () }

-- A row of buttons of which one is pressed in.
function Choice.tabs(options: {
	tabs: { Tab },
	selected: string,
	onChange: ((id: string) -> ())?,
	size: Button.Size?,
	props: make.Props?,
}): Tabs
	local gui = make("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 48),
		AutomaticSize = Enum.AutomaticSize.X,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
		}),
	})
	for name, value in options.props or {} do
		gui[name] = value
	end
	local buttons: { [string]: Button.Button } = {}
	local selected = options.selected
	local function press(id: string)
		selected = id
		for other, button in buttons do
			button.setKind(if other == id then "main" else "plain")
		end
	end
	for index, tab in options.tabs do
		local button = Button({
			text = tab.text,
			icon = tab.icon,
			size = options.size or "small",
			props = { Name = tab.id, LayoutOrder = index, Parent = gui },
			onClick = function()
				if selected ~= tab.id then
					press(tab.id)
					if options.onChange then
						options.onChange(tab.id)
					end
				end
			end,
		})
		buttons[tab.id] = button
	end
	press(selected)
	return { gui = gui, select = press }
end

return Choice
