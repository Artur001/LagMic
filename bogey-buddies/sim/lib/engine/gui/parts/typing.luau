--!strict
--[[
	TextBox: focus and typing. While a box has the focus, keys write into it and reach scripts as gameProcessed. On touch
	clients the on-screen keyboard covers the lower part of the screen meanwhile.
]]

return function(engine, Screens, Devices, Pointer)
	local KeyCode = engine.Enum.KeyCode
	local Vector2 = engine.datatypes.Vector2
	local rawOf, setInternal = engine.raw, engine.setInternal
	local Typing = {}

	local KEYBOARD_SHARE = 0.45 -- of the height of a phone screen

	local function showKeyboard(peer, isShown: boolean)
		if not Devices.setting(peer, "TouchEnabled") then
			return
		end
		local service = engine.service(peer, "UserInputService")
		local width, height = Screens.size(peer)
		local tall = if isShown then math.floor(height * KEYBOARD_SHARE) else 0
		setInternal(service, "OnScreenKeyboardVisible", isShown)
		setInternal(service, "OnScreenKeyboardSize", Vector2.new(if isShown then width else 0, tall))
		setInternal(service, "OnScreenKeyboardPosition", Vector2.new(0, height - tall))
	end

	-- `input`: what caused it, if it was the player.
	function Typing.release(peer, submitted: boolean, input)
		local state = Devices.of(peer)
		local box = state.focus
		if box then
			state.focus = nil
			setInternal(box.instance, "CursorPosition", -1)
			setInternal(box.instance, "SelectionStart", -1)
			showKeyboard(peer, false)
			engine.fire(box.instance, "FocusLost", submitted, input)
			engine.fire(engine.service(peer, "UserInputService"), "TextBoxFocusReleased", box.instance)
		end
	end

	function Typing.focus(peer, box, input)
		local state = Devices.of(peer)
		if state.focus == box or not box.props.TextEditable then
			return
		end
		Typing.release(peer, false, input)
		state.focus = box
		if box.props.ClearTextOnFocus then
			setInternal(box.instance, "Text", "")
		end
		setInternal(box.instance, "CursorPosition", #box.props.Text + 1)
		showKeyboard(peer, true)
		engine.fire(box.instance, "Focused")
		engine.fire(engine.service(peer, "UserInputService"), "TextBoxFocused", box.instance)
	end

	-- Writes at the cursor, in place of the selection.
	local function insert(box, text: string)
		local props = box.props
		if not props.MultiLine then
			text = string.gsub(text, "[\r\n]", "")
		end
		local cursor = math.clamp(props.CursorPosition, 1, #props.Text + 1)
		local start = if props.SelectionStart > 0 then props.SelectionStart else cursor
		local first, last = math.min(cursor, start), math.max(cursor, start)
		setInternal(
			box.instance,
			"Text",
			string.sub(props.Text, 1, first - 1) .. text .. string.sub(props.Text, last)
		)
		setInternal(box.instance, "CursorPosition", first + #text)
		setInternal(box.instance, "SelectionStart", -1)
	end
	Typing.insert = insert

	local function erase(box)
		local props = box.props
		if props.SelectionStart <= 0 and props.CursorPosition > 1 then
			-- a whole letter, which may be several bytes
			local start = props.CursorPosition - 1
			while start > 1 and bit32.band(string.byte(props.Text, start), 0xC0) == 0x80 do
				start -= 1
			end
			setInternal(box.instance, "SelectionStart", start)
		end
		if props.SelectionStart > 0 then
			insert(box, "")
		end
	end

	-- A key goes down. Returns whether a text box took it.
	function Typing.key(peer, keyCode, input): boolean
		local box = Devices.of(peer).focus
		if not box then
			return false
		end
		local value = keyCode.Value
		if keyCode == KeyCode.Return or keyCode == KeyCode.KeypadEnter then
			if box.props.MultiLine then
				insert(box, "\n")
			else
				Typing.release(peer, true, input)
			end
		elseif keyCode == KeyCode.Escape then
			Typing.release(peer, false, input)
		elseif keyCode == KeyCode.Backspace then
			erase(box)
		elseif value >= 32 and value < 127 then
			local letter = string.char(value)
			insert(box, if Devices.isModifierDown(peer, "Shift") then string.upper(letter) else letter)
		end
		return true
	end

	-- A click or tap: on a text box it takes the focus, anywhere else it ends typing.
	Pointer.onPress = function(peer, textBox, input)
		if textBox then
			Typing.focus(peer, textBox, input)
		else
			Typing.release(peer, false, input)
		end
	end

	engine.onCreate("TextBox", function(_, self)
		setInternal(self, "CursorPosition", -1)
		setInternal(self, "SelectionStart", -1)
	end)
	engine.onDestroy("TextBox", function(peer, self)
		if not peer.isServer and Devices.of(peer).focus == rawOf(self) then
			Typing.release(peer, false, nil)
		end
	end)

	engine.methods("TextBox", {
		CaptureFocus = function(peer, self)
			if peer.isServer then
				engine.fail("CaptureFocus can only be called from a client")
			end
			Typing.focus(peer, rawOf(self), nil)
		end,
		ReleaseFocus = function(peer, self, submitted)
			if not peer.isServer and Devices.of(peer).focus == rawOf(self) then
				Typing.release(peer, submitted, nil)
			end
		end,
		IsFocused = function(peer, self)
			return not peer.isServer and Devices.of(peer).focus == rawOf(self)
		end,
	})

	engine.clientMethods({
		-- Types into the text box that has the focus. "\n" presses Enter.
		type = function(peer, text: string)
			for line, newline in string.gmatch(text, "([^\n]*)(\n?)") do
				local box = Devices.of(peer).focus
				if line ~= "" and not box then
					error(`rosim: cannot type "{line}", no text box has the focus (tap one first)`, 2)
				elseif line ~= "" then
					insert(box, line)
				end
				if newline ~= "" then
					peer:key(KeyCode.Return)
				end
			end
		end,
	})

	return Typing
end
