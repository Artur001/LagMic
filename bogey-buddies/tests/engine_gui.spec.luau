-- Interface simulation: text measuring, layout, input routing, layout checks and the dump for screenshots.
-- The first half works on plain tables, the second half on a running session.

local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end

local T = load("sim/lib/testkit.luau")
local Kit = load("sim/lib/engine/gui/lib/kit.luau")
local Text, Layout = Kit.Text, Kit.Layout

----------------------------------------------------------------------------------------------------------------------
-- Plain interface trees: node("Frame", { Size = ... }, { children })

local function udim(scale, offset)
	return { Scale = scale, Offset = offset }
end
local function udim2(xScale, xOffset, yScale, yOffset)
	return { X = udim(xScale, xOffset), Y = udim(yScale, yOffset) }
end
local function vector2(x, y)
	return { X = x, Y = y }
end
local function item(value)
	return { Value = value }
end
local function font(name, weight)
	return { Family = `rbxasset://fonts/families/{name}.json`, Weight = item(weight or 400), Style = item(0) }
end

local classData = host.jsonDecode(host.readFile("sim/data/api.json")).classes

local function decodeDefault(value)
	if type(value) ~= "table" then
		return value
	end
	local kind = value[1]
	if kind == "Enum" then
		return item(value[2])
	elseif kind == "UDim2" then
		return udim2(value[2], value[3], value[4], value[5])
	elseif kind == "UDim" then
		return udim(value[2], value[3])
	elseif kind == "Vector2" then
		return vector2(decodeDefault(value[2]), decodeDefault(value[3]))
	elseif kind == "number" then
		return math.huge
	elseif kind == "Font" then
		return font("Arimo")
	end
	return value
end

local defaultsOf = {}
local function node(className, props, children)
	local defaults = defaultsOf[className]
	if not defaults then
		defaults = { Name = className }
		for name, value in classData[className].d do
			defaults[name] = decodeDefault(value)
		end
		defaultsOf[className] = defaults
	end
	local new = {
		className = className,
		props = setmetatable(props or {}, { __index = defaults }),
		children = children or {},
	}
	for _, child in new.children do
		child.parent = new
	end
	return new
end

-- Lays the nodes out in a ScreenGui of the given size (800 x 600 when left out).
local function solve(children, width, height)
	local root = if children.className then children else node("ScreenGui", {}, children)
	Layout.solve(root, 0, 0, width or 800, height or 600, 0, 0, width or 800, height or 600)
	return root
end

local function expectBox(target, x, y, width, height, label)
	local box = target.box
	local shown =
		`{label or target.className}: expected ({x}, {y}, {width}, {height}), got ({box.x}, {box.y}, {box.width}, {box.height})`
	local off = math.max(
		math.abs(box.x - x),
		math.abs(box.y - y),
		math.abs(box.width - width),
		math.abs(box.height - height)
	)
	if off > 0.01 then
		error(shown, 2)
	end
end

local function fixed(width, height, extra, children)
	local props = extra or {}
	props.Size = udim2(0, width, 0, height)
	return node("Frame", props, children)
end

----------------------------------------------------------------------------------------------------------------------
-- Layout

T.test("layout: scale, offset and anchor", function()
	local child = node("Frame", {
		Size = udim2(0.5, 10, 0.25, -20),
		Position = udim2(1, -5, 0.5, 0),
		AnchorPoint = vector2(1, 0.5),
	})
	solve({ child })
	-- 800 * 0.5 + 10 = 410 wide, 600 * 0.25 - 20 = 130 high; right edge at 795, middle at 300.
	expectBox(child, 385, 235, 410, 130)
end)

T.test("layout: SizeConstraint", function()
	local square = node("Frame", { Size = udim2(0.5, 0, 0.5, 0), SizeConstraint = item(2) })
	local wide = node("Frame", { Size = udim2(0.1, 0, 0.1, 0), SizeConstraint = item(1) })
	solve({ square, wide })
	expectBox(square, 0, 0, 300, 300, "RelativeYY")
	expectBox(wide, 0, 0, 80, 80, "RelativeXX")
end)

