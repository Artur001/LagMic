--!strict
--[[
	The Input Action System: InputBindings turn keys, sticks, movement and buttons of the interface into the state of
	their InputAction; the InputContext around it decides who gets an input when several want it.

	An action takes the value of whichever of its bindings is pushed furthest. Movement (MouseDelta, TouchDelta,
	MouseWheel, TouchPinch) is a speed, measured from frame to frame, so it falls back to 0 by itself.
]]

return function(engine, Devices, Pointer)
	local datatypes, Enum = engine.datatypes, engine.Enum
	local Vector2, KeyCode = datatypes.Vector2, Enum.KeyCode
	local Kind, PreferredInput = Enum.InputActionType, Enum.PreferredInput
	local rawOf, setInternal = engine.raw, engine.setInternal
	local Bindings = {}

	local DEFAULT_PRIORITY = 1000
	local NEUTRAL = {
		[Kind.Bool] = false,
		[Kind.Direction1D] = 0,
		[Kind.Direction2D] = Vector2.zero,
		[Kind.Direction3D] = vector.zero,
		[Kind.ViewportPosition] = Vector2.zero,
	}
	local TYPE_NAMES = {
		[Kind.Bool] = "boolean",
		[Kind.Direction1D] = "number",
		[Kind.Direction2D] = "Vector2",
		[Kind.Direction3D] = "Vector3",
		[Kind.ViewportPosition] = "Vector2",
	}
	-- Properties of an InputBinding that name a key, with the direction they stand for.
	local CODES = { "KeyCode", "Up", "Down", "Left", "Right", "Forward", "Backward" }

	local SPEEDS = { KeyCode.MouseDelta, KeyCode.MouseWheel, KeyCode.TouchDelta, KeyCode.TouchPinch }

	-- raw InputBindings of every client, oldest first
	local bindings: { [any]: { any } } = {}
	engine.onPeerRemoved(function(peer)
		bindings[peer] = nil
	end)

	-- ------------------------------------------------------------ where a binding belongs

	local function actionOf(binding)
		local parent = binding.parent
		return if parent and parent.className == "InputAction" then parent else nil
	end

	local function contextOf(action)
		local ancestor = action.parent
		while ancestor and ancestor.className ~= "InputContext" do
			ancestor = ancestor.parent
		end
		return ancestor
	end

	local function isActive(action): boolean
		if not action.inGame or not action.props.Enabled then
			return false
		end
		local context = contextOf(action)
		return context == nil or context.props.Enabled
	end

	-- ------------------------------------------------------------ values

	-- amounts: what the binding received last, per KeyCode: a number from 0 to 1 or, for sticks and movement, a vector.
	-- The pressed button of the interface counts as KeyCode "button".
	local function amount(binding, property: string): number
		local value = binding.amounts[binding.props[property]]
		return if type(value) == "number" then value else 0
	end

	local function shapeStick(props, value: vector): vector
		local length = vector.magnitude(value)
		local least, most = props.Deadzone.Min, props.Deadzone.Max
		if length <= least then
			return vector.zero
		end
		local strength = math.clamp((length - least) / math.max(most - least, 1e-3), 0, 1)
		return value / length * strength ^ math.max(props.ResponseCurve, 1)
	end

	-- What the keys for the directions add up to.
	local function composite(binding): vector
		local sum = vector.create(
			amount(binding, "Right") - amount(binding, "Left"),
			amount(binding, "Up") - amount(binding, "Down"),
			amount(binding, "Backward") - amount(binding, "Forward")
		)
		local length = vector.magnitude(sum)
		return if binding.props.ClampMagnitudeToOne and length > 1 then sum / length else sum
	end

	local function valueOf(binding, kind): any
		local props = binding.props
		if props.Type == Enum.InputBindingType.Scriptable then
			return if binding.fired == nil then NEUTRAL[kind] else binding.fired
		end
		local main = binding.amounts[props.KeyCode]
		if kind == Kind.Bool then
			local pressure = math.max(amount(binding, "KeyCode"), binding.amounts.button or 0)
			binding.isOn = if binding.isOn
				then pressure > props.ReleasedThreshold
				else pressure > 0 and pressure >= props.PressedThreshold
			return binding.isOn
		elseif kind == Kind.Direction1D then
			return ((if type(main) == "number" then main else 0) + composite(binding).y) * props.Scale
		elseif kind == Kind.ViewportPosition then
			return if type(main) == "vector" then Vector2.new(main.x, main.y) else Vector2.zero
		end
		local value = composite(binding)
		if type(main) == "vector" then
			local isStick = props.KeyCode == KeyCode.Thumbstick1 or props.KeyCode == KeyCode.Thumbstick2
			value += if isStick then shapeStick(props, main) else main
		end
		value *= props.Scale
		if kind == Kind.Direction2D then
			return Vector2.new(value.x, value.y) * props.Vector2Scale
		end
		return value * props.Vector3Scale
	end

	local function strengthOf(value: any): number
		if type(value) == "number" then
			return math.abs(value)
		elseif type(value) == "vector" then
			return vector.magnitude(value)
		elseif type(value) == "boolean" then
			return if value then 1 else 0
		end
		return value.Magnitude
	end

	-- ------------------------------------------------------------ actions

	local function setState(action, state)
		local kind = action.props.Type
		local before = action.state
		action.state = state
		if before == nil then
			before = NEUTRAL[kind]
		end
		if before == state then
			return
		end
		if kind == Kind.Bool then
			engine.fire(action.instance, if state then "Pressed" else "Released")
		end
		engine.fire(action.instance, "StateChanged", state)
	end

	local function refresh(action)
		local kind = action.props.Type
		local state = NEUTRAL[kind]
		if isActive(action) then
			for _, child in action.children do
				if child.className == "InputBinding" then
					local value = valueOf(child, kind)
					if strengthOf(value) > strengthOf(state) then
						state = value
					end
				end
			end
		end
		setState(action, state)
	end

	local function forget(binding)
		binding.amounts = {}
		binding.fired = nil
		binding.isOn = false
	end

	-- Something about the instance or what lies above it changed: whatever was held there is let go.
	local function reset(node)
		if node.className == "InputBinding" then
			forget(node)
		elseif node.className == "InputAction" then
			for _, child in node.children do
				if child.className == "InputBinding" then
					forget(child)
				end
			end
			refresh(node)
		else
			for _, child in node.children do
				reset(child)
			end
		end
	end

	-- ------------------------------------------------------------ handing out input

	local function mentions(binding, code): boolean
		if code == "button" then
			return true
		end
		for _, property in CODES do
			if binding.props[property] == code then
				return true
			end
		end
		return false
	end

	local function hasModifiers(peer, binding): boolean
		local props = binding.props
		local state = Devices.of(peer)
		for _, code in { props.PrimaryModifier, props.SecondaryModifier } do
			local button = state.gamepads[Enum.UserInputType.Gamepad1]
			local isHeld = state.keys[code] ~= nil
				or (button and button[code] and button[code].UserInputState ~= Enum.UserInputState.End)
			if code ~= KeyCode.None and not isHeld then
				return false
			end
		end
		local uiModifier = props.UIModifier
		if uiModifier then
			local held = rawOf(uiModifier).pressedBy
			return held ~= nil and next(held) ~= nil
		end
		return true
	end

	local function isNothing(value: any): boolean
		return value == 0 or value == vector.zero
	end

	-- Everything that listens to a code, by priority. A context with Sink takes it away from those below.
	local function deliver(peer, code, value: any, isBlocked: boolean?)
		local listening = {}
		for index, binding in bindings[peer] or {} do
			local action = actionOf(binding)
			if action and mentions(binding, code) and isActive(action) then
				local context = contextOf(action)
				table.insert(listening, {
					binding = binding,
					action = action,
					priority = if context then context.props.Priority else DEFAULT_PRIORITY,
					sinks = context ~= nil and context.props.Sink,
					index = index,
				})
			end
		end
		table.sort(listening, function(a, b)
			return a.priority > b.priority or (a.priority == b.priority and a.index < b.index)
		end)
		local floor = -math.huge
		for _, entry in listening do
			local amounts = entry.binding.amounts
			local isGoingOn = amounts[code] ~= nil and not isNothing(amounts[code])
			local isAllowed = not isBlocked and entry.priority >= floor and hasModifiers(peer, entry.binding)
			-- What was let in is also let out, whoever would get it now.
			if isGoingOn or (isAllowed and not isNothing(value)) then
				amounts[code] = value
				refresh(entry.action)
			end
			if entry.sinks then
				floor = math.max(floor, entry.priority)
			end
		end
	end

	-- A key or button with a pressure from 0 to 1. `processed`: the interface took it.
	function Bindings.key(peer, code, pressure: number, processed: boolean)
		if not bindings[peer] then
			return
		end
		deliver(peer, code, pressure, processed)
		if pressure == 0 then
			for _, binding in bindings[peer] do
				local props = binding.props
				if props.PrimaryModifier == code or props.SecondaryModifier == code then
					forget(binding)
					local action = actionOf(binding)
					if action then
						refresh(action)
					end
				end
			end
		end
	end

	function Bindings.stick(peer, code, x: number, y: number, processed: boolean)
		if bindings[peer] then
			deliver(peer, code, vector.create(x, y, 0), processed)
			for _, side in { { "Up", y }, { "Down", -y }, { "Left", -x }, { "Right", x } } do
				deliver(peer, KeyCode[code.Name .. side[1]], math.max(side[2], 0), processed)
			end
		end
	end

	-- Where the mouse or the first finger is.
	function Bindings.position(peer, code, x: number, y: number)
		if bindings[peer] then
			deliver(peer, code, vector.create(x, y, 0))
		end
	end

	table.insert(Pointer.buttonListeners, function(peer, button, isDown)
		for _, binding in bindings[peer] or {} do
			local action = actionOf(binding)
			if action and binding.props.UIButton == button.instance and isActive(action) then
				binding.amounts.button = if isDown and hasModifiers(peer, binding) then 1 else 0
				refresh(action)
			end
		end
	end)

	-- Movement since the last frame as a speed. `moving` remembers what still has to fall back to 0.
	engine.onPhase("Input", function(peer, dt)
		if not bindings[peer] or dt <= 0 then
			return
		end
		local state = Devices.of(peer)
		state.moving = state.moving or {}
		for _, code in SPEEDS do
			local value = state.frame[code]
			local isStill = isNothing(value)
			if not isStill or state.moving[code] then
				state.moving[code] = not isStill
				deliver(peer, code, value / dt)
			end
		end
	end)

	-- ------------------------------------------------------------ instances

	engine.onCreate("InputBinding", function(peer, self)
		local binding = rawOf(self)
		forget(binding)
		if not peer.isServer then
			bindings[peer] = bindings[peer] or {}
			table.insert(bindings[peer], binding)
		end
	end)
	engine.onDestroy("InputBinding", function(peer, self)
		local list = bindings[peer]
		local index = if list then table.find(list, rawOf(self)) else nil
		if index then
			table.remove(list, index)
		end
	end)

	local function preferredBinding(peer, action)
		local wanted = Devices.setting(peer, "PreferredInput")
		for _, child in action.children do
			if child.className == "InputBinding" then
				local props = child.props
				local device = if props.UIButton then PreferredInput.Touch else nil
				for _, property in CODES do
					local code = props[property]
					if string.sub(code.Name, 1, 5) == "Touch" then
						device = PreferredInput.Touch
					elseif
						code.Value >= KeyCode.ButtonX.Value
						and code.Value <= KeyCode.Thumbstick2Right.Value
					then
						device = PreferredInput.Gamepad
					elseif code ~= KeyCode.None then
						device = PreferredInput.KeyboardAndMouse
					end
				end
				if device == wanted then
					return child.instance
				end
			end
		end
		return nil
	end

	local function refreshPreferred(peer, action)
		if not peer.isServer then
			setInternal(action.instance, "PreferredBinding", preferredBinding(peer, action))
		end
	end

	engine.onChanged("InputBinding", function(peer, self, property)
		local binding = rawOf(self)
		if property == "Parent" and binding.lastParent then
			refresh(binding.lastParent)
			refreshPreferred(peer, binding.lastParent)
		end
		if property ~= "Name" then
			forget(binding)
		end
		local action = actionOf(binding)
		binding.lastParent = action
		if action then
			refresh(action)
			refreshPreferred(peer, action)
		end
	end)
	engine.onChanged("InputAction", function(peer, self, property)
		local action = rawOf(self)
		if property == "Type" then
			action.state = nil
		end
		if property == "Enabled" or property == "Type" or property == "Parent" then
			reset(action)
			refreshPreferred(peer, action)
		end
	end)
	engine.onChanged("InputContext", function(_, self, property)
		if property == "Enabled" or property == "Parent" then
			reset(rawOf(self))
		end
	end)
	engine.onChanged("UserInputService", function(peer, _, property)
		if property == "PreferredInput" and not peer.isServer then
			for _, binding in bindings[peer] or {} do
				local action = actionOf(binding)
				if action then
					refreshPreferred(peer, action)
				end
			end
		end
	end)

	local function checkState(action, state)
		local expected = TYPE_NAMES[action.props.Type]
		if typeof(state) ~= expected then
			engine.fail(
				`Fire expects a {expected} for an action of type {action.props.Type.Name}, got {typeof(state)}`
			)
		end
	end

	engine.methods("InputAction", {
		GetState = function(_, self)
			local action = rawOf(self)
			return if action.state == nil then NEUTRAL[action.props.Type] else action.state
		end,
		Fire = function(_, self, state)
			local action = rawOf(self)
			checkState(action, state)
			setState(action, state)
		end,
	})
	engine.methods("InputBinding", {
		Fire = function(_, self, state)
			local binding = rawOf(self)
			if binding.props.Type ~= Enum.InputBindingType.Scriptable then
				engine.fail("InputBinding:Fire() can only be called when Type is Scriptable")
			end
			local action = actionOf(binding)
			if action then
				checkState(action, state)
				if isActive(action) then
					binding.fired = state
					refresh(action)
				end
			end
		end,
	})

	return Bindings
end
