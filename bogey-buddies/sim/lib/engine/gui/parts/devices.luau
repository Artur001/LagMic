--!strict
--[[
	The input devices of a client: where the mouse is, which keys, fingers and gamepad buttons are down. Answers what
	scripts ask through UserInputService. What an input does is decided by the other parts.

	Positions in here are viewport pixels. InputObject.Position does not count the top bar and the notch, just like
	AbsolutePosition.
]]

return function(engine, Screens)
	local datatypes, Enum = engine.datatypes, engine.Enum
	local Vector2 = datatypes.Vector2
	local UserInputType, UserInputState, KeyCode = Enum.UserInputType, Enum.UserInputState, Enum.KeyCode
	local PreferredInput, MouseBehavior = Enum.PreferredInput, Enum.MouseBehavior
	local rawOf, setInternal = engine.raw, engine.setInternal
	local Devices = {}

	local MOUSE_BUTTONS = {
		[UserInputType.MouseButton1] = true,
		[UserInputType.MouseButton2] = true,
		[UserInputType.MouseButton3] = true,
	}
	local GAMEPADS = {}
	for number = 1, 8 do
		GAMEPADS[UserInputType["Gamepad" .. number]] = true
	end
	Devices.MOUSE_BUTTONS = MOUSE_BUTTONS

	local GAMEPAD_KEYS = {}
	for name in
		string.gmatch(
			[[ButtonX ButtonY ButtonA ButtonB ButtonR1 ButtonL1 ButtonR2 ButtonL2 ButtonR3 ButtonL3 ButtonStart
			ButtonSelect DPadLeft DPadRight DPadUp DPadDown Thumbstick1 Thumbstick2]],
			"%w+"
		)
	do
		table.insert(GAMEPAD_KEYS, KeyCode[name])
	end

	-- ------------------------------------------------------------ state

	local states: { [any]: any } = {}

	local function standstill()
		return {
			[KeyCode.MouseDelta] = vector.zero, -- pixels
			[KeyCode.TouchDelta] = vector.zero,
			[KeyCode.MouseWheel] = 0, -- notches
			[KeyCode.TouchPinch] = 0, -- pixels two fingers moved apart
		}
	end

	-- Input of a client. A "press" is a mouse button or a finger that is down: { input, x, y, startX, startY, ... }.
	function Devices.of(peer)
		local state = states[peer]
		if not state then
			local width, height = Screens.size(peer)
			state = {
				x = width / 2, -- the cursor
				y = height / 2,
				handX = width / 2, -- where the hand moved the mouse; the cursor does not follow while it is locked
				handY = height / 2,
				moved = standstill(), -- by now, since the last frame
				frame = standstill(), -- during the last frame
				hovered = {}, -- elements that get the mouse movement, topmost first (raws)
				under = {}, -- all elements under the mouse
				buttons = {}, -- UserInputType -> press
				touches = {}, -- id given by the test -> press
				keys = {}, -- KeyCode -> InputObject
				gamepads = {}, -- UserInputType -> KeyCode -> InputObject
				held = {}, -- KeyCode -> the button of the interface it holds down (raw)
				focus = nil, -- the TextBox being edited (raw)
			}
			states[peer] = state
		end
		return state
	end

	engine.onPeerRemoved(function(peer)
		states[peer] = nil
	end)

	local function userInput(peer)
		return engine.service(peer, "UserInputService")
	end

	function Devices.setting(peer, property: string)
		return rawOf(userInput(peer)).props[property]
	end

	local function set(peer, property: string, value)
		setInternal(userInput(peer), property, value)
	end

	engine.onCreate("UserInputService", function(peer, self)
		setInternal(self, "MouseIconEnabled", true)
		setInternal(self, "MouseDeltaSensitivity", 1)
		if peer.isServer then
			return
		end
		local kind = peer.options.input or "MouseAndKeyboard"
		local isTouch, isGamepad = kind == "Touch", kind == "Gamepad"
		if not isTouch and not isGamepad and kind ~= "MouseAndKeyboard" then
			error(
				`rosim: the client option input = "{kind}" is unknown (MouseAndKeyboard, Touch or Gamepad)`,
				0
			)
		end
		local hasMouse = not isTouch and not (isGamepad and peer.options.tenFoot)
		setInternal(self, "MouseEnabled", hasMouse)
		setInternal(self, "KeyboardEnabled", hasMouse)
		setInternal(self, "TouchEnabled", isTouch)
		setInternal(self, "AccelerometerEnabled", isTouch)
		setInternal(self, "GyroscopeEnabled", isTouch)
		setInternal(self, "GamepadEnabled", isGamepad)
		local preferred = if isTouch
			then PreferredInput.Touch
			elseif isGamepad then PreferredInput.Gamepad
			else PreferredInput.KeyboardAndMouse
		setInternal(self, "PreferredInput", preferred)
		local state = Devices.of(peer)
		state.lastType = if isTouch
			then UserInputType.Touch
			elseif isGamepad then UserInputType.Gamepad1
			else UserInputType.MouseMovement
		if isGamepad then
			state.gamepads[UserInputType.Gamepad1] = {}
		end
	end)

	-- The player connects a "Keyboard" (with a mouse) or a "Gamepad" while the game runs.
	function Devices.attach(peer, device: string)
		if device == "Keyboard" then
			set(peer, "MouseEnabled", true)
			set(peer, "KeyboardEnabled", true)
		elseif device == "Gamepad" then
			set(peer, "GamepadEnabled", true)
			local gamepads = Devices.of(peer).gamepads
			gamepads[UserInputType.Gamepad1] = gamepads[UserInputType.Gamepad1] or {}
		else
			error(`rosim: "{device}" cannot be attached (Keyboard or Gamepad)`, 2)
		end
	end

	-- Raises an error when a test uses a device the client does not have.
	function Devices.require(peer, property: string, device: string)
		if not Devices.setting(peer, property) then
			error(
				`rosim: {peer.name} plays with {peer.options.input or "MouseAndKeyboard"} and has no {device}`,
				0
			)
		end
	end

	-- ------------------------------------------------------------ InputObjects

	-- Viewport pixels as an InputObject.Position.
	function Devices.toPosition(peer, x: number, y: number, z: number?)
		local insetX, insetY = Screens.inset(peer)
		return vector.create(x - insetX, y - insetY, z or 0)
	end

	function Devices.newInput(peer, inputType, keyCode, state, position, delta)
		local input = engine.new(peer, "InputObject")
		local props = { Position = position, Delta = delta, UserInputType = inputType, KeyCode = keyCode }
		props.UserInputState = state
		for name, value in props do
			setInternal(input, name, value)
		end
		return input
	end

	-- Every property that changes gives a signal: input:GetPropertyChangedSignal("UserInputState").
	function Devices.updateInput(input, state, position, delta)
		if position then
			setInternal(input, "Position", position)
			setInternal(input, "Delta", delta or vector.zero)
		end
		setInternal(input, "UserInputState", state)
	end

	-- Notes which device the player used last.
	function Devices.used(peer, inputType)
		local state = Devices.of(peer)
		local preferred = if inputType == UserInputType.Touch
			then PreferredInput.Touch
			elseif GAMEPADS[inputType] then PreferredInput.Gamepad
			else PreferredInput.KeyboardAndMouse
		set(peer, "PreferredInput", preferred)
		if state.lastType ~= inputType then
			state.lastType = inputType
			engine.fire(userInput(peer), "LastInputTypeChanged", inputType)
		end
	end

	-- The buttons of a gamepad, which gets connected by using it.
	function Devices.gamepad(peer, gamepadType)
		local gamepads = Devices.of(peer).gamepads
		if not gamepads[gamepadType] then
			gamepads[gamepadType] = {}
			set(peer, "GamepadEnabled", true)
			engine.fire(userInput(peer), "GamepadConnected", gamepadType)
		end
		return gamepads[gamepadType]
	end

	-- ------------------------------------------------------------ the mouse

	-- Buttons with Modal = true set the mouse free while they are visible; Elements knows which those are.
	Devices.isFreed = function(_peer): boolean
		return false
	end

	function Devices.isLocked(peer): boolean
		return Devices.setting(peer, "MouseBehavior") ~= MouseBehavior.Default and not Devices.isFreed(peer)
	end

	engine.setters("UserInputService", {
		MouseBehavior = function(peer, _, behavior)
			if behavior == MouseBehavior.LockCenter and not peer.isServer then
				local state = Devices.of(peer)
				local width, height = Screens.size(peer)
				state.x, state.y = width / 2, height / 2
			end
		end,
	})

	-- Moves the hand to a point. Returns how far the cursor moved, or would have moved if it was not locked.
	function Devices.moveMouse(peer, x: number, y: number): (number, number)
		local state = Devices.of(peer)
		local movedX, movedY = x - state.handX, y - state.handY
		state.handX, state.handY = x, y
		if not Devices.isLocked(peer) then
			local width, height = Screens.size(peer)
			x, y = math.clamp(x, 0, width), math.clamp(y, 0, height)
			movedX, movedY = x - state.x, y - state.y
			state.x, state.y = x, y
		end
		Devices.moved(peer, KeyCode.MouseDelta, vector.create(movedX, movedY, 0))
		return movedX, movedY
	end

	-- Adds up movement until the next frame.
	function Devices.moved(peer, code, amount: any)
		local moved = Devices.of(peer).moved
		moved[code] += amount
	end

	engine.onPhase("Input", function(peer)
		local state = states[peer]
		if state then
			state.frame, state.moved = state.moved, standstill()
		end
	end)

	-- ------------------------------------------------------------ questions of scripts

	-- The enum items that are keys of a table, in a fixed order: looping over the table itself would differ each run.
	function Devices.sortedItems(map): { any }
		local items = {}
		for item in map do
			table.insert(items, item)
		end
		table.sort(items, function(a, b)
			return a.Value < b.Value
		end)
		return items
	end

	local function valuesOf(map): { any }
		local list = {}
		for index, item in Devices.sortedItems(map) do
			list[index] = map[item]
		end
		return list
	end

	local function isDown(input): boolean
		return input ~= nil and rawOf(input).props.UserInputState ~= UserInputState.End
	end

	local function connectedGamepads(peer)
		return Devices.sortedItems(Devices.of(peer).gamepads)
	end

	function Devices.isModifierDown(peer, name: string): boolean
		local keys = Devices.of(peer).keys
		return keys[KeyCode["Left" .. name]] ~= nil or keys[KeyCode["Right" .. name]] ~= nil
	end

	engine.methods("InputObject", {
		IsModifierKeyDown = function(peer, _, modifier)
			local name = if modifier == Enum.ModifierKey.Ctrl then "Control" else modifier.Name
			return Devices.isModifierDown(peer, name)
		end,
	})

	-- "ButtonA" and "DPadUp" as the pictures of an Xbox controller, the kind every platform can show.
	local IMAGE_NAMES = {
		ButtonStart = "xboxmenu",
		ButtonSelect = "xboxview",
		ButtonL1 = "xboxLB",
		ButtonR1 = "xboxRB",
		ButtonL2 = "xboxLT",
		ButtonR2 = "xboxRT",
		ButtonL3 = "xboxLS",
		ButtonR3 = "xboxRS",
		Thumbstick1 = "xboxLSDirectional",
		Thumbstick2 = "xboxRSDirectional",
		DPadUp = "dpadUp",
		DPadDown = "dpadDown",
		DPadLeft = "dpadLeft",
		DPadRight = "dpadRight",
		ButtonA = "xboxA",
		ButtonB = "xboxB",
		ButtonX = "xboxX",
		ButtonY = "xboxY",
	}

	-- Texts of an American keyboard.
	local KEY_NAMES = {
		Space = "Space",
		Return = "Enter",
		Escape = "Esc",
		Backspace = "Backspace",
		LeftShift = "LShift",
		RightShift = "RShift",
		LeftControl = "LCtrl",
		RightControl = "RCtrl",
		LeftAlt = "LAlt",
		RightAlt = "RAlt",
	}

	engine.methods("UserInputService", {
		GetMouseLocation = function(peer)
			local state = Devices.of(peer)
			return Vector2.new(state.x, state.y)
		end,
		GetMouseDelta = function(peer)
			if not Devices.isLocked(peer) then
				return Vector2.zero
			end
			local moved = Devices.of(peer).frame[KeyCode.MouseDelta]
			return Vector2.new(moved.x, moved.y) * Devices.setting(peer, "MouseDeltaSensitivity")
		end,
		IsKeyDown = function(peer, _, keyCode)
			return Devices.of(peer).keys[keyCode] ~= nil
		end,
		GetKeysPressed = function(peer)
			return valuesOf(Devices.of(peer).keys)
		end,
		IsMouseButtonPressed = function(peer, _, button)
			return Devices.of(peer).buttons[button] ~= nil
		end,
		GetMouseButtonsPressed = function(peer)
			local list = valuesOf(Devices.of(peer).buttons)
			for index, press in list do
				list[index] = press.input
			end
			return list
		end,
		IsGamepadButtonDown = function(peer, _, gamepadType, keyCode)
			local gamepad = Devices.of(peer).gamepads[gamepadType]
			return gamepad ~= nil and isDown(gamepad[keyCode])
		end,
		GetGamepadState = function(peer, _, gamepadType)
			local gamepad = Devices.of(peer).gamepads[gamepadType]
			return if gamepad then valuesOf(gamepad) else {}
		end,
		GetGamepadConnected = function(peer, _, gamepadType)
			return Devices.of(peer).gamepads[gamepadType] ~= nil
		end,
		GetConnectedGamepads = connectedGamepads,
		GetNavigationGamepads = connectedGamepads,
		GamepadSupports = function(peer, _, gamepadType, keyCode)
			return Devices.of(peer).gamepads[gamepadType] ~= nil and table.find(GAMEPAD_KEYS, keyCode) ~= nil
		end,
		GetSupportedGamepadKeyCodes = function(peer, _, gamepadType)
			return if Devices.of(peer).gamepads[gamepadType] then table.clone(GAMEPAD_KEYS) else {}
		end,
		GetLastInputType = function(peer)
			return Devices.of(peer).lastType
		end,
		GetFocusedTextBox = function(peer)
			local focus = Devices.of(peer).focus
			return if focus then focus.instance else nil
		end,
		GetStringForKeyCode = function(_, _, keyCode)
			local value = keyCode.Value
			if value > 32 and value < 127 then
				return string.upper(string.char(value))
			end
			return KEY_NAMES[keyCode.Name] or if value > 0 and value < 1000 then keyCode.Name else ""
		end,
		GetImageForKeyCode = function(_, _, keyCode)
			local name = IMAGE_NAMES[keyCode.Name]
			return if name then `rbxasset://textures/ui/Controls/{name}.png` else ""
		end,
	})

	return Devices
end
