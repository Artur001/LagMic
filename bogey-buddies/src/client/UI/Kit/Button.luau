--!strict
--[[
	Chunky buttons that sink in when they are pressed. While `onClick` waits for something (a request to
	the server), the button shows a spinner and cannot be pressed again.

	With `hold` a button wants to be held until colour has filled it: for things that cannot be undone. That works the same
	with a finger, a mouse, a gamepad that has selected it, and with a key of the keyboard (`press` and `release`). Whoever only
	taps it loses nothing: the button shows once by itself how it is done.
]]

local GuiService = game:GetService("GuiService")

local UserInputService = game:GetService("UserInputService")

local Device = require(script.Parent.Parent.Parent.Device)
local Focus = require(script.Parent.Focus)
local Icon = require(script.Parent.Icon)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local make = require(script.Parent.Make)
local newSpinner = require(script.Parent.Spinner)
local playSound = require(script.Parent.Sound)
local text = require(script.Parent.Text)

export type Kind = "main" | "plain" | "good" | "bad"
export type Size = "large" | "normal" | "small"

export type Options = {
	text: string?,
	icon: string?,
	kind: Kind?, -- "plain" by default
	size: Size?, -- "normal" by default
	round: boolean?, -- a circle, for a single icon
	sound: string?, -- "ui_click" by default, "" for none
	onClick: (() -> ())?,
	hold: number?, -- onClick only after so many seconds of holding
	onTap: (() -> ())?, -- with `hold`: somebody let go too early
	props: make.Props?, -- for the button itself. With a Size it does not follow its text.
}

export type Button = {
	gui: TextButton,
	icon: Icon.Icon?,
	setText: (text: string) -> (),
	setIcon: (name: string) -> (),
	setKind: (kind: Kind) -> (),
	setEnabled: (enabled: boolean) -> (),
	setBusy: (busy: boolean) -> (),
	press: (quiet: boolean?) -> (), -- with `hold`: a key that does the same goes down; quiet: only show it
	release: () -> (),
}

local HEIGHTS: { [Size]: number } = { large = 58, normal = 48, small = 44 }
local LETTERS: { [Size]: number } = { large = 23, normal = 18, small = 16 }
local PADDING: { [Size]: number } = { large = 24, normal = 18, small = 14 }
local DEPTH = 5 -- how high a button stands above the paper
local PRESSED = 3
local LESSON_SECONDS = 0.8 -- how long the button shows by itself what holding is
local SLACK = 14 -- pixels beside a button where a finger still holds it

type Paint = { face: Color3, edge: Color3, on: Color3 }

local function paintOf(kind: Kind): Paint
	if kind == "main" then
		local accent = Theme.accent
		return { face = accent.base, edge = accent.dark, on = accent.on }
	elseif kind == "good" then
		return { face = Theme.good, edge = Theme.darker(Theme.good, 0.45), on = Theme.white }
	elseif kind == "bad" then
		return { face = Theme.bad, edge = Theme.darker(Theme.bad, 0.45), on = Theme.white }
	end
	return { face = Theme.white, edge = Theme.edge, on = Theme.ink }
end

local FADED: Paint = { face = Theme.shade, edge = Theme.thread, on = Theme.muted }

-- Light from above; also what makes a flat colour look like painted wood.
local LIGHT = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(232, 228, 236))

