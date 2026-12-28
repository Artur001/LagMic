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

----------------------------------------------------------------------------------------------------------------------
-- A running client

local Engine = load("sim/lib/engine/init.luau")

-- Starts a client and builds an interface: tree("Frame", { Size = ... }, { children }). Returns client, session, named
-- elements and a log of events ("Go.Activated").
local function start(options, build)
	local session = Engine.launch({ latency = 0 })
	local client = session:addClient(options)
	session:run(0.2)
	local named, log = {}, {}
	client:exec(function(env)
		local function tree(className, props, children)
			local object = env.Instance.new(className)
			for name, value in props do
				object[name] = value
			end
			for _, child in children or {} do
				child.Parent = object
			end
			named[object.Name] = object
			return object
		end
		local function watch(object, events)
			for _, event in events do
				object[event]:Connect(function()
					table.insert(log, `{object.Name}.{event}`)
				end)
			end
			return object
		end
		for _, layer in { build(env, tree, watch, log) } do
			layer.Parent = client.player.PlayerGui
		end
	end)
	session:run(0.1)
	return client, session, named, log
end

local function clean(session)
	for _, entry in session.errors do
		error(`script error: {entry.message}`, 2)
	end
end

local function kinds(client)
	local list = {}
	for _, problem in client:checkLayout() do
		table.insert(list, `{problem.kind} {problem.object.Name}`)
	end
	table.sort(list)
	return table.concat(list, ", ")
end

local function failure(fn, ...)
	local ok, message = pcall(fn, ...)
	T.check(not ok, "this should have failed")
	return tostring(message)
end

local function expectFailure(pattern, fn, ...)
	local message = failure(fn, ...)
	T.check(string.find(message, pattern, 1, true), `expected "{pattern}" in "{message}"`)
end

local CLICK =
	{ "InputBegan", "MouseButton1Down", "InputEnded", "MouseButton1Up", "MouseButton1Click", "Activated" }

-- One button, in the middle of the screen.
local function oneButton(env, tree, watch, log)
	env.game:GetService("UserInputService").InputBegan:Connect(function(input, processed)
		table.insert(log, `{input.UserInputType.Name} {processed}`)
	end)
	return tree("ScreenGui", { Name = "Hud" }, {
		watch(
			tree("TextButton", {
				Name = "Go",
				Text = "Go!",
				Size = env.UDim2.fromOffset(120, 50),
				Position = env.UDim2.fromScale(0.5, 0.5),
			}),
			CLICK
		),
	})
end