T.test("layout: padding shifts and shrinks the content area", function()
	local child = node("Frame", { Size = udim2(1, 0, 1, 0) })
	local corner = node(
		"Frame",
		{ Size = udim2(0, 10, 0, 10), Position = udim2(1, 0, 1, 0), AnchorPoint = vector2(1, 1) }
	)
	local parent = fixed(200, 100, { Position = udim2(0, 50, 0, 60) }, {
		node("UIPadding", {
			PaddingLeft = udim(0, 8),
			PaddingRight = udim(0.1, 0),
			PaddingTop = udim(0, 4),
			PaddingBottom = udim(0, 6),
		}),
		child,
		corner,
	})
	solve({ parent })
	expectBox(child, 58, 64, 172, 90) -- 200 - 8 - 20 and 100 - 4 - 6
	expectBox(corner, 220, 144, 10, 10)
end)

T.test("layout: vertical list with padding and alignment", function()
	local a, b, c =
		fixed(100, 20, { LayoutOrder = 2 }),
		fixed(60, 30, { LayoutOrder = 1 }),
		fixed(80, 40, { LayoutOrder = 3 })
	local hidden = fixed(500, 500, { Visible = false, LayoutOrder = 0 })
	local list = node("UIListLayout", {
		Padding = udim(0, 5),
		SortOrder = item(2),
		HorizontalAlignment = item(0),
		VerticalAlignment = item(2),
	})
	solve({ fixed(200, 300, {}, { list, a, b, c, hidden }) })
	-- Content is 30 + 5 + 20 + 5 + 40 = 100 high, pushed to the bottom of 300.
	expectBox(b, 70, 200, 60, 30, "first")
	expectBox(a, 50, 235, 100, 20, "second")
	expectBox(c, 60, 260, 80, 40, "third")
	T.equal(list.contentSize.width, 100, "content width")
	T.equal(list.contentSize.height, 100, "content height")
end)

T.test("layout: list sorts by name, equal keys keep their order", function()
	local b1, a, b2 =
		fixed(10, 10, { Name = "b" }), fixed(10, 10, { Name = "a" }), fixed(10, 10, { Name = "b" })
	solve({ fixed(100, 100, {}, { node("UIListLayout"), b1, a, b2 }) })
	T.equal(a.box.y, 0)
	T.equal(b1.box.y, 10)
	T.equal(b2.box.y, 20)
end)

T.test("layout: wrapping list", function()
	local items = {}
	for index = 1, 5 do
		items[index] = fixed(40, 20 + index, { LayoutOrder = index })
	end
	local list = node(
		"UIListLayout",
		{ FillDirection = item(0), Wraps = true, Padding = udim(0, 10), SortOrder = item(2) }
	)
	solve({ fixed(150, 200, {}, { list, table.unpack(items) }) })
	-- 40 + 10 + 40 + 10 + 40 = 140 fits in 150, the fourth starts a new line below the tallest (23).
	expectBox(items[3], 100, 0, 40, 23)
	expectBox(items[4], 0, 33, 40, 24)
	expectBox(items[5], 50, 33, 40, 25)
	T.equal(list.contentSize.width, 140)
	T.equal(list.contentSize.height, 23 + 10 + 25)
end)

T.test("layout: flex fill, grow with a limit, space between", function()
	local a, b, c = fixed(50, 20), fixed(50, 20), fixed(50, 20)
	solve({
		fixed(320, 50, {}, {
			node(
				"UIListLayout",
				{ FillDirection = item(0), HorizontalFlex = item(1), Padding = udim(0, 10) }
			),
			a,
			b,
			c,
		}),
	})
	expectBox(a, 0, 0, 100, 20)
	expectBox(b, 110, 0, 100, 20)
	expectBox(c, 220, 0, 100, 20)

	-- A label of fixed width, a bar that takes the rest but at most 150, and one that takes what is then left.
	local label = fixed(40, 20)
	local limited = fixed(0, 20, {}, {
		node("UIFlexItem", { FlexMode = item(1) }),
		node("UISizeConstraint", { MaxSize = vector2(150, math.huge) }),
	})
	local rest = fixed(0, 20, {}, { node("UIFlexItem", { FlexMode = item(3) }) })
	solve({ fixed(500, 20, {}, { node("UIListLayout", { FillDirection = item(0) }), label, limited, rest }) })
	expectBox(limited, 40, 0, 150, 20)
	expectBox(rest, 190, 0, 310, 20)

	local left, right = fixed(50, 20), fixed(70, 30)
	solve({
		fixed(300, 60, {}, {
			node(
				"UIListLayout",
				{ FillDirection = item(0), HorizontalFlex = item(3), VerticalAlignment = item(0) }
			),
			left,
			right,
		}),
	})
	expectBox(left, 0, 20, 50, 20)
	expectBox(right, 230, 15, 70, 30)
end)

