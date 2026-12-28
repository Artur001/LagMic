--!strict
--[[
	What the mouse and fingers do to the interface: hovering, pressing, clicking, scrolling, gestures. The other parts
	call these functions with a "press" (devices.luau); they answer whether the interface kept the input for itself,
	which scripts see as gameProcessed.
]]

return function(engine, Elements, Devices)
	local Enum = engine.Enum
	local Vector2 = engine.datatypes.Vector2
	local GuiState, InputSink, UserInputType = Enum.GuiState, Enum.InputSink, Enum.UserInputType
	local ScrollingDirection = Enum.ScrollingDirection
	local rawOf, setInternal = engine.raw, engine.setInternal
	local Pointer = {}

	local DRAG_DISTANCE = 8 -- pixels a finger may slip before it is no longer a tap
	local WHEEL_STEP = 100 -- pixels per notch of the wheel
	local DOUBLE_CLICK_TIME = 0.5
	local LONG_PRESS_TIME = 0.5

	local BUTTONS = { TextButton = true, ImageButton = true }
	Pointer.BUTTONS = BUTTONS

	local function fire(node, event: string, ...)
		if not node.destroyed then
			engine.fire(node.instance, event, ...)
		end
	end

	-- ------------------------------------------------------------ who gets an input

	-- Whether an element keeps an input from everything below it. Movement passes through buttons.
	local function isSink(node, isPress: boolean): boolean
		local props = node.props
		if props.InputSink == InputSink.All then
			return true
		elseif BUTTONS[node.className] then
			return isPress and (props.Active or props.InputSink == InputSink.Activate)
		end
		return props.Active or (isPress and props.InputSink == InputSink.Activate)
	end
	Pointer.isSink = isSink

	-- The elements an input reaches, topmost first, and whether the last one keeps it.
	local function reached(peer, x: number, y: number, isPress: boolean): ({ any }, boolean)
		local nodes = {}
		for _, node in Elements.at(peer, x, y) do
			table.insert(nodes, node)
			if isSink(node, isPress) then
				return nodes, true
			end
		end
		return nodes, false
	end
	Pointer.reached = reached

	-- ------------------------------------------------------------ GuiState

	-- Shown state of an element: what is pressed stays pressed, whatever the mouse does.
	local function refreshState(peer, node)
		if node.destroyed then
			return
		end
		local guiState = GuiState.Idle
		if not node.props.Interactable then
			guiState = GuiState.NonInteractable
		elseif node.pressedBy and next(node.pressedBy) then
			guiState = GuiState.Press
		elseif table.find(Devices.of(peer).hovered, node) then
			guiState = GuiState.Hover
		end
		setInternal(node.instance, "GuiState", guiState)
	end

	engine.setters("GuiObject", {
		Interactable = function(peer, self)
			if not peer.isServer then
				refreshState(peer, rawOf(self))
			end
		end,
	})

	-- ------------------------------------------------------------ hovering

	local function compare(before: { any }, now: { any }, entered, left)
		for _, node in now do
			if not table.find(before, node) then
				entered(node)
			end
		end
		for _, node in before do
			if not table.find(now, node) then
				left(node)
			end
		end
	end

	-- The mouse is at its place in Devices now. Returns whether the interface kept the movement.
	function Pointer.hover(peer, input): boolean
		local state = Devices.of(peer)
		local x, y = state.x, state.y
		local before, now, sunk = state.hovered, {}, false
		if not Devices.isLocked(peer) then
			now, sunk = reached(peer, x, y, false)
		end
		state.hovered = now

		-- MouseEnter and MouseLeave also happen below other elements.
		local below = Elements.at(peer, x, y)
		compare(state.under, below, function(node)
			fire(node, "MouseEnter", x, y)
		end, function(node)
			fire(node, "MouseLeave", x, y)
		end)
		state.under = below
		for _, node in below do
			fire(node, "MouseMoved", x, y)
		end

		for _, node in now do
			if table.find(before, node) then
				fire(node, "InputChanged", input)
			end
		end
		compare(before, now, function(node)
			fire(node, "InputBegan", input)
			refreshState(peer, node)
		end, function(node)
			fire(node, "InputEnded", input)
			refreshState(peer, node)
		end)
		return sunk
	end

	-- ------------------------------------------------------------ clicking

	-- Called with (peer, button, isDown, input) when a button of the interface is held down or let go.
	Pointer.buttonListeners = {}

	local function tellListeners(peer, button, isDown: boolean, input)
		for _, listener in Pointer.buttonListeners do
			listener(peer, button, isDown, input)
		end
	end

	-- `input` is also what holds it: two fingers can be on one button.
	function Pointer.holdButton(peer, button, input)
		button.pressedBy = button.pressedBy or {}
		button.pressedBy[input] = true
		refreshState(peer, button)
		tellListeners(peer, button, true, input)
	end

	function Pointer.letGo(peer, button, input)
		if button.pressedBy and button.pressedBy[input] then
			button.pressedBy[input] = nil
			refreshState(peer, button)
			tellListeners(peer, button, false, input)
		end
	end

	-- A finished click, tap or press of the A button.
	function Pointer.click(button, input)
		if not button.props.Interactable then
			return
		end
		local now = engine.session.now
		local isRepeat = button.clickedAt and now - button.clickedAt < DOUBLE_CLICK_TIME
		button.clickedAt = now
		button.clickCount = if isRepeat then button.clickCount + 1 else 0
		fire(button, "MouseButton1Click")
		if button.props.Active then
			fire(button, "Activated", input, button.clickCount)
		end
	end

	-- ------------------------------------------------------------ scrolling

	-- Moves the canvas as far as it goes. Returns whether it moved.
	local function scroll(node, x: number, y: number): boolean
		local box = Elements.boxOf(node)
		local props = node.props
		if not box or not props.ScrollingEnabled then
			return false
		end
		local direction, extent = props.ScrollingDirection, box.scroll
		x = if direction == ScrollingDirection.Y then 0 else x
		y = if direction == ScrollingDirection.X then 0 else y
		local newX = math.clamp(extent.offsetX + x, 0, math.max(0, extent.canvasWidth - extent.windowWidth))
		local newY = math.clamp(extent.offsetY + y, 0, math.max(0, extent.canvasHeight - extent.windowHeight))
		if newX == extent.offsetX and newY == extent.offsetY then
			return false
		end
		setInternal(node.instance, "CanvasPosition", Vector2.new(newX, newY))
		return true
	end
	Pointer.scroll = scroll

	local function canScroll(node, sideways: boolean): boolean
		local props = node.props
		if node.className ~= "ScrollingFrame" or not props.ScrollingEnabled then
			return false
		end
		local extent = node.box.scroll
		if sideways then
			return props.ScrollingDirection ~= ScrollingDirection.Y
				and extent.canvasWidth > extent.windowWidth
		end
		return props.ScrollingDirection ~= ScrollingDirection.X and extent.canvasHeight > extent.windowHeight
	end

	-- One or more notches of the wheel, positive away from the player.
	function Pointer.wheel(peer, notches: number, input): boolean
		local state = Devices.of(peer)
		if Devices.isLocked(peer) then
			return false
		end
		local nodes, sunk = reached(peer, state.x, state.y, false)
		local event = if notches > 0 then "MouseWheelForward" else "MouseWheelBackward"
		local scrolled = false
		for _, node in nodes do
			fire(node, "InputChanged", input)
			fire(node, event, state.x, state.y)
			if not scrolled and canScroll(node, false) then
				scroll(node, 0, -notches * WHEEL_STEP)
				scrolled = true
			end
		end
		return sunk or scrolled
	end

	-- ------------------------------------------------------------ pressing

	-- Called with (peer, node or nil, input) when something is pressed; text boxes take or lose their focus.
	Pointer.onPress = function(_peer, _node, _input) end

	-- A mouse button or finger goes down.
	function Pointer.down(peer, press): boolean
		local inputType = press.input.UserInputType
		local isMain = inputType == UserInputType.MouseButton1 or inputType == UserInputType.Touch
		local isTouch = inputType == UserInputType.Touch
		local nodes, sunk = {}, false
		if isTouch or not Devices.isLocked(peer) then
			nodes, sunk = reached(peer, press.x, press.y, true)
		end
		press.nodes = nodes
		press.startedAt = engine.session.now
		press.sunk = sunk
		local textBox
		for _, node in nodes do
			fire(node, "InputBegan", press.input)
			if BUTTONS[node.className] and node.props.Interactable then
				if isMain then
					fire(node, "MouseButton1Down", press.x, press.y)
				elseif inputType == UserInputType.MouseButton2 then
					fire(node, "MouseButton2Down", press.x, press.y)
				end
				if not press.button then
					press.button = node
					press.isMain = isMain
					if isMain then
						Pointer.holdButton(peer, node, press.input)
					end
				end
			elseif node.className == "TextBox" and node.props.Interactable then
				textBox = textBox or node
			end
		end
		if isMain then
			Pointer.onPress(peer, textBox, press.input)
		end
		return sunk or textBox ~= nil
	end

	-- A finger that slides far enough scrolls the frame below it and is no tap any more.
	local function dragCanvas(peer, press, moveX: number, moveY: number)
		if not press.dragged then
			local distanceX, distanceY = press.x - press.startX, press.y - press.startY
			if math.max(math.abs(distanceX), math.abs(distanceY)) <= DRAG_DISTANCE then
				return
			end
			press.dragged = true
			local sideways = math.abs(distanceX) > math.abs(distanceY)
			-- A button keeps the press from what is below it, but not from the list it belongs to.
			local candidates = table.clone(press.nodes)
			local ancestor = if #candidates > 0 then candidates[#candidates].parent else nil
			while ancestor do
				table.insert(candidates, ancestor)
				ancestor = ancestor.parent
			end
			for _, node in candidates do
				if not node.destroyed and node.box and canScroll(node, sideways) then
					press.scroller = node
					if press.button then
						Pointer.letGo(peer, press.button, press.input)
						press.button = nil
					end
					scroll(node, -distanceX, -distanceY)
					return
				end
			end
		elseif press.scroller then
			scroll(press.scroller, -moveX, -moveY)
		end
	end

	-- A finger moved to press.x, press.y.
	function Pointer.drag(peer, press, moveX: number, moveY: number): boolean
		local nodes, sunk = reached(peer, press.x, press.y, true)
		for _, node in nodes do
			fire(node, "InputChanged", press.input)
		end
		dragCanvas(peer, press, moveX, moveY)
		return press.sunk or sunk or press.scroller ~= nil
	end

	-- A mouse button or finger goes up. `cancelled`: the system took the finger away, nothing gets clicked.
	function Pointer.up(peer, press, cancelled: boolean?): boolean
		local inputType = press.input.UserInputType
		local isTouch = inputType == UserInputType.Touch
		local nodes, sunk = {}, false
		if isTouch or not Devices.isLocked(peer) then
			nodes, sunk = reached(peer, press.x, press.y, true)
		end
		for _, node in nodes do
			fire(node, "InputEnded", press.input)
			if BUTTONS[node.className] and node.props.Interactable then
				if inputType == UserInputType.MouseButton2 then
					fire(node, "MouseButton2Up", press.x, press.y)
				elseif inputType ~= UserInputType.MouseButton3 then
					fire(node, "MouseButton1Up", press.x, press.y)
				end
			end
		end
		local button = press.button
		if button then
			if press.isMain then
				Pointer.letGo(peer, button, press.input)
			end
			if not cancelled and table.find(nodes, button) then
				local isLong = isTouch and engine.session.now - press.startedAt >= LONG_PRESS_TIME
				if press.isMain then
					Pointer.click(button, press.input)
				elseif inputType == UserInputType.MouseButton2 then
					fire(button, "MouseButton2Click")
				end
				if isLong or inputType == UserInputType.MouseButton2 then
					fire(button, "SecondaryActivated", press.input)
				end
			end
		end
		return sunk or (isTouch and press.sunk)
	end

	-- ------------------------------------------------------------ modal buttons

	-- Buttons with Modal = true, which free a locked mouse as long as they can be seen.
	local modals: { [any]: { [any]: boolean } } = {}
	engine.onChanged("GuiButton", function(peer, self, property)
		if property == "Modal" and not peer.isServer then
			modals[peer] = modals[peer] or {}
			modals[peer][rawOf(self)] = if rawOf(self).props.Modal then true else nil
		end
	end)
	engine.onPeerRemoved(function(peer)
		modals[peer] = nil
	end)

	Devices.isFreed = function(peer): boolean
		if not modals[peer] or Devices.of(peer).buttons[UserInputType.MouseButton2] then
			return false
		end
		for button in modals[peer] do
			if not button.destroyed and not Elements.hiddenBecause(button) then
				return true
			end
		end
		return false
	end

	return Pointer
end
