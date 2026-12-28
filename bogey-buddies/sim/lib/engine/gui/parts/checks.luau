--!strict
--[[
	client:checkLayout(): looks at everything the player can see right now and lists what is wrong with it. It judges
	what is on the screen, so a menu has to be open to be checked.

	Things a designer does on purpose are left out: elements parked entirely outside, backdrops wider than the screen,
	what a modal backdrop or an opaque window of another ScreenGui covers completely, text cut by TextTruncate.
]]

return function(engine, Screens, Elements, Pointer)
	local Kit = engine.include("gui/lib/kit.luau")
	local Layout, Paint = Kit.Layout, Kit.Paint
	local Enum = engine.Enum
	local rawOf = engine.raw
	local Checks = {}

	local SMALLEST_TARGET = 44 -- pixels a finger needs
	local SMALLEST_TEXT = 9 -- pixels; below that nobody can read it
	local OPAQUE = 0.5 -- BackgroundTransparency up to which a background hides what is behind it
	local GRID = 5 -- a tappable element is probed at GRID x GRID points

	type Node = any
	type Rect = { left: number, top: number, right: number, bottom: number }

	-- ------------------------------------------------------------ rectangles

	local function intersect(a: Rect, b: Rect): Rect
		return {
			left = math.max(a.left, b.left),
			top = math.max(a.top, b.top),
			right = math.min(a.right, b.right),
			bottom = math.min(a.bottom, b.bottom),
		}
	end

	local function isEmpty(rect: Rect): boolean
		return rect.right - rect.left < 1 or rect.bottom - rect.top < 1
	end

	-- The upright rectangle around a box, which may be rotated.
	local function around(x: number, y: number, width: number, height: number, rotation: number): Rect
		local angle = math.rad(rotation)
		local halfWidth = (math.abs(width * math.cos(angle)) + math.abs(height * math.sin(angle))) / 2
		local halfHeight = (math.abs(width * math.sin(angle)) + math.abs(height * math.cos(angle))) / 2
		local centerX, centerY = x + width / 2, y + height / 2
		return {
			left = centerX - halfWidth,
			top = centerY - halfHeight,
			right = centerX + halfWidth,
			bottom = centerY + halfHeight,
		}
	end

	local function rectOf(node: Node): Rect
		local box = node.box
		return around(box.x, box.y, box.width, box.height, box.rotation)
	end

	local function areaOf(peer, insets): Rect
		local x, y, width, height = Screens.area(peer, insets)
		return { left = x, top = y, right = x + width, bottom = y + height }
	end

	local function size(rect: Rect): string
		return `{math.round(rect.right - rect.left)} x {math.round(rect.bottom - rect.top)}`
	end

	-- ------------------------------------------------------------ what kind of element it is

	local function hasText(node: Node): boolean
		return Layout.TEXT_OBJECTS[node.className]
			and node.props.TextTransparency < 1
			and Layout.textOf(node).prepared.content ~= ""
	end

	-- Whether a finger is meant to hit it.
	function Checks.isTappable(node: Node): boolean
		local props = node.props
		if node.className == "TextBox" then
			return props.TextEditable and props.Interactable
		end
		return Pointer.BUTTONS[node.className] == true and props.Active and props.Interactable
	end

	local function hasStroke(node: Node): boolean
		for _, child in node.children do
			if child.className == "UIStroke" and child.props.Enabled and child.props.Transparency < 1 then
				return true
			end
		end
		return false
	end

	local function isPainted(node: Node): boolean
		local props = node.props
		return props.BackgroundTransparency < 1
			or hasText(node)
			or ((props.Image or "") ~= "" and props.ImageTransparency < 1)
			or node.className == "ViewportFrame"
			or hasStroke(node)
	end

	-- Whether it hides what is behind it.
	function Checks.isOpaque(node: Node): boolean
		return node.props.BackgroundTransparency <= OPAQUE
	end

	local function covers(node: Node, screen: Rect): boolean
		local rect = rectOf(node)
		return rect.left <= screen.left + 1
			and rect.top <= screen.top + 1
			and rect.right >= screen.right - 1
			and rect.bottom >= screen.bottom - 1
	end

	-- ------------------------------------------------------------ collecting

	-- Everything that is drawn, back to front. What a faded out CanvasGroup holds is not.
	local function flatten(entries, into: { Node }): { Node }
		for _, entry in entries do
			table.insert(into, entry.node)
			if entry.children and entry.node.props.GroupTransparency < 1 then
				flatten(entry.children, into)
			end
		end
		return into
	end

	-- The parents that cut off an element: the rectangle they leave, and the smallest of them. ScrollingFrames are asked
	-- for separately, because what they hide can be scrolled into view.
	local function clipOf(node: Node): (Rect, Node?, boolean)
		local rect = { left = -math.huge, top = -math.huge, right = math.huge, bottom = math.huge }
		local clipper, isScrolling = nil, false
		local ancestor = node.parent
		while ancestor and not Layout.LAYER_COLLECTORS[ancestor.className] do
			if ancestor.box and ancestor.props.ClipsDescendants and ancestor.box.rotation == 0 then
				rect = intersect(rect, rectOf(ancestor))
				clipper = clipper or ancestor
				isScrolling = isScrolling or ancestor.className == "ScrollingFrame"
			end
			ancestor = ancestor.parent
		end
		return rect, clipper, isScrolling
	end

	-- ------------------------------------------------------------ the checks
	-- Each one gets `look`: { peer, screen, safe, nodes (of one ScreenGui, back to front), add(kind, node, message) }.

	local function shorten(text: string): string
		text = string.gsub(text, "%s+", " ")
		return if #text > 40 then string.sub(text, 1, 37) .. "..." else text
	end

	local function checkText(look, node: Node)
		local text = Layout.textOf(node)
		local props, box = node.props, node.box
		local content = `"{shorten(text.prepared.content)}"`
		if text.prepared.problem then
			look.add("markup", node, `the rich text of {content} is broken: {text.prepared.problem}`)
		end
		for _, family in text.prepared.unknownFonts do
			look.add("font", node, `the font "{family}" is unknown, the platform would show its default font`)
		end
		if props.TextTruncate == Enum.TextTruncate.None and not text.fits then
			local room = `{math.round(box.contentWidth)} x {math.round(box.contentHeight)}`
			look.add("text", node, `{content} needs {text.width} x {text.height} px and has {room}`)
		elseif text.splitWord and props.TextTruncate == Enum.TextTruncate.None then
			look.add("text", node, `a word of {content} is longer than its line and is cut in two`)
		end
		if text.size < SMALLEST_TEXT then
			look.add("tiny", node, `{content} is only {math.round(text.size * 10) / 10} px high`)
		end
	end

	local function checkEdges(look, node: Node, rect: Rect)
		local clip, clipper, isScrolling = clipOf(node)
		local left = intersect(rect, clip)
		local isImportant = hasText(node) or Checks.isTappable(node)
		if isEmpty(left) or isScrolling then
			return
		end
		if isImportant and clipper then
			local lost = math.max(
				left.left - rect.left,
				left.top - rect.top,
				rect.right - left.right,
				rect.bottom - left.bottom
			)
			if lost > 1 then
				look.add("clipped", node, `{Elements.path(clipper)} cuts off {math.round(lost)} px of it`)
				return
			end
		end
		local function beyond(screen: Rect): number
			local across = left.left <= screen.left and left.right >= screen.right
			local down = left.top <= screen.top and left.bottom >= screen.bottom
			return math.max(
				if across then 0 else math.max(screen.left - left.left, left.right - screen.right),
				if down then 0 else math.max(screen.top - left.top, left.bottom - screen.bottom)
			)
		end
		if isEmpty(intersect(left, look.screen)) then
			return -- parked outside
		end
		if beyond(look.screen) > 1 then
			look.add("offscreen", node, `{math.round(beyond(look.screen))} px of it are outside the screen`)
		elseif isImportant and beyond(look.safe) > 1 then
			look.add(
				"offscreen",
				node,
				`{math.round(beyond(look.safe))} px of it are behind the cutout of the screen`
			)
		end
	end

	local function checkTopBar(look, node: Node, rect: Rect)
		for _, taken in look.taken do
			if not isEmpty(intersect(rect, taken)) then
				look.add("topbar", node, "the platform's own buttons in the top bar lie over it")
				return
			end
		end
	end

	-- What keeps a tap at this point from an element, or nil if nothing does.
	function Checks.blockerAt(peer, node: Node, x: number, y: number): Node?
		for _, other in Elements.at(peer, x, y) do
			if other == node then
				return nil
			elseif Pointer.isSink(other, true) then
				return other
			elseif Checks.isOpaque(other) and not other.instance:IsDescendantOf(node.instance) then
				return other
			end
		end
		return nil
	end

	local function checkTarget(look, node: Node)
		local box = node.box
		if math.min(box.width, box.height) < SMALLEST_TARGET - 0.5 then
			local actual = `{math.round(box.width)} x {math.round(box.height)}`
			look.add("small", node, `is {actual} px, a finger needs {SMALLEST_TARGET} x {SMALLEST_TARGET}`)
		end
		local left, top, right, bottom = Elements.visiblePart(node)
		if not left then
			return
		end
		local insetX, insetY = Screens.inset(look.peer)
		local blocked, worst, worstCount = 0, nil, 0
		local counts: { [Node]: number } = {}
		for row = 1, GRID do
			for column = 1, GRID do
				local x = left + (right - left) * (column - 0.5) / GRID
				local y = top + (bottom - top) * (row - 0.5) / GRID
				local blocker = Checks.blockerAt(look.peer, node, x + insetX, y + insetY)
				if blocker then
					blocked += 1
					counts[blocker] = (counts[blocker] or 0) + 1
					if counts[blocker] > worstCount then
						worst, worstCount = blocker, counts[blocker]
					end
				end
			end
		end
		if not worst or covers(worst, look.screen) then
			return
		end
		local isOtherWindow = Elements.layerOf(worst) ~= Elements.layerOf(node) and Checks.isOpaque(worst)
		if not (isOtherWindow and blocked == GRID * GRID) then
			local share = math.round(blocked / (GRID * GRID) * 100)
			look.add("covered", node, `{Elements.path(worst)} covers {share} % of it`)
		end
	end

	-- What lies beyond the canvas can never be scrolled into view.
	local function checkCanvas(look, node: Node)
		local extent = node.box.scroll
		local right = extent.windowX - extent.offsetX + extent.canvasWidth
		local bottom = extent.windowY - extent.offsetY + extent.canvasHeight
		local lost, loser = 1, nil
		local function visit(parent: Node)
			for _, child in parent.children do
				if child.box and child.props.Visible then
					local rect = rectOf(child)
					local over = math.max(rect.right - right, rect.bottom - bottom)
					if over > lost and isPainted(child) then
						lost, loser = over, child
					end
				end
			end
		end
		visit(node)
		if loser then
			local message =
				`{Elements.path(loser)} ends {math.round(lost)} px beyond its canvas and cannot be reached`
			look.add("scroll", node, message)
		end
	end

	-- ------------------------------------------------------------ texts on top of each other

	local function textRect(node: Node): Rect
		local x, y, width, height = Paint.textArea(node)
		local box = node.box
		local rect = { left = x, top = y, right = x + width, bottom = y + height }
		if box.rotation ~= 0 then
			rect = rectOf(node)
		end
		local clip =
			{ left = box.clipLeft, top = box.clipTop, right = box.clipRight, bottom = box.clipBottom }
		return intersect(rect, clip)
	end

	local function checkOverlaps(texts, solids, screen: Rect, add)
		for upper = 2, #texts do
			local above = texts[upper]
			for lower = 1, upper - 1 do
				local below = texts[lower]
				local shared = intersect(above.rect, below.rect)
				-- Lines of text may touch, and the same text twice is a hand made shadow.
				local isTouching = shared.right - shared.left > 3
					and shared.bottom - shared.top > above.size * 0.3
				if isTouching and above.content ~= below.content then
					local isHidden = false
					for _, solid in solids do
						if solid.order > below.order and solid.order <= above.order then
							local rect = solid.rect
							isHidden = isHidden
								or covers(solid.node, screen)
								or (
									rect.left <= shared.left
									and rect.right >= shared.right
									and rect.top <= shared.top
									and rect.bottom >= shared.bottom
								)
						end
					end
					if not isHidden then
						local other = `"{shorten(below.content)}" of {Elements.path(below.node)}`
						add("overlap", above.node, `"{shorten(above.content)}" is written over {other}`)
					end
				end
			end
		end
	end

	-- ------------------------------------------------------------ all of it

	-- List of { kind, object, path, message }, back to front. An empty list means that all is well.
	function Checks.run(peer)
		local problems = {}
		local reported: { [Node]: { [string]: boolean } } = {}

		-- A panel that sticks out takes its contents along; one report is enough.
		local function isKnown(kind: string, node: Node): boolean
			local current = node
			while current do
				if reported[current] and reported[current][kind] then
					return true
				end
				current = if kind == "offscreen" or kind == "clipped" then current.parent else nil
			end
			return false
		end

		local function add(kind: string, node: Node, message: string)
			if not isKnown(kind, node) then
				reported[node] = reported[node] or {}
				reported[node][kind] = true
				local path = Elements.path(node)
				table.insert(
					problems,
					{ kind = kind, object = node.instance, path = path, message = `{path}: {message}` }
				)
			end
		end

		local screen = areaOf(peer, Enum.ScreenInsets.None)
		local look = {
			peer = peer,
			screen = screen,
			safe = areaOf(peer, Enum.ScreenInsets.DeviceSafeInsets),
			taken = {},
			add = add,
		}
		local bar = Screens.topBar(peer) or {} -- a TV has none
		for _, button in { bar.menu or false, bar.pill or false } do
			if button then
				local left, top = button.x + screen.left, bar.y + screen.top
				local rect =
					{ left = left, top = top, right = left + button.width, bottom = top + bar.height }
				table.insert(look.taken, rect)
			end
		end

		local texts, solids, order = {}, {}, 0
		for _, layer in Elements.layers(peer) do
			local isScreen = layer.node.className == "ScreenGui"
			for _, node in flatten(layer.entries, {}) do
				order += 1
				if not node.box or not (isPainted(node) or Checks.isTappable(node)) then
					continue
				end
				local rect = rectOf(node)
				local isWritten = hasText(node)
				if isWritten then
					checkText(look, node)
				end
				if isScreen then
					checkEdges(look, node, rect)
					if isWritten then
						checkTopBar(look, node, textRect(node))
						local text = Layout.textOf(node)
						table.insert(texts, {
							node = node,
							rect = textRect(node),
							order = order,
							size = text.size,
							content = text.prepared.content,
						})
					end
					if Checks.isTappable(node) then
						checkTarget(look, node)
						checkTopBar(look, node, rect)
					end
					if Checks.isOpaque(node) then
						table.insert(solids, { node = node, rect = rect, order = order })
					end
				end
				if node.className == "ScrollingFrame" then
					checkCanvas(look, node)
				end
			end
		end
		checkOverlaps(texts, solids, screen, add)
		return problems
	end

	engine.clientMethods({ checkLayout = Checks.run })

	return Checks
end