T.test("layout: cross-direction fill and line stretch", function()
	local a, b = fixed(50, 20), fixed(80, 30)
	solve({
		fixed(
			200,
			300,
			{},
			{ node("UIListLayout", { HorizontalFlex = item(1), Padding = udim(0, 4) }), a, b }
		),
	})
	expectBox(a, 0, 0, 200, 20)
	expectBox(b, 0, 24, 200, 30)
	local c, d = fixed(50, 20), fixed(80, 30)
	solve({ fixed(200, 300, {}, { node("UIListLayout", { ItemLineAlignment = item(4) }), c, d }) })
	expectBox(c, 0, 0, 80, 20, "stretched to the widest")
	expectBox(d, 0, 20, 80, 30)
end)

T.test("layout: grid", function()
	local cells = {}
	for index = 1, 7 do
		cells[index] = node("Frame", { LayoutOrder = index })
	end
	local grid = node("UIGridLayout", {
		CellSize = udim2(0, 50, 0, 40),
		CellPadding = udim2(0, 10, 0, 5),
		SortOrder = item(2),
		HorizontalAlignment = item(0),
	})
	solve({ fixed(200, 300, {}, { grid, table.unpack(cells) }) })
	-- 3 cells of 50 with 2 gaps of 10 = 170; a fourth would need 230. Lines are centred: (200 - 170) / 2 = 15.
	expectBox(cells[1], 15, 0, 50, 40)
	expectBox(cells[3], 135, 0, 50, 40)
	expectBox(cells[4], 15, 45, 50, 40)
	expectBox(cells[7], 75, 90, 50, 40, "alone in the last line")
	T.equal(grid.contentSize.width, 170)
	T.equal(grid.contentSize.height, 3 * 40 + 2 * 5)

	local corner = {}
	for index = 1, 3 do
		corner[index] = node("Frame", { LayoutOrder = index })
	end
	solve({
		fixed(100, 100, {}, {
			node("UIGridLayout", {
				CellSize = udim2(0.5, 0, 0.5, 0),
				CellPadding = udim2(0, 0, 0, 0),
				SortOrder = item(2),
				StartCorner = item(3),
				HorizontalAlignment = item(2),
				VerticalAlignment = item(2),
			}),
			table.unpack(corner),
		}),
	})
	expectBox(corner[1], 50, 50, 50, 50, "bottom right first")
	expectBox(corner[2], 0, 50, 50, 50)
	expectBox(corner[3], 50, 0, 50, 50)
end)

T.test("layout: aspect ratio and size constraints", function()
	local fit = node(
		"Frame",
		{ Size = udim2(1, 0, 1, 0) },
		{ node("UIAspectRatioConstraint", { AspectRatio = 2 }) }
	)
	local tall = node(
		"Frame",
		{ Size = udim2(0, 100, 0, 300) },
		{ node("UIAspectRatioConstraint", { AspectRatio = 0.5 }) }
	)
	local limited = node(
		"Frame",
		{ Size = udim2(1, 0, 1, 0), Position = udim2(0.5, 0, 0.5, 0), AnchorPoint = vector2(0.5, 0.5) },
		{
			node("UISizeConstraint", { MinSize = vector2(0, 0), MaxSize = vector2(400, 1000) }),
		}
	)
	local follows = node("Frame", { Size = udim2(0, 120, 0, 10) }, {
		node("UIAspectRatioConstraint", { AspectRatio = 1.5, AspectType = item(1), DominantAxis = item(0) }),
	})
	solve({ fit, tall, limited, follows })
	expectBox(fit, 0, 0, 800, 400)
	expectBox(tall, 0, 0, 100, 200)
	expectBox(limited, 200, 0, 400, 600)
	expectBox(follows, 0, 0, 120, 80, "height follows width")
end)