-- A face whose left part is filled with a colour, as a gradient: it keeps the round corners and stays below the words.
local function filled(part: number, colour: Color3): ColorSequence
	if part >= 0.998 then
		return ColorSequence.new(colour)
	end
	local edge = math.max(part, 0.002)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, colour),
		ColorSequenceKeypoint.new(edge, colour),
		ColorSequenceKeypoint.new(edge + 0.001, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
end

-- Words that are too long for a button of a fixed size (large letters, another language) get smaller instead of running over.
local function keepInside(label: TextLabel, face: Frame, symbol: Frame?)
	local scale = make("UIScale", { Parent = label })
	local function fit()
		local natural = label.AbsoluteSize.X / scale.Scale
		local picture = if symbol then symbol.AbsoluteSize.X * 1.4 else 0
		local room = face.AbsoluteSize.X * 0.93 - picture
		if natural >= 1 and room >= 1 then
			local wanted = math.clamp(room / natural, 0.5, 1)
			if math.abs(wanted - scale.Scale) > 0.01 then
				scale.Scale = wanted
			end
		end
	end
	label:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	face:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
end

local function new(options: Options): Button
	local size: Size = options.size or "normal"
	local props: make.Props = options.props or {}
	-- A height given as a share of the parent is not known yet; the usual one is close enough for the corners.
	local given = if props.Size then (props.Size :: UDim2).Y.Offset else 0
	local height: number = if given > 0 then given else HEIGHTS[size]
	local follows = not props.Size and not options.round -- as wide as the text
	local radius = if options.round then UDim.new(0.5, 0) else UDim.new(0, math.min(16, height * 0.32))
	local kind: Kind = options.kind or "plain"
	local enabled, busy = true, false
	local down, hovered = false, false

	local label = text("title", options.text or "", {
		TextSize = LETTERS[size],
		Visible = options.text ~= nil,
		LayoutOrder = 2,
	})
	local symbol = options.icon
		and Icon.new(options.icon, {
			size = if options.text then LETTERS[size] + 4 else math.round(height * 0.5),
		}, { LayoutOrder = 1 })
	local spinner: Frame? = nil

	local gradient = make("UIGradient", { Rotation = 90, Color = LIGHT })
	local face = make("Frame", {
		Name = "Face",
		Size = if follows then UDim2.new(0, 0, 1, -DEPTH) else UDim2.new(1, 0, 1, -DEPTH),
		AutomaticSize = if follows then Enum.AutomaticSize.X else Enum.AutomaticSize.None,
		ZIndex = 2,
	}, {
		make("UICorner", { CornerRadius = radius }),
		gradient,
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
		}),
		follows and make("UIPadding", {
			PaddingLeft = UDim.new(0, PADDING[size]),
			PaddingRight = UDim.new(0, PADDING[size]),
		}),
		label,
		symbol and symbol.gui,
	})
	if options.text and not follows then
		keepInside(label, face, symbol and symbol.gui or nil)
	end
	local rim = make("UIStroke", { Color = Theme.white, Transparency = 0.55, Thickness = 1.5, Parent = face })
	rim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	local edge = make("Frame", { Name = "Edge", Size = UDim2.fromScale(1, 1) }, {
		make("UICorner", { CornerRadius = radius }),
	})
	local gui: TextButton = make("TextButton", {
		Name = "Button",
		Size = if options.round then UDim2.fromOffset(height, height) else UDim2.fromOffset(0, height),
		AutomaticSize = if follows then Enum.AutomaticSize.X else Enum.AutomaticSize.None,
	}, { edge, face })
	for name, value in props do
		(gui :: any)[name] = value
	end

	local function show()
		local paint = if enabled then paintOf(kind) else FADED
		face.BackgroundColor3 = if hovered
				and enabled
				and not busy
			then paint.face:Lerp(Theme.white, 0.25)
			else paint.face
		edge.BackgroundColor3 = paint.edge
		label.TextColor3 = paint.on
		if symbol then
			symbol.colour(paint.on, paint.face)
		end
	end

	local function setDown(value: boolean)
		if value ~= down then
			down = value
			Motion.tween(face, if down then 0.05 else 0.16, {
				Position = UDim2.fromOffset(0, if down then PRESSED else 0),
			}, if down then Enum.EasingStyle.Quad else Enum.EasingStyle.Back)
		end
	end

	local button: Button
	local function setBusy(value: boolean)
		if busy == value then
			return
		end
		busy = value
		label.TextTransparency = if busy then 0.65 else 0
		if busy then
			local paint = if enabled then paintOf(kind) else FADED
			spinner = newSpinner(math.round(height * 0.5), paint.on, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.45),
				ZIndex = 3,
				Parent = gui,
			})
		elseif spinner then
			spinner:Destroy()
			spinner = nil
		end
		show()
	end

	local function click()
		if options.sound ~= "" then
			playSound(options.sound or "ui_click")
		end
		if options.onClick then
			local finished = false
			task.spawn(function()
				local ok, problem = xpcall(options.onClick :: any, debug.traceback)
				finished = true
				setBusy(false)
				if not ok then
					warn(problem)
				end
			end)
			if not finished then
				setBusy(true)
			end
		end
	end

	-- Holding ------------------------------------------------------------------
	local holding = false
	local heard = false -- of a press since the last click
	local function fill(part: number?, colour: Color3?)
		gradient.Rotation = if part then 0 else 90
		gradient.Color = if part then filled(part, colour or Theme.gold) else LIGHT
	end
	local function lesson()
		setDown(true)
		Motion.run(gui, LESSON_SECONDS, function(progress)
			fill(math.min(progress * 1.25, 1), Theme.thread)
			if progress == 1 then
				fill(nil)
				setDown(false)
			end
		end)
	end
	local function press(quiet: boolean?)
		local seconds = options.hold
		if holding or busy or not enabled or not seconds then
			return
		end
		holding, heard = true, true
		setDown(true)
		Motion.run(gui, seconds, function(progress)
			fill(progress, Theme.gold)
			if progress == 1 then
				holding = false
				fill(nil)
				setDown(false)
				Motion.pop(gui, 1.12)
				if not quiet then
					click()
				end
			end
		end)
	end
	local function release()
		if holding then
			holding = false
			lesson()
			if options.onTap then
				options.onTap()
			end
		end
	end
	local function giveUp()
		if holding then
			holding = false
			Motion.stop(gui)
			fill(nil)
			setDown(false)
		end
	end

	button = {
		gui = gui,
		icon = symbol or nil,
		setText = function(words: string)
			label.Text = words
			label.Visible = words ~= ""
		end,
		setIcon = function(name: string)
			if symbol then
				symbol.set(name)
			end
		end,
		setKind = function(newKind: Kind)
			if newKind ~= kind then
				kind = newKind
				show()
			end
		end,
		setEnabled = function(value: boolean)
			if value ~= enabled then
				enabled = value
				gui.Selectable = value
				if not value then
					giveUp()
				end
				show()
			end
		end,
		setBusy = setBusy,
		press = press,
		release = release,
	}

	gui.MouseEnter:Connect(function()
		if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse and enabled then
			hovered = true
			playSound("ui_hover")
			show()
		end
	end)
	gui.MouseLeave:Connect(function()
		giveUp()
		setDown(false)
		if hovered then
			hovered = false
			show()
		end
	end)
	local pointer: InputObject? = nil -- the finger or mouse button that holds it
	-- Whoever slides off the button has changed their mind. A trembling finger may leave it by a little.
	local function isInside(input: InputObject): boolean
		local x, y = input.Position.X - gui.AbsolutePosition.X, input.Position.Y - gui.AbsolutePosition.Y
		local space = gui.AbsoluteSize
		return x >= -SLACK and y >= -SLACK and x <= space.X + SLACK and y <= space.Y + SLACK
	end
	local function isPointer(input: InputObject): boolean
		return pointer ~= nil
			and (
				input == pointer
				or (
					input.UserInputType == Enum.UserInputType.MouseButton1
					and pointer.UserInputType == Enum.UserInputType.MouseButton1
				)
			)
	end
	local function letGo(input: InputObject)
		pointer = nil
		if isInside(input) then
			release()
		else
			giveUp()
		end
	end
	gui.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			setDown(enabled and not busy)
			press()
			pointer = if holding then input else nil
		end
	end)
	gui.InputEnded:Connect(function(input)
		if isPointer(input) then
			letGo(input)
		elseif input.UserInputType ~= Enum.UserInputType.MouseMovement and not options.hold then
			setDown(false)
		end
	end)
	if options.hold then
		-- A finger can be lifted beside the button, where the button itself does not hear of it.
		local moved = UserInputService.InputChanged:Connect(function(input)
			if isPointer(input) and not isInside(input) then
				letGo(input)
			end
		end)
		local lifted = UserInputService.InputEnded:Connect(function(input)
			if isPointer(input) then
				letGo(input)
			end
		end)
		local covered = Focus.entered:connect(giveUp)
		-- A selected button hears of the gamepad only through the service.
		local function isMine(input: InputObject): boolean
			return (input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.Return)
				and GuiService.SelectedObject == gui
		end
		local began = UserInputService.InputBegan:Connect(function(input)
			if isMine(input) then
				press()
			end
		end)
		local ended = UserInputService.InputEnded:Connect(function(input)
			if isMine(input) then
				release()
			end
		end)
		gui.SelectionLost:Connect(giveUp)
		-- The laser of a headset may press in a way that nothing above knows. Then one press is enough.
		gui.Activated:Connect(function()
			if Device.vr and not heard and enabled and not busy then
				click()
			end
			heard = false
		end)
		gui.Destroying:Once(function()
			began:Disconnect()
			ended:Disconnect()
			moved:Disconnect()
			lifted:Disconnect()
			covered.disconnect()
			Motion.stop(gui)
		end)
	else
		gui.Activated:Connect(function()
			if not busy and enabled then
				click()
			end
		end)
	end
	Theme.follow(gui, show)
	return button
end

return new
