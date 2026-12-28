--!strict
--[[
	Moving through the interface without a cursor: GuiService.SelectedObject follows the D-pad and the left stick, A
	presses it. While something is selected these inputs reach scripts as gameProcessed. Keyboards do the same with the
	arrow keys and Enter.
]]

return function(engine, Elements, Devices, Pointer, Typing)
	local Enum, KeyCode = engine.Enum, engine.Enum.KeyCode
	local Vector2 = engine.datatypes.Vector2
	local rawOf, setInternal = engine.raw, engine.setInternal
	local Navigation = {}

	local DIRECTIONS = {
		Up = { x = 0, y = -1 },
		Down = { x = 0, y = 1 },
		Left = { x = -1, y = 0 },
		Right = { x = 1, y = 0 },
	}
	local KEYS = {} -- what a key does: a direction, "Press" or "Start"
	for name in DIRECTIONS do
		KEYS[KeyCode["DPad" .. name]] = name
		KEYS[KeyCode[name]] = name
	end
	KEYS[KeyCode.ButtonA] = "Press"
	KEYS[KeyCode.Return] = "Press"
	KEYS[KeyCode.ButtonSelect] = "Start"
	KEYS[KeyCode.BackSlash] = "Start"

	engine.onCreate("GuiService", function(_, self)
		for _, property in { "AutoSelectGuiEnabled", "GuiNavigationEnabled", "TouchControlsEnabled" } do
			setInternal(self, property, true)
		end
	end)

	local function setting(peer, property: string)
		return rawOf(engine.service(peer, "GuiService")).props[property]
	end

	function Navigation.selected(peer)
		local selected = setting(peer, "SelectedObject")
		return if selected then rawOf(selected) else nil
	end

	local function choose(peer, node)
		setInternal(engine.service(peer, "GuiService"), "SelectedObject", if node then node.instance else nil)
	end
	Navigation.select = choose

	-- ------------------------------------------------------------ telling the elements

	local direction: { [any]: any } = {} -- of the move that is changing the selection

	engine.setters("GuiService", {
		SelectedObject = function(peer, _, selected, before)
			local towards = direction[peer] or Enum.GuiNavigationDirection.None
			if before then
				engine.fire(before, "SelectionLost", towards)
			end
			if selected then
				engine.fire(selected, "SelectionGained", towards)
			end
			local told = {}
			for _, instance in { before or false, selected or false } do
				local node = if instance then rawOf(instance) else nil
				while node and not told[node] do
					told[node] = true
					if engine.isA(node.instance, "GuiBase2d") then
						engine.fire(
							node.instance,
							"SelectionChanged",
							node.instance == selected,
							before,
							selected
						)
					end
					node = node.parent
				end
			end
		end,
	})

	-- ------------------------------------------------------------ choosing

	-- What a ScrollingFrame hides can be selected, it scrolls there.
	local function isInReach(node): boolean
		local current = node
		while current and current.className ~= "PlayerGui" do
			if
				(current == node or current.className == "ScrollingFrame") and Elements.visiblePart(current)
			then
				return true
			end
			current = current.parent
		end
		return false
	end

	-- Everything a gamepad could select below `parent`, in the order of the tree.
	local function candidates(parent)
		local list = {}
		local function visit(node)
			if node.props.Visible == false or node.props.Enabled == false then
				return
			elseif node.props.Selectable and isInReach(node) then
				table.insert(list, node)
			end
			for _, child in node.children do
				visit(child)
			end
		end
		visit(parent)
		return list
	end

	local function first(parent)
		local best
		for _, node in candidates(parent) do
			if not best or node.props.SelectionOrder < best.props.SelectionOrder then
				best = node
			end
		end
		return best
	end

	-- Distance to a candidate, or nil if it does not lie in that direction. Being off to the side counts double.
	local function distance(from, to, towards): number?
		local fromX, fromY = from.x + from.width / 2, from.y + from.height / 2
		local toX, toY = to.x + to.width / 2, to.y + to.height / 2
		local along = (toX - fromX) * towards.x + (toY - fromY) * towards.y
		local aside = math.abs((toX - fromX) * towards.y + (toY - fromY) * towards.x)
		if along <= 1 then
			return nil
		end
		return along + aside * 2
	end

	local function nearest(current, parent, towards)
		local best, bestDistance
		for _, node in candidates(parent) do
			local away = if node ~= current then distance(current.box, node.box, towards) else nil
			if away and (not bestDistance or away < bestDistance) then
				best, bestDistance = node, away
			end
		end
		return best
	end

	local function neighbour(peer, current, name: string)
		local explicit = current.props["NextSelection" .. name]
		if explicit then
			local node = rawOf(explicit)
			return if node.props.Selectable and not Elements.hiddenBecause(node) then node else nil
		end
		-- Selection groups first, from the inside out.
		local group = current.parent
		while group and group.className ~= "PlayerGui" do
			if group.props.SelectionGroup then
				local found = nearest(current, group, DIRECTIONS[name])
				if found or group.props["SelectionBehavior" .. name] == Enum.SelectionBehavior.Stop then
					return found
				end
			end
			group = group.parent
		end
		return nearest(current, rawOf(peer.player.PlayerGui), DIRECTIONS[name])
	end

	-- Scrolls the frames around an element until it can be seen.
	local function reveal(node)
		local frame = node.parent
		while frame and frame.className ~= "PlayerGui" do
			if frame.className == "ScrollingFrame" and Elements.boxOf(node) and frame.box then
				local box, window = node.box, frame.box
				local right, bottom =
					window.x + window.scroll.windowWidth, window.y + window.scroll.windowHeight
				local x = math.max(0, box.x + box.width - right) + math.min(0, box.x - window.x)
				local y = math.max(0, box.y + box.height - bottom) + math.min(0, box.y - window.y)
				if x ~= 0 or y ~= 0 then
					Pointer.scroll(frame, x, y)
				end
			end
			frame = frame.parent
		end
	end

	function Navigation.move(peer, name: string)
		local current = Navigation.selected(peer)
		local target = if current then neighbour(peer, current, name) else nil
		if target then
			direction[peer] = Enum.GuiNavigationDirection[name]
			choose(peer, target)
			direction[peer] = nil
			reveal(target)
		end
	end

	-- ------------------------------------------------------------ keys and sticks

	-- A key or gamepad button goes down or up. Returns whether the interface took it.
	function Navigation.key(peer, keyCode, isDown: boolean, input): boolean
		local action = KEYS[keyCode]
		if not action or not setting(peer, "GuiNavigationEnabled") then
			return false
		end
		local selected = Navigation.selected(peer)
		if action == "Start" then
			if isDown and selected then
				choose(peer, nil)
			elseif isDown and setting(peer, "AutoSelectGuiEnabled") then
				choose(peer, first(rawOf(peer.player.PlayerGui)))
			end
			return selected ~= nil or Navigation.selected(peer) ~= nil
		elseif not selected then
			return false
		elseif action ~= "Press" then
			if isDown then
				Navigation.move(peer, action)
			end
			return true
		end
		local held = Devices.of(peer).held
		if isDown then
			engine.fire(selected.instance, "InputBegan", input)
			if selected.className == "TextBox" then
				Typing.focus(peer, selected, input)
			elseif Pointer.BUTTONS[selected.className] and selected.props.Interactable then
				held[keyCode] = selected
				Pointer.holdButton(peer, selected, input)
			end
			return true
		end
		engine.fire(selected.instance, "InputEnded", input)
		local button = held[keyCode]
		held[keyCode] = nil
		if button then
			Pointer.letGo(peer, button, input)
			if button == selected then
				Pointer.click(button, input)
			end
		end
		return true
	end

	local STICK_ON, STICK_OFF = 0.6, 0.4

	-- The left stick moves the selection once per push.
	function Navigation.stick(peer, keyCode, x: number, y: number): boolean
		local selected = Navigation.selected(peer)
		if keyCode ~= KeyCode.Thumbstick1 or not selected or not setting(peer, "GuiNavigationEnabled") then
			return false
		end
		local state = Devices.of(peer)
		local strength = math.max(math.abs(x), math.abs(y))
		if strength < STICK_OFF then
			state.stickPushed = false
		elseif strength > STICK_ON and not state.stickPushed then
			state.stickPushed = true
			if math.abs(x) > math.abs(y) then
				Navigation.move(peer, if x > 0 then "Right" else "Left")
			else
				Navigation.move(peer, if y > 0 then "Up" else "Down")
			end
		end
		return true
	end

	-- ------------------------------------------------------------ service

	engine.methods("GuiService", {
		Select = function(peer, _, parent)
			if peer.isServer then
				engine.fail("Select can only be called from a client")
			end
			local node = first(rawOf(parent))
			if node then
				choose(peer, node)
			end
		end,
	})

	-- What cannot be seen any more loses the selection.
	engine.onFrame(function(peer)
		if not peer.isServer then
			local selected = Navigation.selected(peer)
			if selected and (selected.destroyed or Elements.hiddenBecause(selected)) then
				choose(peer, nil)
			end
		end
	end)

	return Navigation
end