T.test("layout: UIScale scales offsets, text and nested sizes", function()
	local label = node("TextLabel", {
		Size = udim2(1, -10, 0, 30),
		Position = udim2(0, 5, 0, 5),
		TextSize = 14,
		Text = "Hi",
	})
	local panel = node("Frame", {
		Size = udim2(0, 100, 0, 50),
		Position = udim2(0.5, 20, 0, 10),
		AnchorPoint = vector2(0.5, 0),
	}, { node("UIScale", { Scale = 2 }), label })
	solve({ panel })
	expectBox(panel, 320, 10, 200, 100) -- its own position offset is not scaled
	expectBox(label, 330, 20, 180, 60)
	T.equal(Layout.textOf(label).size, 28, "text size")
end)

T.test("layout: automatic size follows children, padding, list and nesting", function()
	local inner = node("Frame", { AutomaticSize = item(3) }, {
		node("UIListLayout", { FillDirection = item(0), Padding = udim(0, 6) }),
		node("UIPadding", { PaddingLeft = udim(0, 3), PaddingRight = udim(0, 3) }),
		fixed(20, 10),
		fixed(30, 15),
	})
	local stretched = node("Frame", { Size = udim2(1, 0, 0, 8), LayoutOrder = 5 })
	local outer = node("Frame", {
		AutomaticSize = item(3),
		Size = udim2(0, 0, 0, 60),
		Position = udim2(1, 0, 0, 0),
		AnchorPoint = vector2(1, 0),
	}, {
		node("UIListLayout", { SortOrder = item(2), Padding = udim(0, 2) }),
		node("UIPadding", {
			PaddingTop = udim(0, 10),
			PaddingBottom = udim(0, 10),
			PaddingLeft = udim(0, 10),
			PaddingRight = udim(0, 10),
		}),
		inner,
		stretched,
	})
	solve({ outer })
	-- inner: 3 + 20 + 6 + 30 + 3 = 62 x 15. outer: 62 + 20 wide, 10 + 15 + 2 + 8 + 10 = 45, but at least 60 high.
	expectBox(inner, 800 - 82 + 10, 10, 62, 15)
	expectBox(outer, 718, 0, 82, 60)
	expectBox(stretched, 728, 27, 62, 8, "scale child uses the final width")
end)

T.test("layout: automatic size of text", function()
	local prepared = Text.prepare("Your turn", false, "FredokaOne", 400, false)
	local width = Text.measure(prepared, { size = 20, zoom = 1, lineHeight = 1, wrapWidth = math.huge })
	local label = node(
		"TextLabel",
		{ AutomaticSize = item(3), Text = "Your turn", TextSize = 20, FontFace = font("FredokaOne") },
		{
			node("UIPadding", {
				PaddingLeft = udim(0, 12),
				PaddingRight = udim(0, 12),
				PaddingTop = udim(0, 4),
				PaddingBottom = udim(0, 4),
			}),
		}
	)
	local wrapped = node("TextLabel", {
		Size = udim2(0, 100, 0, 0),
		AutomaticSize = item(2),
		TextWrapped = true,
		Text = "aaaa bbbb cccc dddd",
		TextSize = 20,
		FontFace = font("RobotoMono"),
	})
	solve({ label, wrapped })
	expectBox(label, 0, 0, math.ceil(width) + 24, 28)
	-- Roboto Mono is 0.4549 wide per unit of TextSize: 4 letters are 36.4, 9 characters 81.9, 14 do not fit in 100.
	expectBox(wrapped, 0, 0, 100, 40)
	local text = Layout.textOf(wrapped)
	T.equal(text.width, 82)
	T.equal(text.height, 40)
	T.check(text.fits)
end)

