--!strict
--[[
	Recognises what fingers do together: TouchTap, TouchLongPress, TouchPan, TouchDrag, TouchSwipe, TouchPinch and
	TouchRotate, on UserInputService and on the elements under the first finger. Positions count like
	InputObject.Position.
]]

return function(engine, Elements, Devices)
	local Enum = engine.Enum
	local Vector2 = engine.datatypes.Vector2
	local SwipeDirection, UserInputState = Enum.SwipeDirection, Enum.UserInputState
	local Gestures = {}

	local TAP_TIME = 0.5 -- seconds; longer is a long press
	local SLIP = 8 -- pixels a finger may move during a tap
	local SLIP_ANGLE = 5 -- degrees before two fingers rotate something
	local SWIPE_TIME, SWIPE_DISTANCE = 0.5, 50

	local EVENTS = { "TouchTap", "TouchLongPress", "TouchPan", "TouchSwipe", "TouchPinch", "TouchRotate" }

	local gestures: { [any]: any } = {}
	engine.onPeerRemoved(function(peer)
		gestures[peer] = nil
	end)

	-- ------------------------------------------------------------ telling scripts

	local function listens(node): boolean
		for _, event in EVENTS do
			if node.events and node.events[event] then
				return true
			end
		end
		for _, child in node.children do
			if listens(child) then
				return true
			end
		end
		return false
	end

	local function positions(peer, gesture)
		local list = {}
		for index, finger in gesture.fingers do
			local position = Devices.toPosition(peer, finger.x, finger.y)
			list[index] = Vector2.new(position.x, position.y)
		end
		return list
	end

	-- As documented, gameProcessed is only true for gestures when an element of that ScreenGui listens to some gesture.
	local function report(peer, gesture, event: string, ...)
		local processed = gesture.sunk
		if processed and event ~= "TouchTap" then
			processed = listens(Elements.layerOf(gesture.nodes[#gesture.nodes]))
		end
		for _, node in gesture.nodes do
			if not node.destroyed then
				engine.fire(node.instance, event, ...)
			end
		end
		local arguments = table.pack(...)
		arguments[arguments.n + 1] = processed
		engine.fire(engine.service(peer, "UserInputService"), event, unpack(arguments, 1, arguments.n + 1))
	end

	-- ------------------------------------------------------------ measuring

	local function measure(fingers)
		local center = Vector2.zero
		for _, finger in fingers do
			center += Vector2.new(finger.x, finger.y) / #fingers
		end
		local first, second = fingers[1], fingers[2]
		if not second then
			return { center = center, spread = 0, angle = 0 }
		end
		local x, y = second.x - first.x, second.y - first.y
		return { center = center, spread = math.sqrt(x * x + y * y), angle = math.deg(math.atan2(y, x)) }
	end

	-- From here on movement is measured from where the fingers are now.
	local function rebase(gesture)
		gesture.base = measure(gesture.fingers)
		gesture.spread = gesture.base.spread
	end

	local function directionOf(move)
		if math.abs(move.X) > math.abs(move.Y) then
			return if move.X > 0 then SwipeDirection.Right else SwipeDirection.Left
		end
		return if move.Y > 0 then SwipeDirection.Down else SwipeDirection.Up
	end

	-- One of the lasting gestures has a new value. It begins once `isEnough` is true.
	local function follow(peer, gesture, event: string, value, isEnough: boolean)
		local running = gesture.running[event]
		if not running and not isEnough then
			return
		end
		local now = engine.session.now
		local since = math.max(now - (if running then running.time else gesture.startedAt), 1 / 60)
		local last = if running then running.value elseif event == "TouchPinch" then 1 else value * 0
		local velocity = (value - last) / since
		gesture.running[event] = { value = value, time = now }
		gesture.moved = true
		local state = if running then UserInputState.Change else UserInputState.Begin
		report(peer, gesture, event, positions(peer, gesture), value, velocity, state)
	end

	-- The number of fingers changes: what is going on ends, and may begin again with the new number.
	local function finish(peer, gesture)
		for event, running in gesture.running do
			report(
				peer,
				gesture,
				event,
				positions(peer, gesture),
				running.value,
				running.value * 0,
				UserInputState.End
			)
		end
		gesture.running = {}
	end

	-- ------------------------------------------------------------ fingers

	-- `processed`: whether the interface kept the finger that just came down.
	function Gestures.down(peer, press, processed: boolean)
		local gesture = gestures[peer]
		if not gesture then
			gesture = {
				fingers = {},
				count = 0, -- most fingers that were down at once
				nodes = press.nodes,
				sunk = processed and #press.nodes > 0,
				startedAt = engine.session.now,
				running = {},
				moved = false,
				origin = Vector2.new(press.x, press.y),
			}
			gestures[peer] = gesture
		end
		finish(peer, gesture)
		table.insert(gesture.fingers, press)
		gesture.count = math.max(gesture.count, #gesture.fingers)
		rebase(gesture)
	end

	function Gestures.firstFinger(peer)
		local gesture = gestures[peer]
		return if gesture then gesture.fingers[1] else nil
	end

	-- One of the fingers moved. Returns by how many pixels two of them came apart.
	function Gestures.move(peer): number
		local gesture = gestures[peer]
		if not gesture then
			return 0
		end
		local base, now = gesture.base, measure(gesture.fingers)
		local slid = now.center - base.center
		local spreadBy = now.spread - gesture.spread
		gesture.spread = now.spread
		if gesture.longPressed then
			report(peer, gesture, "TouchLongPress", positions(peer, gesture), UserInputState.Change)
			return spreadBy
		end
		if not gesture.moved and #gesture.fingers == 1 and slid.Magnitude > SLIP then
			engine.fire(
				engine.service(peer, "UserInputService"),
				"TouchDrag",
				directionOf(slid),
				1,
				gesture.sunk and listens(Elements.layerOf(gesture.nodes[#gesture.nodes]))
			)
		end
		follow(peer, gesture, "TouchPan", slid, slid.Magnitude > SLIP)
		if #gesture.fingers >= 2 then
			local scale = now.spread / math.max(base.spread, 1)
			follow(peer, gesture, "TouchPinch", scale, math.abs(now.spread - base.spread) > SLIP)
			local turned = (now.angle - base.angle + 180) % 360 - 180
			follow(peer, gesture, "TouchRotate", turned, math.abs(turned) > SLIP_ANGLE)
		end
		return spreadBy
	end

	-- Called while the finger still counts as down.
	function Gestures.up(peer, press)
		local gesture = gestures[peer]
		local index = gesture and table.find(gesture.fingers, press)
		if not index then
			return
		end
		local duration = engine.session.now - gesture.startedAt
		local points = positions(peer, gesture)
		finish(peer, gesture)
		if #gesture.fingers == gesture.count then
			gesture.points = points -- where all fingers were, for a tap with several
		end
		table.remove(gesture.fingers, index)
		if gesture.fingers[1] then
			rebase(gesture)
			return
		end
		gestures[peer] = nil
		local slid = Vector2.new(press.x, press.y) - gesture.origin
		if gesture.longPressed then
			report(peer, gesture, "TouchLongPress", points, UserInputState.End)
		elseif not gesture.moved and duration < TAP_TIME then
			report(peer, gesture, "TouchTap", gesture.points)
			if not gesture.sunk then
				engine.fire(
					engine.service(peer, "UserInputService"),
					"TouchTapInWorld",
					gesture.points[1],
					false
				)
			end
		elseif gesture.moved and duration < SWIPE_TIME and slid.Magnitude > SWIPE_DISTANCE then
			report(peer, gesture, "TouchSwipe", directionOf(slid), gesture.count)
		end
	end

	-- Fingers that rest long enough.
	engine.onPhase("Input", function(peer)
		local gesture = gestures[peer]
		if gesture and not gesture.moved and not gesture.longPressed then
			if engine.session.now - gesture.startedAt >= TAP_TIME then
				gesture.longPressed = true
				report(peer, gesture, "TouchLongPress", positions(peer, gesture), UserInputState.Begin)
			end
		end
	end)

	return Gestures
end