T.test("hands: a mouse click", function()
	local client, session, _, log = start({ name = "Ana" }, oneButton)
	client:tap("Go!")
	local all = table.concat(log, " ")
	-- the mouse enters first, which is an InputBegan of the button too
	T.equal(
		all,
		"Go.InputBegan Go.InputBegan Go.MouseButton1Down MouseButton1 true Go.InputEnded Go.MouseButton1Up "
			.. "Go.MouseButton1Click Go.Activated"
	)
	table.clear(log)
	client:tapAt(5, 700)
	T.equal(log[#log], "MouseButton1 false", "a click beside everything")
	clean(session)
end)

T.test("hands: a finger, a gamepad", function()
	local client, session, named, log =
		start({ name = "Ana", input = "Touch", viewport = { 844, 390 } }, oneButton)
	client:tap(named.Go)
	T.check(table.find(log, "Go.Activated") and table.find(log, "Touch true"), "touched")
	T.check(
		string.find(failure(client.mouseMove, client, 5, 5), "has no mouse", 1, true),
		"no mouse on a phone"
	)
	clean(session)

	client, session, named, log = start({ name = "Bo", input = "Gamepad" }, oneButton)
	client:tap("Go!")
	T.check(table.find(log, "Go.Activated"), "A presses what is selected")
	T.equal(client.game:GetService("GuiService").SelectedObject, named.Go, "selected")
	named.Go.Selectable = false
	expectFailure("not Selectable", client.tap, client, "Go!")
	clean(session)
end)

T.test("hands: says why something cannot be tapped", function()
	local client, session, named = start({ name = "Ana" }, function(env, tree)
		local UDim2 = env.UDim2
		return tree("ScreenGui", { Name = "Hud" }, {
			tree("TextButton", { Name = "Under", Text = "Under", Size = UDim2.fromOffset(100, 50) }),
			tree("Frame", { Name = "Cover", Size = UDim2.fromOffset(200, 60), ZIndex = 5 }),
			tree("TextButton", {
				Name = "Off",
				Text = "Off",
				Size = UDim2.fromOffset(9, 9),
				Position = UDim2.fromScale(2, 0),
			}),
			tree("TextLabel", {
				Name = "Label",
				Text = "Just text",
				Position = UDim2.fromOffset(300, 300),
				Size = UDim2.fromOffset(90, 40),
			}),
			tree("ScrollingFrame", {
				Name = "List",
				Position = UDim2.fromOffset(600, 100),
				Size = UDim2.fromOffset(200, 100),
				CanvasSize = UDim2.fromOffset(0, 500),
			}, {
				tree("TextButton", {
					Name = "Last",
					Text = "Last",
					Position = UDim2.fromOffset(0, 440),
					Size = UDim2.fromOffset(150, 50),
				}),
			}),
		})
	end)
	expectFailure("Hud.Cover covers it", client.tap, client, named.Under)
	T.equal(client:findText("Under"), nil, "buried texts cannot be read")
	expectFailure("outside the screen", client.tap, client, named.Off)
	expectFailure("no button behind it", client.tap, client, "Just text")
	expectFailure("no such text on the screen of Ana. There is: Just text", client.tap, client, "Nowhere")
	expectFailure("scrollTo", client.tap, client, named.Last)
	client:scrollTo(named.Last)
	T.equal(named.List.CanvasPosition.Y, 390, "scrolled just far enough")
	client:tap(named.Last)
	named.Last.Interactable = false
	expectFailure("not Interactable", client.tap, client, named.Last)
	named.Hud.Enabled = false
	expectFailure("Hud is not Enabled", client.tap, client, named.Last)
	clean(session)
end)

T.test("hands: a text on a card with one big invisible button, a button on the map", function()
	local client, session, _, log = start({ name = "Ana" }, function(env, tree, watch)
		local UDim2 = env.UDim2
		local part = env.Instance.new("Part")
		part.Size, part.CFrame =
			env.Vector3.new(16, 9, 1), env.CFrame.new(0, 0, -20) * env.CFrame.Angles(0, 0.5, 0)
		part.Parent = env.workspace
		env.workspace.CurrentCamera.CameraType = env.Enum.CameraType.Scriptable
		env.workspace.CurrentCamera.CFrame = env.CFrame.new()
		return tree("ScreenGui", { Name = "Hud" }, {
			tree("Frame", { Name = "Card", Size = UDim2.fromOffset(200, 90) }, {
				tree(
					"TextLabel",
					{ Name = "Title", Text = "Clover Hills", Size = UDim2.fromOffset(200, 30) }
				),
				watch(
					tree("TextButton", {
						Name = "Hit",
						Text = "",
						BackgroundTransparency = 1,
						Size = UDim2.fromScale(1, 1),
						ZIndex = 4,
					}),
					{ "Activated" }
				),
			}),
		}),
			tree("SurfaceGui", {
				Name = "Board",
				Adornee = part,
				Face = env.Enum.NormalId.Back,
				Active = true,
				CanvasSize = env.Vector2.new(800, 450),
			}, {
				watch(
					tree("TextButton", {
						Name = "Map",
						Text = "Open the map",
						Position = UDim2.fromOffset(600, 300),
						Size = UDim2.fromOffset(150, 100),
					}),
					{ "Activated" }
				),
			})
	end)
	client:tap("Clover Hills")
	client:tap("Open the map")
	T.equal(table.concat(log, " "), "Hit.Activated Map.Activated")
	clean(session)
end)

T.test("hands: dragging scrolls with a finger and reports movement", function()
	local moved = 0
	local client, session, named, log = start(
		{ name = "Ana", input = "Touch", viewport = { 844, 390 } },
		function(env, tree, watch)
			env.game:GetService("UserInputService").TouchMoved:Connect(function(input)
				moved += input.Delta.Y
			end)
			local UDim2 = env.UDim2
			return tree("ScreenGui", { Name = "Hud" }, {
				tree("ScrollingFrame", {
					Name = "List",
					Size = UDim2.fromOffset(300, 200),
					CanvasSize = UDim2.fromOffset(0, 900),
				}, {
					watch(
						tree("TextButton", { Name = "Row", Size = UDim2.fromOffset(280, 180) }),
						{ "Activated" }
					),
				}),
			})
		end
	)
	local before = session.now
	client:drag(100, 200, 100, 80, 0.2)
	T.near(session.now - before, 0.2, 0.02, "takes its time")
	T.near(moved, -120, 0.01, "way of the finger")
	T.near(named.List.CanvasPosition.Y, 120, 0.01, "the list follows")
	T.equal(#log, 0, "a drag is no tap")
	clean(session)
end)

T.test("typing: focus, text, Enter, keys that belong to the text box", function()
	local entered, keys = nil, {}
	local client, session, named = start({ name = "Ana" }, function(env, tree)
		env.game:GetService("UserInputService").InputBegan:Connect(function(input, processed)
			if input.KeyCode == env.Enum.KeyCode.R then
				table.insert(keys, processed)
			end
		end)
		local box = tree(
			"TextBox",
			{ Name = "Code", Text = "", PlaceholderText = "Room code", Size = env.UDim2.fromOffset(200, 50) }
		)
		box.FocusLost:Connect(function(enter)
			entered = if enter then box.Text else "left"
		end)
		return tree("ScreenGui", { Name = "Hud" }, { box })
	end)
	expectFailure("no text box has the focus", client.type, client, "1")
	client:tap("Room code")
	T.check(named.Code:IsFocused(), "focus")
	client:type("12345")
	client:key(client:exec(function(env)
		return env.Enum.KeyCode.R
	end))
	T.equal(named.Code.Text, "12345r")
	client:type("\n")
	T.equal(entered, "12345r", "Enter submits")
	client:key(client:exec(function(env)
		return env.Enum.KeyCode.R
	end))
	T.equal(`{keys[1]} {keys[2]}`, "true false", "gameProcessed")
	clean(session)
end)

T.test("actions: ContextActionService and the thumbstick", function()
	local log = {}
	local client, session = start({ name = "Ana", input = "Gamepad" }, function(env, tree)
		local KeyCode = env.Enum.KeyCode
		env.game:GetService("ContextActionService"):BindAction("Aim", function(name, state, input)
			table.insert(log, `{name} {state.Name} {string.format("%.1f", input.Position.X)}`)
			return env.Enum.ContextActionResult.Sink
		end, false, KeyCode.Thumbstick1, KeyCode.ButtonX)
		return tree("ScreenGui", { Name = "Hud" })
	end)
	local KeyCode = client:exec(function(env)
		return env.Enum.KeyCode
	end)
	client:stick(KeyCode.Thumbstick1, 0.5, 0)
	client:stick(KeyCode.Thumbstick1, 0, 0)
	client:gamepad(KeyCode.ButtonX)
	T.check(table.find(log, "Aim Change 0.5"), table.concat(log, ", "))
	T.equal(`{log[#log - 1]}, {log[#log]}`, "Aim Begin 0.0, Aim End 0.0")
	clean(session)
end)

T.test("checkLayout: finds what is wrong and is silent otherwise", function()
	local phone = {
		name = "Ana",
		input = "Touch",
		viewport = { 844, 390 },
		safeArea = { left = 47, right = 47, bottom = 21 },
	}
	local function label(env, tree, name, text, x, y, width, height)
		return tree("TextLabel", {
			Name = name,
			Text = text,
			TextSize = 20,
			BackgroundTransparency = 1,
			Position = env.UDim2.fromOffset(x, y),
			Size = env.UDim2.fromOffset(width, height),
		})
	end
	local client, session, named = start(phone, function(env, tree)
		return tree("ScreenGui", { Name = "Hud" }, {
			label(env, tree, "Score", "12", 300, 100, 60, 30),
			tree("TextButton", {
				Name = "Big",
				Text = "Go",
				TextSize = 20,
				Position = env.UDim2.fromOffset(300, 200),
				Size = env.UDim2.fromOffset(60, 44),
			}),
		})
	end)
	T.equal(kinds(client), "", "a clean screen")
	named.Score.Text = "A text that is far too long"
	named.Big.Size += client:exec(function(env)
		return env.UDim2.fromOffset(0, -10)
	end)
	T.equal(kinds(client), "small Big, text Score")
	client:exec(function(env)
		local function add(object, name, x, y, width, height)
			object.Name = name
			if object:IsA("TextButton") then
				object.Text = ""
			end
			object.Position, object.Size = env.UDim2.fromOffset(x, y), env.UDim2.fromOffset(width, height)
			object.Parent = named.Hud
			return object
		end
		named.Hud.IgnoreGuiInset = true
		named.Score.Text = "12"
		named.Big.Size = env.UDim2.fromOffset(60, 60)
		named.Hud.ScreenInsets = env.Enum.ScreenInsets.None
		add(env.Instance.new("TextButton"), "Notch", 0, 120, 100, 50) -- behind the cutout
		add(env.Instance.new("TextButton"), "Outside", 800, 120, 100, 50)
		add(env.Instance.new("TextButton"), "Menu", 60, 5, 60, 48) -- under the platform's menu button
		add(env.Instance.new("Frame"), "Lid", 300, 230, 60, 60)
		local second = add(env.Instance.new("TextLabel"), "Second", 302, 102, 60, 30)
		second.Text, second.TextSize, second.BackgroundTransparency = "34", 20, 1
	end)
	clean(session)
	T.equal(
		kinds(client),
		"covered Big, offscreen Notch, offscreen Outside, overlap Second, topbar Menu",
		"every kind of mistake"
	)
	clean(session)
end)

T.test("texts grow with the player's text size setting", function()
	local function width(size)
		local _, session, named = start({ name = "Ana", preferredTextSize = size }, function(env, tree)
			return tree("ScreenGui", { Name = "Hud" }, {
				tree(
					"TextLabel",
					{ Name = "Label", Text = "Settings", TextSize = 20, Size = env.UDim2.fromOffset(300, 50) }
				),
			})
		end)
		clean(session)
		return named.Label.TextBounds.X
	end
	T.check(width("Largest") > width("Medium") * 1.3, "larger")
end)

T.test("dumpGui: the picture for tools/render/gui.mjs", function()
	local client = start({ name = "Ana" }, oneButton)
	local dump = host.jsonDecode(host.jsonEncode(client:dumpGui()))
	T.equal(`{dump.viewport.width} {dump.viewport.height}`, "1280 720")
	local button = dump.layers[1].items[1]
	T.equal(`{button.name} {button.x} {button.y} {button.width}`, "Go 640 389 120") -- 58 + (720 - 58) / 2
	T.equal(button.text.lines[1].pieces[1].text, "Go!")
end)

T.finish()