T.test("layout: scrolling frame, canvas, bars and automatic canvas", function()
	local row = node("Frame", { Size = udim2(1, 0, 0, 50) })
	local frame = node("ScrollingFrame", {
		Size = udim2(0, 200, 0, 100),
		Position = udim2(0, 10, 0, 20),
		CanvasSize = udim2(0, 0, 0, 400),
		CanvasPosition = vector2(0, 250),
		ScrollBarThickness = 8,
		VerticalScrollBarInset = item(1),
	}, { row })
	solve({ frame })
	local scroll = frame.box.scroll
	T.equal(scroll.windowWidth, 192, "window without the bar")
	T.equal(scroll.windowHeight, 100)
	T.equal(scroll.canvasHeight, 400)
	expectBox(row, 10, 20 - 250, 192, 50)
	T.equal(row.box.clipTop, 20)
	T.equal(row.box.clipBottom, 120)

	frame.props.CanvasPosition = vector2(0, 5000)
	Layout.invalidate(frame)
	solve(frame.parent)
	T.equal(frame.box.scroll.offsetY, 300, "clamped to canvas - window")

	local rows = {}
	for index = 1, 6 do
		rows[index] = node("Frame", { Size = udim2(1, 0, 0, 40) })
	end
	local automatic = node("ScrollingFrame", {
		Size = udim2(0, 200, 0, 100),
		CanvasSize = udim2(0, 0, 0, 0),
		AutomaticCanvasSize = item(2),
		ScrollBarThickness = 6,
	}, {
		node("UIListLayout", { Padding = udim(0, 4) }),
		node("UIPadding", { PaddingTop = udim(0, 5), PaddingBottom = udim(0, 5) }),
		table.unpack(rows),
	})
	solve({ automatic })
	T.equal(automatic.box.scroll.canvasHeight, 5 + 6 * 40 + 5 * 4 + 5)
	T.equal(automatic.box.scroll.canvasWidth, 200)
end)

T.test("layout: rotation carries children around the parent", function()
	local child = fixed(10, 10, { Position = udim2(0, 0, 0, 0), Rotation = 15 })
	local parent = fixed(
		100,
		50,
		{ Position = udim2(0, 100, 0, 100), Rotation = 90, ClipsDescendants = true },
		{ child }
	)
	solve({ parent })
	-- The child's middle (105, 105) is (-45, -20) from the parent's middle (150, 125); a quarter turn clockwise makes
	-- that (20, -45).
	expectBox(child, 150 + 20 - 5, 125 - 45 - 5, 10, 10)
	T.equal(child.box.rotation, 105)
	T.equal(child.box.clipRight, 800, "a rotated frame does not clip")
end)

T.test("layout: page layout", function()
	local pages = { fixed(300, 200), fixed(300, 200), fixed(300, 200) }
	local layout = node("UIPageLayout", { Padding = udim(0, 20) })
	solve({ fixed(300, 200, {}, { layout, table.unpack(pages) }) })
	expectBox(pages[1], 0, 0, 300, 200)
	expectBox(pages[2], 320, 0, 300, 200)
	layout.pagePosition = 2.5
	Layout.invalidate(layout)
	solve(pages[1].parent.parent)
	expectBox(pages[2], -160, 0, 300, 200, "halfway to the third page")
	expectBox(pages[3], 160, 0, 300, 200)
end)

T.test("layout: only what changed is placed again", function()
	local movedNodes = {}
	local listeners = {
		moved = function(moved, sizeChanged, positionChanged)
			table.insert(movedNodes, { node = moved, size = sizeChanged, position = positionChanged })
		end,
		contentSize = function() end,
	}
	local fill = node("Frame", { Size = udim2(0.5, 0, 1, 0) })
	local other = fixed(50, 50, {}, { fixed(10, 10) })
	local root = node("ScreenGui", {}, { fixed(200, 20, {}, { fill }), other })
	Layout.solve(root, 0, 0, 800, 600, 0, 0, 800, 600, listeners)
	table.clear(movedNodes)
	Layout.solve(root, 0, 0, 800, 600, 0, 0, 800, 600, listeners)
	T.equal(#movedNodes, 0, "nothing to do")
	fill.props.Size = udim2(0.75, 0, 1, 0)
	Layout.invalidate(fill)
	T.check(not root.clean and other.clean, "only the path to the root is marked")
	Layout.solve(root, 0, 0, 800, 600, 0, 0, 800, 600, listeners)
	T.equal(#movedNodes, 1)
	T.equal(movedNodes[1].node, fill)
	T.check(movedNodes[1].size and not movedNodes[1].position)
end)

T.test("layout: folders are transparent, layouts ignore what is inside them", function()
	local inside = fixed(30, 30, { Position = udim2(0.5, 0, 0, 0) })
	local folder = { className = "Folder", props = {}, children = { inside } }
	inside.parent = folder
	local listed = fixed(10, 10)
	solve({ fixed(200, 100, {}, { node("UIListLayout"), listed, folder }) })
	expectBox(inside, 100, 0, 30, 30)
	expectBox(listed, 0, 0, 10, 10)
end)

T.finish()
