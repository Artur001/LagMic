--!strict
--[[
	What a virtual player does with mouse, keyboard, fingers and gamepad: the client:mouseMove(), client:key() ...
	methods. Every input goes through the interface first, then to bound actions, then to the UserInputService events,
	with gameProcessed telling scripts whether somebody took it. Handlers run right away, one input after the other,
	like on the platform.
]]

return function(engine, parts)
	local Devices, Pointer, Gestures = parts.Devices, parts.Pointer, parts.Gestures
	local Typing, Navigation = parts.Typing, parts.Navigation
	local Actions, Bindings, Mouse = parts.Actions, parts.Bindings, parts.Mouse
	local Enum = engine.Enum
	local UserInputType, UserInputState, KeyCode = Enum.UserInputType, Enum.UserInputState, Enum.KeyCode
	local Begin, Change, End = UserInputState.Begin, UserInputState.Change, UserInputState.End
	local NONE = KeyCode.None

	local function fire(peer, event: string, ...)
		engine.fire(engine.service(peer, "UserInputService"), event, ...)
	end

	-- Runs the event handlers now, unless this was called by one: then they are next in the queue anyway.
	local function settle(peer)
		if peer.depth == 0 then
			engine.session:armDeadline()
			engine.scheduler.flush(peer)
			host.setDeadline()
		end
	end

	local EVENTS = { [Begin] = "InputBegan", [Change] = "InputChanged", [End] = "InputEnded" }

	-- The second half of every input: actions, then events. `processed`: the interface took it.
	local function pass(peer, input, state, processed: boolean): boolean
		Devices.used(peer, input.UserInputType)
		processed = Actions.handle(peer, input, state, processed) or processed
		fire(peer, EVENTS[state], input, processed)
		return processed
	end

	-- ------------------------------------------------------------ mouse

	local function needMouse(peer)
		Devices.require(peer, "MouseEnabled", "mouse")
	end

	local function mousePosition(peer, z: number?)
		local state = Devices.of(peer)
		return Devices.toPosition(peer, state.x, state.y, z)
	end

	local function mouseMove(peer, x: number, y: number)
		needMouse(peer)
		local state = Devices.of(peer)
		local movedX, movedY = Devices.moveMouse(peer, x, y)
		if movedX == 0 and movedY == 0 then
			return
		end
		local position, delta = mousePosition(peer), vector.create(movedX, movedY, 0)
		if not state.movement then
			state.movement =
				Devices.newInput(peer, UserInputType.MouseMovement, NONE, Change, position, delta)
		end
		Devices.updateInput(state.movement, Change, position, delta)
		local processed = Pointer.hover(peer, state.movement)
		Bindings.position(peer, KeyCode.MousePosition, state.x, state.y)
		processed = pass(peer, state.movement, Change, processed)
		Mouse.fire(peer, "Move", false)
		settle(peer)
	end

	local MOUSE_KEYS = {
		[UserInputType.MouseButton1] = KeyCode.MouseLeftButton,
		[UserInputType.MouseButton2] = KeyCode.MouseRightButton,
		[UserInputType.MouseButton3] = KeyCode.MouseMiddleButton,
	}

	-- Names used by the old mouse object; it knows no third button.
	local OLD_NAMES = { [UserInputType.MouseButton1] = "Button1", [UserInputType.MouseButton2] = "Button2" }

	local function mouseButton(button)
		button = button or UserInputType.MouseButton1
		if not MOUSE_KEYS[button] then
			error(`rosim: {button} is no mouse button (use Enum.UserInputType.MouseButton1 to 3)`, 3)
		end
		return button
	end

	local function mouseDown(peer, button)
		button = mouseButton(button)
		needMouse(peer)
		local state = Devices.of(peer)
		if state.buttons[button] then
			error(`rosim: {button.Name} is down already`, 2)
		end
		local press = { x = state.x, y = state.y, startX = state.x, startY = state.y }
		press.input = Devices.newInput(peer, button, NONE, Begin, mousePosition(peer), vector.zero)
		state.buttons[button] = press
		local processed = Pointer.down(peer, press)
		Bindings.key(peer, MOUSE_KEYS[button], 1, processed)
		processed = pass(peer, press.input, Begin, processed)
		if OLD_NAMES[button] then
			Mouse.fire(peer, OLD_NAMES[button] .. "Down", processed)
		end
		settle(peer)
	end

	local function mouseUp(peer, button)
		button = mouseButton(button)
		needMouse(peer)
		local state = Devices.of(peer)
		local press = state.buttons[button]
		if not press then
			error(`rosim: {button.Name} is not down`, 2)
		end
		state.buttons[button] = nil
		press.x, press.y = state.x, state.y
		Devices.updateInput(press.input, End, mousePosition(peer))
		local processed = Pointer.up(peer, press)
		Bindings.key(peer, MOUSE_KEYS[button], 0, processed)
		processed = pass(peer, press.input, End, processed)
		if OLD_NAMES[button] then
			Mouse.fire(peer, OLD_NAMES[button] .. "Up", processed)
		end
		settle(peer)
	end

	local function mouseWheel(peer, notches: number)
		needMouse(peer)
		local state = Devices.of(peer)
		-- one event per notch, as mice send them
		local direction = math.sign(notches)
		for _ = 1, math.max(1, math.abs(notches)) do
			local position = mousePosition(peer, direction)
			if not state.wheel then
				state.wheel =
					Devices.newInput(peer, UserInputType.MouseWheel, NONE, Change, position, vector.zero)
			end
			Devices.updateInput(state.wheel, Change, position)
			local processed = Pointer.wheel(peer, direction, state.wheel)
			Devices.moved(peer, KeyCode.MouseWheel, direction)
			fire(peer, "PointerAction", direction, engine.datatypes.Vector2.zero, 0, processed)
			processed = pass(peer, state.wheel, Change, processed)
			Mouse.fire(peer, if direction > 0 then "WheelForward" else "WheelBackward", processed)
			settle(peer)
		end
	end

	-- ------------------------------------------------------------ keyboard

	local function checkKey(keyCode)
		if typeof(keyCode) ~= "EnumItem" or keyCode.EnumType ~= KeyCode then
			error(`rosim: Enum.KeyCode expected, got {typeof(keyCode)}`, 3)
		end
	end

	local function keyDown(peer, keyCode)
		checkKey(keyCode)
		Devices.require(peer, "KeyboardEnabled", "keyboard")
		local keys = Devices.of(peer).keys
		if keys[keyCode] then
			error(`rosim: the key {keyCode.Name} is down already`, 2)
		end
		local input = Devices.newInput(peer, UserInputType.Keyboard, keyCode, Begin, vector.zero, vector.zero)
		keys[keyCode] = input
		local processed = Typing.key(peer, keyCode, input) or Navigation.key(peer, keyCode, true, input)
		Bindings.key(peer, keyCode, 1, processed)
		processed = pass(peer, input, Begin, processed)
		if keyCode == KeyCode.Space and not processed and peer.player.Character then
			fire(peer, "JumpRequest")
		end
		settle(peer)
	end

	local function keyUp(peer, keyCode)
		checkKey(keyCode)
		local state = Devices.of(peer)
		local input = state.keys[keyCode]
		if not input then
			error(`rosim: the key {keyCode.Name} is not down`, 2)
		end
		state.keys[keyCode] = nil
		Devices.updateInput(input, End)
		local processed = Navigation.key(peer, keyCode, false, input) or state.focus ~= nil
		Bindings.key(peer, keyCode, 0, processed)
		pass(peer, input, End, processed)
		settle(peer)
	end

	-- ------------------------------------------------------------ fingers

	-- GetMouseLocation() and the old mouse object answer with the last finger.
	local function placeFinger(peer, press, x: number, y: number)
		local state = Devices.of(peer)
		press.x, press.y = x, y
		state.x, state.y = x, y
	end

	local function touch(peer, id)
		local press = Devices.of(peer).touches[id]
		if not press then
			error(`rosim: there is no finger {id} on the screen (touchStart puts it there)`, 3)
		end
		return press
	end

	local function touchStart(peer, id, x: number, y: number)
		Devices.require(peer, "TouchEnabled", "touchscreen")
		local touches = Devices.of(peer).touches
		if touches[id] then
			error(`rosim: finger {id} is on the screen already`, 2)
		end
		local position = Devices.toPosition(peer, x, y)
		local press = { id = id, startX = x, startY = y }
		placeFinger(peer, press, x, y)
		press.input = Devices.newInput(peer, UserInputType.Touch, NONE, Begin, position, vector.zero)
		touches[id] = press
		local processed = Pointer.down(peer, press)
		Gestures.down(peer, press, processed)
		Bindings.position(peer, KeyCode.TouchPosition, x, y)
		processed = pass(peer, press.input, Begin, processed)
		fire(peer, "TouchStarted", press.input, processed)
		Mouse.fire(peer, "Button1Down", processed)
		settle(peer)
	end

	local function touchMove(peer, id, x: number, y: number)
		local press = touch(peer, id)
		local movedX, movedY = x - press.x, y - press.y
		if movedX == 0 and movedY == 0 then
			return
		end
		placeFinger(peer, press, x, y)
		local position, delta = Devices.toPosition(peer, x, y), vector.create(movedX, movedY, 0)
		Devices.updateInput(press.input, Change, position, delta)
		local processed = Pointer.drag(peer, press, movedX, movedY)
		local spread = Gestures.move(peer)
		if press == Gestures.firstFinger(peer) then
			Bindings.position(peer, KeyCode.TouchPosition, x, y)
			Devices.moved(peer, KeyCode.TouchDelta, delta)
		end
		Devices.moved(peer, KeyCode.TouchPinch, spread)
		processed = pass(peer, press.input, Change, processed)
		fire(peer, "TouchMoved", press.input, processed)
		Mouse.fire(peer, "Move", false)
		settle(peer)
	end

	local function touchEnd(peer, id, x: number?, y: number?)
		local press = touch(peer, id)
		if x and y then
			touchMove(peer, id, x, y)
		end
		Gestures.up(peer, press)
		Devices.of(peer).touches[id] = nil
		Devices.updateInput(press.input, End, Devices.toPosition(peer, press.x, press.y))
		local processed = pass(peer, press.input, End, Pointer.up(peer, press))
		fire(peer, "TouchEnded", press.input, processed)
		Mouse.fire(peer, "Button1Up", processed)
		settle(peer)
	end

	-- ------------------------------------------------------------ gamepad

	local ANALOG = { [KeyCode.ButtonL2] = true, [KeyCode.ButtonR2] = true }

	-- `value`: true, false, or 0 to 1 for the triggers; without it the button is pressed and released.
	local function gamepad(peer, keyCode, value: any)
		checkKey(keyCode)
		if value == nil then
			gamepad(peer, keyCode, true)
			gamepad(peer, keyCode, false)
			return
		end
		local amount = if value == true then 1 elseif value == false then 0 else value
		if amount ~= 0 and amount ~= 1 and not ANALOG[keyCode] then
			error(`rosim: {keyCode.Name} is either pressed or not`, 2)
		end
		local buttons = Devices.gamepad(peer, UserInputType.Gamepad1)
		local input = buttons[keyCode]
		if not input then
			input = Devices.newInput(peer, UserInputType.Gamepad1, keyCode, End, vector.zero, vector.zero)
			buttons[keyCode] = input
		end
		local before = input.Position.z
		if before == amount then
			return
		end
		local state = if amount == 0 then End elseif before == 0 then Begin else Change
		Devices.updateInput(input, state, vector.create(0, 0, amount), vector.create(0, 0, amount - before))
		local processed = false
		if state ~= Change then
			processed = Navigation.key(peer, keyCode, state == Begin, input)
		end
		Bindings.key(peer, keyCode, amount, processed)
		processed = pass(peer, input, state, processed)
		if keyCode == KeyCode.ButtonA and state == Begin and not processed and peer.player.Character then
			fire(peer, "JumpRequest")
		end
		settle(peer)
	end

	-- x to the right, y up, both from -1 to 1.
	local function stick(peer, keyCode, x: number, y: number)
		if keyCode ~= KeyCode.Thumbstick1 and keyCode ~= KeyCode.Thumbstick2 then
			error("rosim: stick() expects Enum.KeyCode.Thumbstick1 or Thumbstick2", 2)
		end
		local buttons = Devices.gamepad(peer, UserInputType.Gamepad1)
		local position = vector.create(math.clamp(x, -1, 1), math.clamp(y, -1, 1), 0)
		local input = buttons[keyCode]
		if not input then
			input = Devices.newInput(peer, UserInputType.Gamepad1, keyCode, Change, vector.zero, vector.zero)
			buttons[keyCode] = input
		end
		if input.Position == position then
			return
		end
		Devices.updateInput(input, Change, position, position - input.Position)
		local processed = Navigation.stick(peer, keyCode, position.x, position.y)
		Bindings.stick(peer, keyCode, position.x, position.y, processed)
		pass(peer, input, Change, processed)
		settle(peer)
	end

	-- ------------------------------------------------------------ window

	-- Another program covers the game, or it comes back. Whatever is held down is let go, as the platform does.
	local function setWindowFocus(peer, hasFocus: boolean)
		if hasFocus then
			fire(peer, "WindowFocused")
		else
			local state = Devices.of(peer)
			for _, keyCode in Devices.sortedItems(state.keys) do
				keyUp(peer, keyCode)
			end
			for _, button in Devices.sortedItems(state.buttons) do
				mouseUp(peer, button)
			end
			local press = Gestures.firstFinger(peer)
			while press do
				touchEnd(peer, press.id)
				press = Gestures.firstFinger(peer)
			end
			fire(peer, "WindowFocusReleased")
		end
		settle(peer)
	end

	engine.clientMethods({
		mouseMove = mouseMove,
		mouseDown = mouseDown,
		mouseUp = mouseUp,
		mouseWheel = mouseWheel,
		keyDown = keyDown,
		keyUp = keyUp,
		key = function(peer, keyCode)
			keyDown(peer, keyCode)
			keyUp(peer, keyCode)
		end,
		touchStart = touchStart,
		touchMove = touchMove,
		touchEnd = touchEnd,
		gamepad = gamepad,
		stick = stick,
		setWindowFocus = setWindowFocus,
		attach = Devices.attach,
	})

	return { settle = settle }
end
