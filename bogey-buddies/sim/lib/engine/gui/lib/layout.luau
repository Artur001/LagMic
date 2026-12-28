--!strict
-- Places interface elements like Roblox does. Works on the engine's raw records, but any table with
-- { className, props, children, parent } will do, which is how the tests use it.
--
-- Results live on each node:
--   node.box            absolute rectangle, rotation, UIScale product, clipping, scrolling (see Box)
--   node.contentSize    AbsoluteContentSize of a UIListLayout, UIGridLayout or UIPageLayout, as { width, height }
--   node.clean          true: nothing in this node or below it changed since it was placed
-- Whoever changes a node calls invalidate(node). solve(root, ...) then only visits what can have changed.

local Text = ...

export type Node = any

export type Box = {
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	scale: number, -- product of all UIScale objects that apply to the inside of this node
	-- Visible region in absolute coordinates; from the ancestors, not from the node itself.
	clipLeft: number,
	clipTop: number,
	clipRight: number,
	clipBottom: number,
	-- Where children go: the inside of the padding, or the canvas of a ScrollingFrame.
	contentX: number,
	contentY: number,
	contentWidth: number,
	contentHeight: number,
	scroll: Scroll?,
}

export type Scroll = {
	windowX: number,
	windowY: number,
	windowWidth: number,
	windowHeight: number,
	canvasWidth: number,
	canvasHeight: number,
	offsetX: number, -- CanvasPosition after clamping to what can be scrolled
	offsetY: number,
	barThickness: number,
	showsVerticalBar: boolean,
	showsHorizontalBar: boolean,
}

-- The children of a node by role. Rebuilt after every change.
type Parts = {
	items: { Node }, -- GuiObjects that a layout controls
	loose: { Node }?, -- GuiObjects inside Folders: placed like children, but no layout moves them
	layout: Node?,
	padding: Node?,
	scale: Node?,
	aspect: Node?,
	limits: Node?,
	textLimits: Node?,
	flex: Node?,
	sorted: { Node }?,
}

type Placement = { x: { number }, y: { number }, width: { number }, height: { number } }

local Layout = {}

local GUI_OBJECTS: { [string]: boolean } = {
	Frame = true,
	CanvasGroup = true,
	TextLabel = true,
	TextButton = true,
	TextBox = true,
	ImageLabel = true,
	ImageButton = true,
	ScrollingFrame = true,
	ViewportFrame = true,
	VideoFrame = true,
	RelativeGui = true,
}
local TEXT_OBJECTS: { [string]: boolean } = { TextLabel = true, TextButton = true, TextBox = true }
local LAYER_COLLECTORS: { [string]: boolean } = { ScreenGui = true, BillboardGui = true, SurfaceGui = true }

local MODIFIER_ROLES: { [string]: string } = {
	UIListLayout = "layout",
	UIGridLayout = "layout",
	UIPageLayout = "layout",
	UIPadding = "padding",
	UIScale = "scale",
	UIAspectRatioConstraint = "aspect",
	UISizeConstraint = "limits",
	UITextSizeConstraint = "textLimits",
	UIFlexItem = "flex",
}

Layout.GUI_OBJECTS = GUI_OBJECTS
Layout.TEXT_OBJECTS = TEXT_OBJECTS
Layout.LAYER_COLLECTORS = LAYER_COLLECTORS
Layout.MODIFIER_ROLES = MODIFIER_ROLES

-- Enum values used below (items are compared by number so that plain tables work too).
local AUTO_X, AUTO_Y, AUTO_XY = 1, 2, 3
local FILL_HORIZONTAL = 0
local SORT_BY_NAME = 0
local FLEX_NONE, FLEX_FILL, FLEX_AROUND, FLEX_BETWEEN, FLEX_EVENLY = 0, 1, 2, 3, 4
local LINE_AUTOMATIC, LINE_STRETCH = 0, 4
local HUGE = math.huge
local TOLERANCE = 0.01

-- HorizontalAlignment and VerticalAlignment share their numbers: Center 0, Left/Top 1, Right/Bottom 2.
local ALIGNMENT_FACTOR = { [0] = 0.5, [1] = 0, [2] = 1 }
-- ItemLineAlignment: Start 1, Center 2, End 3.
local LINE_FACTOR = { [1] = 0, [2] = 0.5, [3] = 1 }

local measure: (
	node: Node,
	parentWidth: number,
	parentHeight: number,
	parentScale: number,
	forcedWidth: number?,
	forcedHeight: number?
) -> (number, number)

----------------------------------------------------------------------------------------------------------------------
-- Children by role

local function collectLoose(container: Node, into: { Node })
	for _, child in container.children do
		if GUI_OBJECTS[child.className] then
			table.insert(into, child)
		elseif not MODIFIER_ROLES[child.className] and #child.children > 0 then
			collectLoose(child, into)
		end
	end
end

local function partsOf(node: Node): Parts
	local parts: Parts? = node.parts
	if parts then
		return parts
	end
	local new: any = { items = {} }
	local loose: { Node } = {}
	for _, child in node.children do
		local className = child.className
		local role = MODIFIER_ROLES[className]
		if GUI_OBJECTS[className] then
			table.insert(new.items, child)
		elseif role then
			new[role] = new[role] or child
		elseif #child.children > 0 and not LAYER_COLLECTORS[className] then
			collectLoose(child, loose)
		end
	end
	if #loose > 0 then
		new.loose = loose
	end
	node.parts = new
	return new
