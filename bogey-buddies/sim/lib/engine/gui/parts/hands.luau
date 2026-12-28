--!strict
--[[
	Hands and eyes of a virtual player: client:tap(), client:drag(), client:findText(), client:texts(), client:dumpGui().
	tap() is strict on purpose. What a real player could not see or reach raises an error that says why.
]]

return function(engine, Screens, Elements, Devices, Pointer, Checks)
	local Kit = engine.include("gui/lib/kit.luau")
	local Layout, Paint = Kit.Layout, Kit.Paint
	local KeyCode = engine.Enum.KeyCode
	local rawOf = engine.raw

	local GRID = 5 -- when the middle of an element is covered, a player taps another part of it: GRID x GRID points
	local FINGER = "tap"
	local TRIES = { 0.5 }
	for step = 1, GRID do
		table.insert(TRIES, (step - 0.5) / GRID)
	end

	-- ------------------------------------------------------------ where things are

	-- Position in a layer to viewport position. A SurfaceGui lies in perspective: start from its corners and correct.
	local function toViewport(peer, layer, x: number, y: number): (number, number)
		local projection = layer.projection
		if not projection.unproject then
			local insetX, insetY = Screens.inset(peer)
			return x + insetX, y + insetY
		end
		local topLeft, topRight, bottomRight, bottomLeft = table.unpack(projection.corners)
		local u, v = x / projection.width, y / projection.height
		local atX, atY = 0, 0
		for _ = 1, 12 do
			local function blend(axis: number): number
				local top = topLeft[axis] + (topRight[axis] - topLeft[axis]) * u
				local bottom = bottomLeft[axis] + (bottomRight[axis] - bottomLeft[axis]) * u
				return top + (bottom - top) * v
			end
			atX, atY = blend(1), blend(2)
			local isX, isY = projection.unproject(atX, atY)
			if not isX then
				break
			end
			u += (x - isX) / projection.width
			v += (y - isY) / projection.height
		end
		return atX, atY
	end

	local function shownLayer(peer, node)
		local own = Elements.layerOf(node)
		for _, layer in Elements.layers(peer) do
			if layer.node == own then
				return layer
			end
		end
		return nil
	end

	local function nodeOf(target)
		if not engine.isA(target, "GuiObject") then
			error(`rosim: expected an element of the interface or a text, got {typeof(target)}`, 4)
		end
		return rawOf(target)
	end

	-- ------------------------------------------------------------ reading

	-- Whether something solid lies over the middle of a text.
	local function isBuried(peer, layer, node, x: number, y: number): boolean
		local viewX, viewY = toViewport(peer, layer, x, y)
		for _, other in Elements.at(peer, viewX, viewY) do
			if other == node then
				return false
			elseif Checks.isOpaque(other) and not other.instance:IsDescendantOf(node.instance) then
				return true
			end
		end
		return false
	end

	-- Every text that can be read right now: { text, object, x, y }, the layer in front first.
	local function readable(peer)
		local found = {}
		local layers = Elements.layers(peer)
		local function visit(layer, entries)
			for _, entry in entries do
				local node = entry.node
				if Layout.TEXT_OBJECTS[node.className] and node.box and node.props.TextTransparency < 1 then
					local content = Layout.textOf(node).prepared.content
					local left, top, right, bottom = Elements.visiblePart(node)
					if content ~= "" and left then
						local x, y = (left + right) / 2, (top + bottom) / 2
						if not isBuried(peer, layer, node, x, y) then
							table.insert(found, { text = content, object = node.instance, x = x, y = y })
						end
					end
				end
				if entry.children and node.props.GroupTransparency < 1 then
					visit(layer, entry.children)
				end
			end
		end
		for index = #layers, 1, -1 do
			visit(layers[index], layers[index].entries)
		end
		return found
	end

	-- The first readable text object that contains this text, or nil. A text that matches exactly is preferred.
	local function findText(peer, text: string)
		local first = nil
		for _, entry in readable(peer) do
			if entry.text == text then
				return entry.object
			elseif not first and string.find(entry.text, text, 1, true) then
				first = entry.object
			end
		end
		return first
	end

	local function texts(peer): { string }
		local list = {}
		for index, entry in readable(peer) do
			list[index] = entry.text
		end
		return list
	end

	-- ------------------------------------------------------------ tapping

	-- The button that a tap on this point of a text presses, or nil and what is in the way.
	local function buttonBehind(peer, node, x: number, y: number): (any, string?)
		local isSeen = false
		for _, other in Elements.at(peer, x, y) do
			isSeen = isSeen or other == node
			if Checks.isTappable(other) then
				return other, nil
			elseif not isSeen and Checks.isOpaque(other) then
				return nil, `{Elements.path(other)} covers it`
			elseif Pointer.isSink(other, true) then
				return nil, `{Elements.path(other)} takes the tap and is no button`
			end
		end
		return nil, "there is no button behind it"
	end

	-- Viewport position where a player would tap an element.
	local function reach(peer, node): (number, number)
		local path = Elements.path(node)
		local hidden = Elements.hiddenBecause(node)
		if hidden then
			error(`rosim: cannot tap {path}: {hidden}`, 4)
		end
		local left, top, right, bottom = Elements.visiblePart(node)
		local layer = shownLayer(peer, node)
		if not left or not layer then
			error(
				`rosim: cannot tap {path}: it is outside the screen or its parent cuts it off (see client:scrollTo)`,
				4
			)
		end
		if peer.options.input ~= "Touch" and peer.options.input ~= "Gamepad" and Devices.isLocked(peer) then
			error(`rosim: cannot click {path}: MouseBehavior keeps the mouse locked`, 4)
		end
		local isButton = Checks.isTappable(node)
		if not isButton and (Pointer.BUTTONS[node.className] or node.className == "TextBox") then
			error(`rosim: cannot tap {path}: it is not Active or not Interactable`, 4)
		end
		local width, height = Screens.size(peer)
		local obstacle = "it is outside the screen"
		for _, down in TRIES do
			for _, across in TRIES do
				local x, y =
					toViewport(peer, layer, left + (right - left) * across, top + (bottom - top) * down)
				if x < 0 or y < 0 or x >= width or y >= height then
					continue
				end
				if isButton then
					local blocker = Checks.blockerAt(peer, node, x, y)
					if not blocker and table.find(Elements.at(peer, x, y), node) then
						return x, y
					end
					obstacle = if blocker then `{Elements.path(blocker)} covers it` else obstacle
				else
					local button, reason = buttonBehind(peer, node, x, y)
					if button then
						return x, y
					end
					obstacle = reason or obstacle
				end
			end
		end
		error(`rosim: cannot tap {path}: {obstacle}`, 4)
	end

	local function tapAt(peer, x: number, y: number)
		if peer.options.input == "Touch" then
			peer:touchStart(FINGER, x, y)
			peer:touchEnd(FINGER)
		else
			peer:mouseMove(x, y)
			peer:mouseDown()
			peer:mouseUp()
		end
	end

	-- `target`: an element, or a text on the screen. With a gamepad the element gets selected and A is pressed.
	local function tap(peer, target: any)
		if type(target) == "string" then
			local found = findText(peer, target)
			if not found then
				local all = table.concat(texts(peer), " | ")
				error(
					`rosim: cannot tap "{target}": no such text on the screen of {peer.name}. There is: {all}`,
					2
				)
			end
			target = found
		end
		local node = nodeOf(target)
		local x, y = reach(peer, node)
		if peer.options.input == "Gamepad" then
			local button = if Checks.isTappable(node) then node else (buttonBehind(peer, node, x, y))
			if not button.instance.Selectable then
				error(`rosim: {Elements.path(button)} is not Selectable, a gamepad cannot get there`, 2)
			end
			engine.service(peer, "GuiService").SelectedObject = button.instance
			peer:gamepad(KeyCode.ButtonA)
		else
			tapAt(peer, x, y)
		end
	end

	-- Presses, moves for `seconds` of virtual time (default 0.25) and lets go. The session runs meanwhile.
	local function drag(peer, fromX: number, fromY: number, toX: number, toY: number, seconds: number?)
		local isTouch = peer.options.input == "Touch"
		if isTouch then
			peer:touchStart(FINGER, fromX, fromY)
		else
			peer:mouseMove(fromX, fromY)
			peer:mouseDown()
		end
		local frame = 1 / (peer.options.fps or 60)
		local steps = math.max(1, math.round((seconds or 0.25) / frame))
		for step = 1, steps do
			engine.session:run(frame)
			local x, y = fromX + (toX - fromX) * step / steps, fromY + (toY - fromY) * step / steps
			if isTouch then
				peer:touchMove(FINGER, x, y)
			else
				peer:mouseMove(x, y)
			end
		end
		if isTouch then
			peer:touchEnd(FINGER)
		else
			peer:mouseUp()
		end
	end

	-- Scrolls every ScrollingFrame around an element until the element is in view, as far as a player could.
	local function scrollTo(peer, target)
		local node = nodeOf(target)
		local ancestor = node.parent
		while ancestor and not Layout.LAYER_COLLECTORS[ancestor.className] do
			if ancestor.className == "ScrollingFrame" then
				local box, frame = Elements.boxOf(node), ancestor.box
				if box and frame then
					local extent = frame.scroll
					local function offset(from: number, size: number, start: number, window: number): number
						if from < start then
							return from - start
						end
						return math.max(0, from + size - start - window)
					end
					Pointer.scroll(
						ancestor,
						offset(box.x, box.width, extent.windowX, extent.windowWidth),
						offset(box.y, box.height, extent.windowY, extent.windowHeight)
					)
				end
			end
			ancestor = ancestor.parent
		end
	end

	-- ------------------------------------------------------------ screenshots

	-- What tools/render/gui.mjs draws. Write it to a file with host.jsonEncode.
	local function dumpGui(peer)
		local width, height = Screens.size(peer)
		local insetX, insetY = Screens.inset(peer)
		local layers = {}
		Paint.viewport = engine.describeViewport
		for index, layer in Elements.layers(peer) do
			local projection = layer.projection
			local described: any = { name = layer.node.name }
			if projection.unproject then
				described.surface =
					{ width = projection.width, height = projection.height, points = projection.corners }
				described.items = Paint.describe(layer.entries, 0, 0)
			else
				described.items = Paint.describe(layer.entries, insetX, insetY)
			end
			layers[index] = described
		end
		return {
			viewport = { width = width, height = height },
			topbar = Screens.topBar(peer),
			layers = layers,
		}
	end

	engine.clientMethods({
		tap = tap,
		tapAt = tapAt,
		drag = drag,
		scrollTo = scrollTo,
		findText = findText,
		texts = texts,
		dumpGui = dumpGui,
	})
end
