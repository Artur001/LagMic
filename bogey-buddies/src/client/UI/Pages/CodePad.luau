--!strict
--[[
	Six places for the digits of a room code and a pad to fill them in. With a keyboard one can simply type, or paste a
	code that a friend has sent. `onCode` gets the six digits and may wait; it returns whether the code was right.
]]

local ContextActionService = game:GetService("ContextActionService")

local Kit = require(script.Parent.Parent.Kit)

local make = Kit.make
local theme = Kit.theme

export type CodePad = {
	gui: Frame,
	listen: (on: boolean) -> (), -- to the digits of the keyboard
}

local DIGITS = 6
local TYPE_DIGIT = "BogeyRoomCode"
local GAP = 6

local KEYS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Backspace] = "back",
	[Enum.KeyCode.Return] = "go",
	[Enum.KeyCode.KeypadEnter] = "go",
}
for index, name in { "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" } do
	KEYS[(Enum.KeyCode :: any)[name]] = tostring(index - 1)
	KEYS[(Enum.KeyCode :: any)[`Keypad{name}`]] = tostring(index - 1)
end

-- `height`: of everything together, in units.
local function new(height: number, onCode: (code: string) -> boolean): CodePad
	local slotHeight = if height < 270 then 46 else 58
	local keyHeight = math.min(math.floor((height - slotHeight - 10 - 3 * GAP) / 4), 62)
	local code = ""

	local slots = make("Frame", {
		Name = "Slots",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, slotHeight),
	})
	local digits: { TextLabel }, rims: { UIStroke } = {}, {}
	for index = 1, DIGITS do
		-- A little more room in the middle: "482 735" is easier to read than "482735".
		local middle = if index > DIGITS / 2 then 5 else -5
		digits[index] = Kit.text("title", "", { TextSize = 28, Size = UDim2.fromScale(1, 1), ZIndex = 2 })
		rims[index] = make("UIStroke", {
			Color = theme.edge,
			Thickness = 2,
			BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		})
		make("Frame", {
			Name = `Slot{index}`,
			BackgroundColor3 = theme.white,
			Position = UDim2.new((index - 1) / DIGITS, 5 + middle, 0, 0),
			Size = UDim2.new(1 / DIGITS, -8, 1, 0),
			Parent = slots,
		}, { make("UICorner", { CornerRadius = UDim.new(0, theme.roundSmall) }), rims[index], digits[index] })
	end
	-- An invisible box over the places, only there to paste into.
	local box: TextBox = make("TextBox", {
		Name = "Paste",
		Size = UDim2.fromScale(1, 1),
		TextTransparency = 1,
		ClearTextOnFocus = true,
		Selectable = false,
		ZIndex = 4,
		Parent = slots,
	})

	local go: Kit.Button
	local function show()
		for index, label in digits do
			label.Text = string.sub(code, index, index)
			rims[index].Color = if index == #code + 1 then theme.info else theme.edge
		end
		go.setEnabled(#code == DIGITS)
	end
	local function enter(digit: string)
		if #code < DIGITS then
			code ..= digit
			show()
			local label = digits[#code]
			Kit.pop(label, 1.3)
		end
	end
	local function back()
		code = string.sub(code, 1, -2)
		show()
	end
	local sending = false
	local function send()
		if #code < DIGITS or sending then
			return
		end
		sending = true
		go.setBusy(true)
		local right = onCode(code)
		sending = false
		go.setBusy(false)
		if not right then
			Kit.sound("ui_error")
			for _, rim in rims do
				rim.Color = theme.bad
			end
		end
	end

	local pad = make("Frame", {
		Name = "Pad",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, slotHeight + 10),
		Size = UDim2.new(1, 0, 1, -slotHeight - 10),
	})
	local function key(index: number, options: Kit.ButtonOptions): Kit.Button
		local column, line = (index - 1) % 3, (index - 1) // 3
		options.props = {
			Name = options.text or options.icon,
			Position = UDim2.new(column / 3, column * GAP / 3, 0, line * (keyHeight + GAP)),
			Size = UDim2.new(1 / 3, -2 * GAP / 3, 0, keyHeight),
			Parent = pad,
		}
		return Kit.button(options)
	end
	for digit = 1, 9 do
		key(digit, {
			text = tostring(digit),
			onClick = function()
				enter(tostring(digit))
			end,
		})
	end
	key(10, { icon = "arrow_left", onClick = back })
	key(11, {
		text = "0",
		onClick = function()
			enter("0")
		end,
	})
	go = key(12, { icon = "check", kind = "good", onClick = send })
	show()

	box:GetPropertyChangedSignal("Text"):Connect(function()
		if box:IsFocused() then
			local typed = string.gsub(box.Text, "%D", "")
			code = string.sub(typed, 1, DIGITS)
			show()
		end
	end)
	box.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			send()
		end
	end)

	local function onKey(_, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		local meaning = KEYS[input.KeyCode]
		if state ~= Enum.UserInputState.Begin or not meaning then
			return Enum.ContextActionResult.Pass
		elseif meaning == "back" then
			back()
		elseif meaning == "go" then
			if #code < DIGITS then
				return Enum.ContextActionResult.Pass -- Enter also presses what the arrow keys have selected
			end
			task.spawn(send)
		else
			enter(meaning)
		end
		return Enum.ContextActionResult.Sink
	end
	local listening = false
	local function listen(on: boolean)
		if on ~= listening then
			listening = on
			if on then
				local codes = {}
				for keyCode in KEYS do
					table.insert(codes, keyCode)
				end
				ContextActionService:BindActionAtPriority(
					TYPE_DIGIT,
					onKey,
					false,
					Enum.ContextActionPriority.High.Value,
					table.unpack(codes)
				)
			else
				ContextActionService:UnbindAction(TYPE_DIGIT)
			end
		end
	end
	local gui = make("Frame", {
		Name = "CodePad",
		BackgroundTransparency = 1,
	}, { slots, pad })
	gui.Destroying:Once(function()
		listen(false)
	end)
	return { gui = gui, listen = listen }
end

return new