end
Layout.partsOf = partsOf

-- Visible children in the order of the layout; children with equal keys stay in the order they were added.
local function sortedItems(parts: Parts): { Node }
	if parts.sorted then
		return parts.sorted
	end
	local byName = (parts.layout :: Node).props.SortOrder.Value == SORT_BY_NAME
	local list: { Node } = {}
	local keys: { [Node]: any } = {}
	local ranks: { [Node]: number } = {}
	local needsSort = false
	for _, item in parts.items do
		if item.props.Visible then
			local key: any = if byName then item.name or item.props.Name else item.props.LayoutOrder
			local previous = list[#list]
			needsSort = needsSort or (previous ~= nil and keys[previous] > key)
			table.insert(list, item)
			keys[item] = key
			ranks[item] = #list
		end
	end
	if needsSort then
		table.sort(list, function(a, b)
			local keyA, keyB = keys[a], keys[b]
			if keyA ~= keyB then
				return keyA < keyB
			end
			return ranks[a] < ranks[b]
		end)
	end
	parts.sorted = list
	return list
end

----------------------------------------------------------------------------------------------------------------------
-- Small helpers

local function paddingOf(
	parts: Parts,
	width: number,
	height: number,
	scale: number
): (number, number, number, number)
	if not parts.padding then
		return 0, 0, 0, 0
	end
	local props = parts.padding.props
	local left, right, top, bottom =
		props.PaddingLeft, props.PaddingRight, props.PaddingTop, props.PaddingBottom
	return left.Scale * width + left.Offset * scale,
		right.Scale * width + right.Offset * scale,
		top.Scale * height + top.Offset * scale,
		bottom.Scale * height + bottom.Offset * scale
end

local function scaleOf(node: Node): number
	local scale = partsOf(node).scale
	return if scale then scale.props.Scale else 1
end

-- UISizeConstraint in pixels: smallest and largest width, smallest and largest height.
local function limitsOf(parts: Parts, scale: number): (number, number, number, number)
	if not parts.limits then
		return 0, HUGE, 0, HUGE
	end
	local low, high = parts.limits.props.MinSize, parts.limits.props.MaxSize
	return low.X * scale, math.max(low.X, high.X) * scale, low.Y * scale, math.max(low.Y, high.Y) * scale
end

-- Text of a node, ready to measure. TextBox shows its placeholder while it is empty.
local function shownText(node: Node): (string, boolean)
	local props = node.props
	if node.className == "TextBox" and props.Text == "" then
		return props.PlaceholderText, false
	end
	return props.Text, props.RichText
end
Layout.shownText = shownText

local function preparedText(node: Node): any
	local font = node.props.FontFace
	local text, rich = shownText(node)
	return Text.prepare(text, rich, font.Family, font.Weight.Value, font.Style.Value == 1)
end

-- Roblox draws no larger letters, whatever TextSize says. A UIScale enlarges them further.
local LARGEST_TEXT = 100

-- The player's text size setting, for the root that is being placed. It does not apply to TextScaled.
local textFactor = 1

local function textSizeOf(node: Node, parts: Parts, scale: number): number
	local size = math.min(node.props.TextSize, LARGEST_TEXT)
	if not node.props.TextScaled then
		size *= textFactor
	end
	if parts.textLimits then
		size = math.clamp(size, parts.textLimits.props.MinTextSize, parts.textLimits.props.MaxTextSize)
	end
	return size * scale
end

-- Size of the text itself, rounded up to whole pixels.
local function textExtent(node: Node, parts: Parts, scale: number, wrapWidth: number): (number, number)
	local width, height = Text.measure(preparedText(node), {
		size = textSizeOf(node, parts, scale),
		zoom = scale * textFactor,
		lineHeight = node.props.LineHeight,
		wrapWidth = if node.props.TextWrapped or node.props.TextScaled then wrapWidth else HUGE,
	})
	return math.ceil(width - TOLERANCE), math.ceil(height - TOLERANCE)
end

----------------------------------------------------------------------------------------------------------------------
-- UIListLayout

type ListItem = {
	node: Node,
	main: number, -- size along the fill direction
	cross: number,
	grow: number,
	shrink: number,
	lineAlignment: number,
}

local FLEX_RATIOS = { [0] = { 0, 0 }, [1] = { 1, 0 }, [2] = { 0, 1 }, [3] = { 1, 1 } }
local FLEX_MODE_CUSTOM = 4

local function flexOf(item: Node, fillsAll: boolean): (number, number, number)
	local flex = partsOf(item).flex
	if not flex then
		return if fillsAll then 1 else 0, if fillsAll then 1 else 0, LINE_AUTOMATIC
	end
	local props = flex.props
	if props.FlexMode.Value == FLEX_MODE_CUSTOM then
		return props.GrowRatio, props.ShrinkRatio, props.ItemLineAlignment.Value
	end
	local ratios = FLEX_RATIOS[props.FlexMode.Value]
	return ratios[1], ratios[2], props.ItemLineAlignment.Value
end

-- Grows or shrinks the items of one line until it is as long as the container. Items that reach their
-- UISizeConstraint stop and the others share what is left. Returns whether any size changed.
local function flexLine(line: { ListItem }, free: number, scale: number, horizontal: boolean): boolean
	local growing = free > 0
	local active: { ListItem } = {}
	for _, item in line do
		local ratio = if growing then item.grow else item.shrink * item.main
		if ratio > 0 then
			table.insert(active, item)
		end
	end
	if math.abs(free) < TOLERANCE or #active == 0 then
		return false
	end
	while #active > 0 and math.abs(free) > TOLERANCE do
		local total, totalRatio = 0, 0
		for _, item in active do
			total += if growing then item.grow else item.shrink * item.main
			totalRatio += if growing then item.grow else item.shrink
		end
		-- Ratios that add up to less than 1 only take that share of the space.
		local shared = free * math.min(1, totalRatio)
		local still: { ListItem } = {}
		local used = 0
		for _, item in active do
			local ratio = if growing then item.grow else item.shrink * item.main
			local minWidth, maxWidth, minHeight, maxHeight =
				limitsOf(partsOf(item.node), scale * scaleOf(item.node))
			local low = if horizontal then minWidth else minHeight
			local high = if horizontal then maxWidth else maxHeight
			local wanted = item.main + shared * ratio / total
			local allowed = math.clamp(wanted, math.max(0, low), math.max(low, high))
			if math.abs(allowed - wanted) < TOLERANCE then
				table.insert(still, item)
			end
			used += allowed - item.main
			item.main = allowed
		end
		free -= used
		if #still == #active then
			break
		end
		active = still
	end
	return true
end

local function placeList(
	parts: Parts,
	innerWidth: number,
	innerHeight: number,
	scale: number,
	autoX: boolean,
	autoY: boolean
): (Placement, number, number)
	local props = (parts.layout :: Node).props
	local nodes = sortedItems(parts)
	local horizontal = props.FillDirection.Value == FILL_HORIZONTAL
	local mainLimit = if horizontal then innerWidth else innerHeight
	local crossLimit = if horizontal then innerHeight else innerWidth
	local autoMain, autoCross = autoX, autoY
	if not horizontal then
		autoMain, autoCross = autoY, autoX
	end
	local gap = props.Padding.Scale * mainLimit + props.Padding.Offset * scale
	local mainFlex = (if horizontal then props.HorizontalFlex else props.VerticalFlex).Value
	local crossFlex = (if horizontal then props.VerticalFlex else props.HorizontalFlex).Value
	local mainFactor =
		ALIGNMENT_FACTOR[(if horizontal then props.HorizontalAlignment else props.VerticalAlignment).Value]
	local crossFactor =
		ALIGNMENT_FACTOR[(if horizontal then props.VerticalAlignment else props.HorizontalAlignment).Value]

	local function measureItem(item: ListItem, forcedMain: number?, forcedCross: number?)
		local width, height = measure(
			item.node,
			innerWidth,
			innerHeight,
			scale,
			if horizontal then forcedMain else forcedCross,
			if horizontal then forcedCross else forcedMain
		)
		item.main = if horizontal then width else height
		item.cross = if horizontal then height else width
	end

	-- Break into lines.
	local lines: { { ListItem } } = {}
	local lineLength = 0
	for _, node in nodes do
		local grow, shrink, lineAlignment = flexOf(node, mainFlex == FLEX_FILL)
		local item: ListItem =
			{ node = node, main = 0, cross = 0, grow = grow, shrink = shrink, lineAlignment = lineAlignment }
		measureItem(item)
		local line = lines[#lines]
		if
			not line
			or (props.Wraps and not autoMain and lineLength + gap + item.main > mainLimit + TOLERANCE)
		then
			table.insert(lines, { item })
			lineLength = item.main
		else
			table.insert(line, item)
			lineLength += gap + item.main
		end
	end

	-- Flex along each line, then see how thick the lines are.
	local thickness: { number } = {}
	local totalCross = math.max(0, #lines - 1) * gap
	for index, line in lines do
		local length = (#line - 1) * gap
		for _, item in line do
			length += item.main
		end
		if not autoMain and flexLine(line, mainLimit - length, scale, horizontal) then
			for _, item in line do
				measureItem(item, item.main)
			end
		end
		local thickest = 0
		for _, item in line do
			thickest = math.max(thickest, item.cross)
		end
		thickness[index] = thickest
		totalCross += thickest
	end

	local freeCross = if autoCross then 0 else crossLimit - totalCross
	local lineGap = gap
	local crossStart = freeCross * crossFactor
	if crossFlex == FLEX_FILL then
		if freeCross > 0 then
			for index in thickness do
				thickness[index] += freeCross / #lines
			end
			totalCross += freeCross
		end
		crossStart = 0
	elseif crossFlex ~= FLEX_NONE and freeCross > 0 then
		local count = #lines
		if crossFlex == FLEX_AROUND then
			crossStart = freeCross / count / 2
			lineGap += freeCross / count
		elseif crossFlex == FLEX_EVENLY then
			crossStart = freeCross / (count + 1)
			lineGap += crossStart
		else
			crossStart = 0
			lineGap += if count > 1 then freeCross / (count - 1) else 0
		end
		totalCross += freeCross
	end

	local result: Placement = { x = {}, y = {}, width = {}, height = {} }
	local totalMain = 0
	local crossPosition = crossStart
	local count = 0
	for index, line in lines do
		local length = (#line - 1) * gap
		for _, item in line do
			length += item.main
		end
		local free = if autoMain then 0 else mainLimit - length
		local position = free * mainFactor
		local itemGap = gap
		if free > 0 and (mainFlex == FLEX_AROUND or mainFlex == FLEX_BETWEEN or mainFlex == FLEX_EVENLY) then
			if mainFlex == FLEX_AROUND then
				position = free / #line / 2
				itemGap += free / #line
			elseif mainFlex == FLEX_EVENLY then
				position = free / (#line + 1)
				itemGap += position
			else
				position = 0
				itemGap += if #line > 1 then free / (#line - 1) else 0
			end
			length = mainLimit
		end
		totalMain = math.max(totalMain, length)
		for _, item in line do
			local alignment = item.lineAlignment
			if alignment == LINE_AUTOMATIC then
				alignment = props.ItemLineAlignment.Value
			end
			if alignment == LINE_STRETCH or (alignment == LINE_AUTOMATIC and crossFlex == FLEX_FILL) then
				measureItem(item, item.main, thickness[index])
			end
			local factor = LINE_FACTOR[alignment] or (if alignment == LINE_STRETCH then 0 else crossFactor)
			local across = crossPosition + (thickness[index] - item.cross) * factor
			count += 1
			result.x[count] = if horizontal then position else across
			result.y[count] = if horizontal then across else position
			result.width[count] = if horizontal then item.main else item.cross
			result.height[count] = if horizontal then item.cross else item.main
			position += item.main + itemGap
		end
		crossPosition += thickness[index] + lineGap
	end
	if horizontal then
		return result, totalMain, totalCross
	end
	return result, totalCross, totalMain
end

----------------------------------------------------------------------------------------------------------------------
-- UIGridLayout

local function placeGrid(
	parts: Parts,
	innerWidth: number,
	innerHeight: number,
	scale: number,
	autoX: boolean,
	autoY: boolean
): (Placement, number, number)
	local layout = parts.layout :: Node
	local props = layout.props
	local nodes = sortedItems(parts)
	local cell, padding = props.CellSize, props.CellPadding
	local cellWidth = math.max(0, cell.X.Scale * innerWidth + cell.X.Offset * scale)
	local cellHeight = math.max(0, cell.Y.Scale * innerHeight + cell.Y.Offset * scale)
	local gapX = padding.X.Scale * innerWidth + padding.X.Offset * scale
	local gapY = padding.Y.Scale * innerHeight + padding.Y.Offset * scale
	local horizontal = props.FillDirection.Value == FILL_HORIZONTAL

	local function cellsThatFit(limit: number, size: number, gap: number, isAutomatic: boolean): number
		if isAutomatic or size + gap <= 0 then
			return HUGE
		end
		return math.max(1, math.floor((limit + gap + TOLERANCE) / (size + gap)))
	end
	local perLine = if horizontal
		then cellsThatFit(innerWidth, cellWidth, gapX, autoX)
		else cellsThatFit(innerHeight, cellHeight, gapY, autoY)
	if props.FillDirectionMaxCells > 0 then
		perLine = math.min(perLine, props.FillDirectionMaxCells)
	end
	perLine = math.max(1, math.min(perLine, #nodes))
	local lineCount = math.ceil(#nodes / perLine)
	local columns = if horizontal then perLine else lineCount
	local rows = if horizontal then lineCount else perLine
	local totalWidth = if #nodes == 0 then 0 else columns * cellWidth + (columns - 1) * gapX
	local totalHeight = if #nodes == 0 then 0 else rows * cellHeight + (rows - 1) * gapY
	local factorX = ALIGNMENT_FACTOR[props.HorizontalAlignment.Value]
	local factorY = ALIGNMENT_FACTOR[props.VerticalAlignment.Value]
	local corner = props.StartCorner.Value -- TopLeft 0, TopRight 1, BottomLeft 2, BottomRight 3
	local fromRight = corner == 1 or corner == 3
	local fromBottom = corner >= 2

	local result: Placement = { x = {}, y = {}, width = {}, height = {} }
	for index, node in nodes do
		local along = (index - 1) % perLine
		local line = (index - 1) // perLine
		local inLine = math.min(perLine, #nodes - line * perLine) -- the last line may be shorter
		local column, row = along, line
		local lineWidth, lineHeight = inLine * cellWidth + (inLine - 1) * gapX, totalHeight
		if not horizontal then
			column, row = line, along
			lineWidth, lineHeight = totalWidth, inLine * cellHeight + (inLine - 1) * gapY
		end
		local left = column * (cellWidth + gapX)
		local top = row * (cellHeight + gapY)
		if fromRight then
			left = lineWidth - left - cellWidth
		end
		if fromBottom then
			top = lineHeight - top - cellHeight
		end
		local ownScale = scaleOf(node)
		local width, height =
			measure(node, innerWidth, innerHeight, scale, cellWidth * ownScale, cellHeight * ownScale)
		-- A constraint can make an element smaller than its cell.
		result.x[index] = (if autoX then 0 else innerWidth - lineWidth) * factorX
			+ left
			+ math.max(0, cellWidth - width) * factorX
		result.y[index] = (if autoY then 0 else innerHeight - lineHeight) * factorY
			+ top
			+ math.max(0, cellHeight - height) * factorY
		result.width[index] = width
		result.height[index] = height
	end
	layout.gridInfo = { columns = columns, rows = rows, cellWidth = cellWidth, cellHeight = cellHeight }
	return result, totalWidth, totalHeight
end

----------------------------------------------------------------------------------------------------------------------
-- UIPageLayout. layout.pagePosition is the page in the middle; it has a fraction while a page change is animated.

local function placePages(
	parts: Parts,
	innerWidth: number,
	innerHeight: number,
	scale: number
): (Placement, number, number)
	local layout = parts.layout :: Node
	local props = layout.props
	local nodes = sortedItems(parts)
	local horizontal = props.FillDirection.Value == FILL_HORIZONTAL
	local gap = props.Padding.Scale * (if horizontal then innerWidth else innerHeight)
		+ props.Padding.Offset * scale
	local factorX = ALIGNMENT_FACTOR[props.HorizontalAlignment.Value]
	local factorY = ALIGNMENT_FACTOR[props.VerticalAlignment.Value]
	local result: Placement = { x = {}, y = {}, width = {}, height = {} }
	local starts: { number } = {}
	local position = 0
	local thickest = 0
	for index, node in nodes do
		local width, height = measure(node, innerWidth, innerHeight, scale)
		result.width[index], result.height[index] = width, height
		result.x[index], result.y[index] = (innerWidth - width) * factorX, (innerHeight - height) * factorY
		starts[index] = position
		position += (if horizontal then width else height) + gap
		thickest = math.max(thickest, if horizontal then height else width)
	end
	if #nodes > 0 then
		local current = math.clamp(layout.pagePosition or 1, 1, #nodes)
		local whole = math.floor(current)
		local nextStart = starts[math.min(whole + 1, #nodes)]
		local shift = starts[whole] + (nextStart - starts[whole]) * (current - whole)
		for index in nodes do
			if horizontal then
				result.x[index] += starts[index] - shift
			else
				result.y[index] += starts[index] - shift
			end
		end
	end
	local length = math.max(0, position - gap)
	if horizontal then
		return result, length, thickest
	end
	return result, thickest, length
end

local function placeByLayout(
	parts: Parts,
	innerWidth: number,
	innerHeight: number,
	scale: number,
	autoX: boolean,
	autoY: boolean
): (Placement, number, number)
	local className = (parts.layout :: Node).className
	if className == "UIListLayout" then
		return placeList(parts, innerWidth, innerHeight, scale, autoX, autoY)
	elseif className == "UIGridLayout" then
		return placeGrid(parts, innerWidth, innerHeight, scale, autoX, autoY)
	end
	return placePages(parts, innerWidth, innerHeight, scale)
end

----------------------------------------------------------------------------------------------------------------------
-- Sizes

-- Where the right and bottom edges of freely placed children end up, relative to the content corner.
local function freeExtent(
	items: { Node },
	innerWidth: number,
	innerHeight: number,
	scale: number
): (number, number)
	local right, bottom = 0, 0
	for _, item in items do
		local props = item.props
		if props.Visible then
			local width, height = measure(item, innerWidth, innerHeight, scale)
			local position, anchor = props.Position, props.AnchorPoint
			right = math.max(
				right,
				position.X.Scale * innerWidth + position.X.Offset * scale + (1 - anchor.X) * width
			)
			bottom = math.max(
				bottom,
				position.Y.Scale * innerHeight + position.Y.Offset * scale + (1 - anchor.Y) * height
			)
		end
	end
	return right, bottom
end

-- Room the content of a node needs, without its padding.
local function contentExtent(
	node: Node,
	parts: Parts,
	innerWidth: number,
	innerHeight: number,
	scale: number,
	autoX: boolean,
	autoY: boolean,
	wrapWidth: number
): (number, number)
	local width, height
	if parts.layout then
		local _
		_, width, height = placeByLayout(parts, innerWidth, innerHeight, scale, autoX, autoY)
	else
		width, height = freeExtent(parts.items, innerWidth, innerHeight, scale)
	end
	if parts.loose then
		local looseWidth, looseHeight = freeExtent(parts.loose, innerWidth, innerHeight, scale)
		width, height = math.max(width, looseWidth), math.max(height, looseHeight)
	end
	if TEXT_OBJECTS[node.className] then
		local textWidth, textHeight = textExtent(node, parts, scale, wrapWidth)
		width, height = math.max(width, textWidth), math.max(height, textHeight)
	end
	return width, height
end

local function computeSize(
	node: Node,
	parentWidth: number,
	parentHeight: number,
	parentScale: number,
	forcedWidth: number?,
	forcedHeight: number?
): (number, number)
	local props = node.props
	local parts = partsOf(node)
	local ownScale = scaleOf(node)
	local scale = parentScale * ownScale
	local size = props.Size
	local relativeTo = props.SizeConstraint.Value -- RelativeXY 0, RelativeXX 1, RelativeYY 2
	local basisX = if relativeTo == 2 then parentHeight else parentWidth
	local basisY = if relativeTo == 1 then parentWidth else parentHeight
	local width = forcedWidth or (size.X.Scale * basisX + size.X.Offset * parentScale) * ownScale
	local height = forcedHeight or (size.Y.Scale * basisY + size.Y.Offset * parentScale) * ownScale
	local minWidth, maxWidth, minHeight, maxHeight = limitsOf(parts, scale)
	width = math.clamp(width, minWidth, maxWidth)
	height = math.clamp(height, minHeight, maxHeight)

	local automatic = props.AutomaticSize.Value
	if automatic ~= 0 and node.className ~= "ScrollingFrame" then
		if (automatic == AUTO_X or automatic == AUTO_XY) and not forcedWidth then
			local left, right, top, bottom = paddingOf(parts, width, height, scale)
			-- Wrapped text may use the width of the parent before it starts a new line.
			local room = math.min(maxWidth, if parentWidth > 0 then math.max(parentWidth, width) else HUGE)
			local needed = contentExtent(
				node,
				parts,
				math.max(0, width - left - right),
				math.max(0, height - top - bottom),
				scale,
				true,
				automatic == AUTO_XY,
				math.max(0, room - left - right)
			)
			width = math.clamp(math.max(width, needed + left + right), minWidth, maxWidth)
		end
		if (automatic == AUTO_Y or automatic == AUTO_XY) and not forcedHeight then
			local left, right, top, bottom = paddingOf(parts, width, height, scale)
			local innerWidth = math.max(0, width - left - right)
			local _, needed = contentExtent(
				node,
				parts,
				innerWidth,
				math.max(0, height - top - bottom),
				scale,
				false,
				true,
				innerWidth
			)
			height = math.clamp(math.max(height, needed + top + bottom), minHeight, maxHeight)
		end
	end

	if parts.aspect then
		local aspect = parts.aspect.props
		local ratio = aspect.AspectRatio
		if aspect.AspectType.Value == 0 then -- FitWithinMaxSize
			if width > height * ratio then
				width = height * ratio
			else
				height = width / ratio
			end
		else -- ScaleWithParentSize: one side follows the other, up to the size of the parent
			if aspect.DominantAxis.Value == 0 then
				height = width / ratio
			else
				width = height * ratio
			end
			local tooBig = math.max(
				if parentWidth > 0 then width / parentWidth else 0,
				if parentHeight > 0 then height / parentHeight else 0
			)
			if tooBig > 1 then
				width, height = width / tooBig, height / tooBig
			end
		end
	end
	return math.max(0, width), math.max(0, height)
end

-- Size of a node inside a parent whose content area is parentWidth x parentHeight. Forced sizes come from layouts and
-- replace the Size property; constraints still apply to them.
-- The same question is asked several times per pass (automatic sizes nest), so answers are kept until something changes.
local MEASURE_FIELDS = 7
local MEASURE_SLOTS = 4
function measure(node, parentWidth, parentHeight, parentScale, forcedWidth, forcedHeight)
	local memory: { number } = node.measured
	local wantedWidth, wantedHeight = forcedWidth or -1, forcedHeight or -1
	if not memory then
		memory = { 0 }
		node.measured = memory
	end
	for slot = 0, math.min(memory[1], MEASURE_SLOTS) - 1 do
		local base = 1 + slot * MEASURE_FIELDS
		if
			memory[base + 1] == parentWidth
			and memory[base + 2] == parentHeight
			and memory[base + 3] == parentScale
			and memory[base + 4] == wantedWidth
			and memory[base + 5] == wantedHeight
		then
			return memory[base + 6], memory[base + 7]
		end
	end
	local width, height = computeSize(node, parentWidth, parentHeight, parentScale, forcedWidth, forcedHeight)
	local base = 1 + (memory[1] % MEASURE_SLOTS) * MEASURE_FIELDS
	memory[1] += 1
	memory[base + 1] = parentWidth
	memory[base + 2] = parentHeight
	memory[base + 3] = parentScale
	memory[base + 4] = wantedWidth
	memory[base + 5] = wantedHeight
	memory[base + 6] = width
	memory[base + 7] = height
	return width, height
end

----------------------------------------------------------------------------------------------------------------------
-- Positions

-- The scrollable canvas. Bars take room only when the inset properties say so, and showing one bar can make the
-- other one necessary, hence the second round.
local function scrollOf(
	node: Node,
	parts: Parts,
	x: number,
	y: number,
	width: number,
	height: number,
	scale: number
): Scroll
	local props = node.props
	local thickness = props.ScrollBarThickness * scale
	local direction = props.ScrollingDirection.Value -- X 1, Y 2, XY 4
	local verticalInset = props.VerticalScrollBarInset.Value -- None 0, ScrollBar 1, Always 2
	local horizontalInset = props.HorizontalScrollBarInset.Value
	local automatic = props.AutomaticCanvasSize.Value
	local canvasWidth = props.CanvasSize.X.Scale * width + props.CanvasSize.X.Offset * scale
	local canvasHeight = props.CanvasSize.Y.Scale * height + props.CanvasSize.Y.Offset * scale
	local windowWidth, windowHeight = width, height
	local showsVertical, showsHorizontal = false, false
	for _ = 1, 2 do
		windowWidth = width
			- (if verticalInset == 2 or (verticalInset == 1 and showsVertical) then thickness else 0)
		windowHeight = height
			- (if horizontalInset == 2 or (horizontalInset == 1 and showsHorizontal) then thickness else 0)
		if automatic ~= 0 then
			local left, right, top, bottom = paddingOf(parts, windowWidth, windowHeight, scale)
			local innerWidth = math.max(0, windowWidth - left - right)
			local neededWidth, neededHeight = contentExtent(
				node,
				parts,
				innerWidth,
				math.max(0, windowHeight - top - bottom),
				scale,
				automatic == AUTO_X or automatic == AUTO_XY,
				automatic == AUTO_Y or automatic == AUTO_XY,
				innerWidth
			)
			if automatic ~= AUTO_Y then
				canvasWidth = math.max(canvasWidth, neededWidth + left + right)
			end
			if automatic ~= AUTO_X then
				canvasHeight = math.max(canvasHeight, neededHeight + top + bottom)
			end
		end
		showsVertical = direction ~= 1 and canvasHeight > windowHeight + TOLERANCE
		showsHorizontal = direction ~= 2 and canvasWidth > windowWidth + TOLERANCE
	end
	canvasWidth = math.max(canvasWidth, windowWidth)
	canvasHeight = math.max(canvasHeight, windowHeight)
	local barIsLeft = props.VerticalScrollBarPosition.Value == 1
	return {
		windowX = if barIsLeft then x + width - windowWidth else x,
		windowY = y,
		windowWidth = windowWidth,
		windowHeight = windowHeight,
		canvasWidth = canvasWidth,
		canvasHeight = canvasHeight,
		offsetX = math.clamp(props.CanvasPosition.X, 0, canvasWidth - windowWidth),
		offsetY = math.clamp(props.CanvasPosition.Y, 0, canvasHeight - windowHeight),
		barThickness = thickness,
		showsVerticalBar = showsVertical and props.ScrollingEnabled and thickness > 0,
		showsHorizontalBar = showsHorizontal and props.ScrollingEnabled and thickness > 0,
	}
end

local function newBox(): Box
	return {
		x = 0,
		y = 0,
		width = 0,
		height = 0,
		rotation = 0,
		scale = 1,
		clipLeft = -HUGE,
		clipTop = -HUGE,
		clipRight = HUGE,
		clipBottom = HUGE,
		contentX = 0,
		contentY = 0,
		contentWidth = 0,
		contentHeight = 0,
	}
end

type Moved = (node: Node, sizeChanged: boolean, positionChanged: boolean, rotationChanged: boolean) -> ()

local onMoved: Moved?
local onContentSize: ((layout: Node) -> ())?

local arrangeChildren: (node: Node, parts: Parts, box: Box) -> ()

local function arrange(
	node: Node,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	scale: number,
	clipLeft: number,
	clipTop: number,
	clipRight: number,
	clipBottom: number
)
	local box: Box = node.box
	if not box then
		box = newBox()
		node.box = box
	elseif
		node.clean
		and box.x == x
		and box.y == y
		and box.width == width
		and box.height == height
		and box.rotation == rotation
		and box.scale == scale
		and box.clipLeft == clipLeft
		and box.clipTop == clipTop
		and box.clipRight == clipRight
		and box.clipBottom == clipBottom
	then
		return
	end
	local sizeChanged = box.width ~= width or box.height ~= height
	local positionChanged = box.x ~= x or box.y ~= y
	local rotationChanged = box.rotation ~= rotation
	box.x, box.y, box.width, box.height = x, y, width, height
	box.rotation, box.scale = rotation, scale
	box.clipLeft, box.clipTop, box.clipRight, box.clipBottom = clipLeft, clipTop, clipRight, clipBottom
	node.textLayout = nil

	local parts = partsOf(node)
	local canvasX, canvasY, canvasWidth, canvasHeight = x, y, width, height
	if node.className == "ScrollingFrame" then
		local scroll = scrollOf(node, parts, x, y, width, height, scale)
		box.scroll = scroll
		canvasX, canvasY = scroll.windowX - scroll.offsetX, scroll.windowY - scroll.offsetY
		canvasWidth, canvasHeight = scroll.canvasWidth, scroll.canvasHeight
	end
	local left, right, top, bottom = paddingOf(parts, canvasWidth, canvasHeight, scale)
	box.contentX, box.contentY = canvasX + left, canvasY + top
	box.contentWidth = math.max(0, canvasWidth - left - right)
	box.contentHeight = math.max(0, canvasHeight - top - bottom)

	arrangeChildren(node, parts, box)
	node.clean = true
	if onMoved and (sizeChanged or positionChanged or rotationChanged) then
		onMoved(node, sizeChanged, positionChanged, rotationChanged)
	end
end

function arrangeChildren(node: Node, parts: Parts, box: Box)
	local scale = box.scale
	local innerWidth, innerHeight = box.contentWidth, box.contentHeight
	local clipLeft, clipTop, clipRight, clipBottom = box.clipLeft, box.clipTop, box.clipRight, box.clipBottom
	-- A rotated container cannot clip, except a CanvasGroup (its own drawing takes care of that).
	local clips = node.className == "ScrollingFrame"
		or node.className == "CanvasGroup"
		or node.props.ClipsDescendants
	if clips and box.rotation == 0 then
		local scroll = box.scroll
		local clipX, clipY = if scroll then scroll.windowX else box.x, box.y
		clipLeft = math.max(clipLeft, clipX)
		clipTop = math.max(clipTop, clipY)
		clipRight = math.min(clipRight, clipX + (if scroll then scroll.windowWidth else box.width))
		clipBottom = math.min(clipBottom, clipY + (if scroll then scroll.windowHeight else box.height))
	end

	local rotation = box.rotation
	local cosine, sine = 1, 0
	if rotation ~= 0 then
		cosine, sine = math.cos(math.rad(rotation)), math.sin(math.rad(rotation))
	end
	local centerX, centerY = box.x + box.width / 2, box.y + box.height / 2

	local function place(
		child: Node,
		left: number,
		top: number,
		width: number,
		height: number,
		ownRotation: number
	)
		local childX, childY = box.contentX + left, box.contentY + top
		if rotation ~= 0 then
			-- Children turn around the middle of the parent together with it.
			local offsetX, offsetY = childX + width / 2 - centerX, childY + height / 2 - centerY
			childX = centerX + offsetX * cosine - offsetY * sine - width / 2
			childY = centerY + offsetX * sine + offsetY * cosine - height / 2
		end
		arrange(
			child,
			childX,
			childY,
			width,
			height,
			rotation + ownRotation,
			scale * scaleOf(child),
			clipLeft,
			clipTop,
			clipRight,
			clipBottom
		)
	end

	local function placeFreely(child: Node)
		local props = child.props
		local width, height = measure(child, innerWidth, innerHeight, scale)
		local position, anchor = props.Position, props.AnchorPoint
		place(
			child,
			position.X.Scale * innerWidth + position.X.Offset * scale - anchor.X * width,
			position.Y.Scale * innerHeight + position.Y.Offset * scale - anchor.Y * height,
			width,
			height,
			props.Rotation
		)
	end

	local layout = parts.layout
	if layout then
		local placement, contentWidth, contentHeight =
			placeByLayout(parts, innerWidth, innerHeight, scale, false, false)
		-- Layouts take over position and rotation of what they place.
		for index, child in sortedItems(parts) do
			place(
				child,
				placement.x[index],
				placement.y[index],
				placement.width[index],
				placement.height[index],
				0
			)
		end
		for _, child in parts.items do
			if not child.props.Visible then
				placeFreely(child)
			end
		end
		local old = layout.contentSize
		if not old or old.width ~= contentWidth or old.height ~= contentHeight then
			layout.contentSize = { width = contentWidth, height = contentHeight }
			if onContentSize then
				onContentSize(layout)
			end
		end
	else
		for _, child in parts.items do
			placeFreely(child)
		end
	end
	if parts.loose then
		for _, child in parts.loose do
			placeFreely(child)
		end
	end
end

----------------------------------------------------------------------------------------------------------------------
-- Interface

local function isInterface(className: string): boolean
	return GUI_OBJECTS[className] or LAYER_COLLECTORS[className] or false
end

-- Marks a node and everything above it as out of date. Call it after any change that can move something.
function Layout.invalidate(node: Node)
	local current = node
	while current do
		if isInterface(current.className) then
			current.parts = nil
			if current.clean == false and current ~= node then
				return -- everything further up is marked already
			end
			current.clean = false
			current.measured = nil
			current.textLayout = nil
			current.order = nil -- drawing order, kept by whoever paints
		end
		current = current.parent
	end
end

-- Marks a root and everything in it: something changed that all texts depend on.
function Layout.invalidateAll(root: Node)
	if isInterface(root.className) then
		root.clean = false
		root.measured = nil
		root.textLayout = nil
	end
	for _, child in root.children do
		Layout.invalidateAll(child)
	end
end

-- Lays out a ScreenGui (or any other root) whose area is the given rectangle; nothing outside the clip edges shows.
-- root.textFactor enlarges every text (GuiService.PreferredTextSize).
-- listeners.moved(node, sizeChanged, positionChanged, rotationChanged) and listeners.contentSize(layout) are told about
-- every result that changed.
function Layout.solve(
	root: Node,
	x: number,
	y: number,
	width: number,
	height: number,
	clipLeft: number,
	clipTop: number,
	clipRight: number,
	clipBottom: number,
	listeners: { moved: Moved, contentSize: (layout: Node) -> () }?
)
	textFactor = root.textFactor or 1
	onMoved = if listeners then listeners.moved else nil
	onContentSize = if listeners then listeners.contentSize else nil
	arrange(root, x, y, width, height, 0, scaleOf(root), clipLeft, clipTop, clipRight, clipBottom)
	onMoved, onContentSize = nil, nil
end

export type TextLayout = {
	prepared: any,
	settings: any,
	size: number, -- TextSize in use, in pixels (after TextScaled and UIScale)
	width: number, -- TextBounds
	height: number,
	fits: boolean,
	splitWord: boolean, -- a word is longer than a line and was cut in two
}

-- The text of a placed TextLabel, TextButton or TextBox.
function Layout.textOf(node: Node): TextLayout
	if node.textLayout then
		return node.textLayout
	end
	local props, box = node.props, node.box
	local parts = partsOf(node)
	local prepared = preparedText(node)
	local wraps = props.TextWrapped or props.TextScaled
	local settings = {
		size = textSizeOf(node, parts, box.scale),
		zoom = if props.TextScaled then box.scale else box.scale * textFactor,
		lineHeight = props.LineHeight,
		wrapWidth = if wraps then box.contentWidth else HUGE,
	}
	if props.TextScaled then
		local minSize, maxSize = 1, HUGE
		if parts.textLimits then
			minSize = parts.textLimits.props.MinTextSize * box.scale
			maxSize = parts.textLimits.props.MaxTextSize * box.scale
		end
		settings.size = Text.scaledSize(prepared, settings, box.contentHeight, minSize, maxSize)
	end
	local width, height, splitWord = Text.measure(prepared, settings)
	local result: TextLayout = {
		prepared = prepared,
		settings = settings,
		size = settings.size,
		width = math.ceil(width - TOLERANCE),
		height = math.ceil(height - TOLERANCE),
		fits = width <= box.contentWidth + 0.5 and height <= box.contentHeight + 0.5,
		splitWord = splitWord,
	}
	node.textLayout = result
	return result
end

return Layout
