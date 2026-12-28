--!strict
-- What is drawn on top of what, which element is under a point, and a description of the whole picture for
-- tools/render/gui.mjs. Works on nodes that Layout has already placed.

local Text, Layout = ...

type Node = any
type Box = any -- Layout.Box

-- The contents of a CanvasGroup are drawn together, so they stay together in the order too.
export type Entry = { node: Node, children: { Entry }? }

local Paint = {}

local ZINDEX_GLOBAL = 0

----------------------------------------------------------------------------------------------------------------------
-- Order

local function childrenOf(node: Node): { Node }
	local parts = Layout.partsOf(node)
	if not parts.loose then
		return parts.items
	end
	local all = table.clone(parts.items)
	table.move(parts.loose, 1, #parts.loose, #all + 1, all)
	return all
end

local function byZIndex(nodes: { Node }): { Node }
	local sorted = true
	for index = 2, #nodes do
		sorted = sorted and nodes[index - 1].props.ZIndex <= nodes[index].props.ZIndex
	end
	if sorted then
		return nodes
	end
	local rank: { [Node]: number } = {}
	for index, node in nodes do
		rank[node] = index
	end
	local result = table.clone(nodes)
	table.sort(result, function(a, b)
		local first, second = a.props.ZIndex, b.props.ZIndex
		if first ~= second then
			return first < second
		end
		return rank[a] < rank[b]
	end)
	return result
end

local function addSiblings(parent: Node, list: { Entry })
	for _, child in byZIndex(childrenOf(parent)) do
		if child.props.Visible then
			local entry: Entry = { node = child }
			table.insert(list, entry)
			if child.className == "CanvasGroup" then
				entry.children = {}
				addSiblings(child, entry.children :: { Entry })
			else
				addSiblings(child, list)
			end
		end
	end
end

local function collectVisible(parent: Node, list: { Node })
	for _, child in childrenOf(parent) do
		if child.props.Visible then
			table.insert(list, child)
			if child.className ~= "CanvasGroup" then
				collectVisible(child, list)
			end
		end
	end
end

local function addGlobally(parent: Node, list: { Entry })
	local nodes: { Node } = {}
	collectVisible(parent, nodes)
	for _, node in byZIndex(nodes) do
		local entry: Entry = { node = node }
		table.insert(list, entry)
		if node.className == "CanvasGroup" then
			entry.children = {}
			addGlobally(node, entry.children :: { Entry })
		end
	end
end

-- Visible elements of a ScreenGui (or other root), first drawn first.
function Paint.order(root: Node): { Entry }
	local list: { Entry } = {}
	if root.props.ZIndexBehavior.Value == ZINDEX_GLOBAL then
		addGlobally(root, list)
	else
		addSiblings(root, list)
	end
	return list
end

----------------------------------------------------------------------------------------------------------------------
-- Points

local function findModifier(node: Node, className: string): Node?
	for _, child in node.children do
		if child.className == className then
			return child
		end
	end
	return nil
end

-- TextXAlignment and TextYAlignment by number: how much of the free space lies left of and above the text.
local ALIGN_X = { [0] = 0, 1, 0.5 }
local ALIGN_Y = { [0] = 0, 0.5, 1 }

-- The rectangle that the letters of a placed text object fill: x, y, width, height.
function Paint.textArea(node: Node): (number, number, number, number)
	local props, box, layout = node.props, node.box, Layout.textOf(node)
	local x = box.contentX + (box.contentWidth - layout.width) * ALIGN_X[props.TextXAlignment.Value]
	local y = box.contentY + (box.contentHeight - layout.height) * ALIGN_Y[props.TextYAlignment.Value]
	return x, y, layout.width, layout.height
end

-- Radii in pixels: top left, top right, bottom right, bottom left.
local function cornersOf(node: Node, box: Box): { number }?
	local corner = findModifier(node, "UICorner")
	if not corner or node.className == "ScrollingFrame" then
		return nil
	end
	local shorter = math.min(box.width, box.height)
	local radii = {}
	for index, name in { "TopLeftRadius", "TopRightRadius", "BottomRightRadius", "BottomLeftRadius" } do
		local radius = corner.props[name]
		radii[index] = math.clamp(radius.Scale * shorter + radius.Offset * box.scale, 0, shorter / 2)
	end
	return radii
end

-- The point in the unrotated coordinates of the box, relative to its top left corner.
local function toLocal(box: Box, x: number, y: number): (number, number)
	local offsetX, offsetY = x - (box.x + box.width / 2), y - (box.y + box.height / 2)
	if box.rotation ~= 0 then
		local cosine, sine = math.cos(math.rad(box.rotation)), math.sin(math.rad(box.rotation))
		offsetX, offsetY = offsetX * cosine + offsetY * sine, offsetY * cosine - offsetX * sine
	end
	return offsetX + box.width / 2, offsetY + box.height / 2
end

-- Whether the point is on the node, taking clipping, rotation and round corners into account.
function Paint.contains(node: Node, x: number, y: number): boolean
	local box: Box = node.box
	if not box or x < box.clipLeft or x >= box.clipRight or y < box.clipTop or y >= box.clipBottom then
		return false
	end
	local localX, localY = toLocal(box, x, y)
	if localX < 0 or localY < 0 or localX >= box.width or localY >= box.height then
		return false
	end
	local radii = cornersOf(node, box)
	if not radii then
		return true
	end
	local isLeft, isTop = localX < box.width / 2, localY < box.height / 2
	local radius = if isTop
		then (if isLeft then radii[1] else radii[2])
		else (if isLeft then radii[4] else radii[3])
	local insideX = radius - (if isLeft then localX else box.width - localX)
	local insideY = radius - (if isTop then localY else box.height - localY)
	return insideX <= 0 or insideY <= 0 or insideX * insideX + insideY * insideY <= radius * radius
end

-- Adds everything under the point to the list, topmost first.
function Paint.collectAt(entries: { Entry }, x: number, y: number, into: { Node })
	for index = #entries, 1, -1 do
		local entry = entries[index]
		if entry.children then
			Paint.collectAt(entry.children, x, y, into)
		end
		if Paint.contains(entry.node, x, y) then
			table.insert(into, entry.node)
		end
	end
end

----------------------------------------------------------------------------------------------------------------------
-- Description for the renderer. Positions are screen pixels: absolute coordinates plus the given shift.

local GUI_STATE_HOVER, GUI_STATE_PRESS = 1, 2
local ENUM_NAMES = {
	scaleType = { [0] = "Stretch", "Slice", "Tile", "Fit", "Crop" },
	join = { [0] = "Round", "Bevel", "Miter" },
	strokePosition = { [0] = "Outer", "Center", "Inner" },
	truncate = { [0] = "None", "AtEnd", "SplitWord" },
	gradientType = { [0] = "Linear", "Radial", "Conical", "Elliptical" },
	tileMode = { [0] = "Clamp", "Repeat", "Mirror" },
	borderMode = { [0] = "Outline", "Middle", "Inset" },
}

local function hex(color: any): string
	return string.format(
		"#%02x%02x%02x",
		math.clamp(math.round(color.R * 255), 0, 255),
		math.clamp(math.round(color.G * 255), 0, 255),
		math.clamp(math.round(color.B * 255), 0, 255)
	)
end

local function hexOfMarkup(color: { number }): string
	return hex({ R = color[1], G = color[2], B = color[3] })
end

local function darker(color: any): any
	return { R = color.R * 0.7, G = color.G * 0.7, B = color.B * 0.7 }
end

local function gradientOf(node: Node): any
	local gradient = findModifier(node, "UIGradient")
	if not gradient or not gradient.props.Enabled then
		return nil
	end
	local props = gradient.props
	local colors, transparencies = {}, {}
	for index, keypoint in props.Color.Keypoints do
		colors[index] = { keypoint.Time, hex(keypoint.Value) }
	end
	for index, keypoint in props.Transparency.Keypoints do
		transparencies[index] = { keypoint.Time, keypoint.Value }
	end
	return {
		colors = colors,
		transparencies = transparencies,
		rotation = props.Rotation,
		offset = { props.Offset.X, props.Offset.Y },
		scale = props.Scale,
		type = ENUM_NAMES.gradientType[props.Type.Value],
		tile = ENUM_NAMES.tileMode[props.TileMode.Value],
	}
end

local function strokesOf(node: Node, box: Box, textSize: number?): ({ any }, { any })
	local borders, glyphs = {}, {}
	for _, child in node.children do
		if child.className == "UIStroke" and child.props.Enabled then
			local props = child.props
			local onText = textSize ~= nil and props.ApplyStrokeMode.Value == 0
			local shorter = math.min(box.width, box.height)
			local thickness = props.Thickness * box.scale
			if props.StrokeSizingMode.Value == 1 then
				thickness = props.Thickness * (if onText then textSize :: number else shorter)
			end
			local stroke = {
				color = hex(props.Color),
				transparency = props.Transparency,
				thickness = thickness,
				position = ENUM_NAMES.strokePosition[props.BorderStrokePosition.Value],
				offset = props.BorderOffset.Scale * shorter + props.BorderOffset.Offset * box.scale,
				join = ENUM_NAMES.join[props.LineJoinMode.Value],
				gradient = gradientOf(child),
				zIndex = props.ZIndex,
			}
			if thickness > 0 and props.Transparency < 1 then
				table.insert(if onText then glyphs else borders, stroke)
			end
		end
	end
	local function lowerFirst(a, b)
		return a.zIndex < b.zIndex
	end
	table.sort(borders, lowerFirst)
	table.sort(glyphs, lowerFirst)
	return borders, glyphs
end

local function shadowsOf(node: Node, box: Box): { any }
	local shadows = {}
	for _, child in node.children do
		if child.className == "UIShadow" and child.props.Enabled then
			local props = child.props
			local shorter = math.min(box.width, box.height)
			table.insert(shadows, {
				color = hex(props.Color),
				transparency = props.Transparency,
				blur = math.max(0, props.BlurRadius.Scale * shorter + props.BlurRadius.Offset * box.scale),
				offset = {
					props.Offset.X.Scale * box.width + props.Offset.X.Offset * box.scale,
					props.Offset.Y.Scale * box.height + props.Offset.Y.Offset * box.scale,
				},
				spread = {
					props.Spread.X.Scale * box.width + props.Spread.X.Offset * box.scale,
					props.Spread.Y.Scale * box.height + props.Spread.Y.Offset * box.scale,
				},
				inset = props.Inset,
				onText = props.Mode.Value == 1,
				behindParent = props.ShowBehindParent,
				gradient = gradientOf(child),
				zIndex = props.ZIndex,
			})
		end
	end
	table.sort(shadows, function(a, b)
		return a.zIndex < b.zIndex
	end)
	return shadows
end

local function describeStrokeMarkup(stroke: any): any
	if not stroke then
		return nil
	end
	return {
		color = hexOfMarkup(stroke.color or { 0, 0, 0 }),
		transparency = stroke.transparency or 0,
		thickness = stroke.thickness or 1,
		join = if stroke.joins == "miter"
			then "Miter"
			elseif stroke.joins == "bevel" then "Bevel"
			else "Round",
	}
end

-- X alignment is Left 0, Right 1, Center 2; Y alignment is Top 0, Center 1, Bottom 2.

local function textOf(node: Node, box: Box, shiftX: number, shiftY: number): any
	local props = node.props
	local layout = Layout.textOf(node)
	local lines = Text.lines(
		layout.prepared,
		layout.settings,
		box.contentWidth,
		box.contentHeight,
		ENUM_NAMES.truncate[props.TextTruncate.Value]
	)
	local bottom = if #lines > 0 then lines[#lines].top + lines[#lines].height else 0
	local top = box.contentY + (box.contentHeight - bottom) * ALIGN_Y[props.TextYAlignment.Value]
	local isPlaceholder = node.className == "TextBox" and props.Text == ""
	local baseColor = if isPlaceholder then props.PlaceholderColor3 else props.TextColor3
	local remaining = if props.MaxVisibleGraphemes >= 0 then props.MaxVisibleGraphemes else math.huge

	local described = {}
	for _, line in lines do
		local x = box.contentX + (box.contentWidth - line.width) * ALIGN_X[props.TextXAlignment.Value]
		local ascent = 0
		for _, piece in line.pieces do
			local size = (piece.style.fixedSize or 0) * layout.settings.zoom
			ascent = math.max(ascent, piece.style.face.ascent * (if size > 0 then size else layout.size))
		end
		local pieces = {}
		for _, piece in line.pieces do
			local style = piece.style
			local markup = style.markup
			local text = piece.text
			local length = utf8.len(text) or #text
			if length > remaining then
				text = string.sub(text, 1, (utf8.offset(text, remaining + 1) or 1) - 1)
			end
			remaining -= math.min(remaining, length)
			local lineSize = if style.fixedSize then style.fixedSize * layout.settings.zoom else layout.size
			table.insert(pieces, {
				text = text,
				x = x + shiftX,
				width = piece.width,
				family = style.face.family,
				weight = style.face.weight,
				italic = style.face.italic,
				fontSize = lineSize * style.sizeFactor * style.face.em, -- CSS pixels, not TextSize
				color = if markup.color then hexOfMarkup(markup.color) else hex(baseColor),
				transparency = math.max(markup.transparency or 0, props.TextTransparency),
				underline = markup.underline,
				strike = markup.strike,
				stroke = describeStrokeMarkup(markup.stroke),
				mark = if markup.mark
					then {
						color = hexOfMarkup(markup.mark.color or { 1, 1, 0 }),
						transparency = markup.mark.transparency or 0,
					}
					else nil,
			})
			x += piece.width
		end
		table.insert(described, {
			top = top + line.top + shiftY,
			height = line.height,
			baseline = top + line.top + ascent + shiftY,
			pieces = pieces,
		})
	end
	if #described == 0 or layout.prepared.content == "" then
		return nil
	end
	return {
		lines = described,
		strokeColor = hex(props.TextStrokeColor3),
		strokeTransparency = props.TextStrokeTransparency,
	}
end

local function imageOf(node: Node, box: Box, state: number): any
	local props = node.props
	local content = props.ImageContent
	if node.className == "ImageButton" then
		if state == GUI_STATE_PRESS and props.PressedImageContent.Uri then
			content = props.PressedImageContent
		elseif (state == GUI_STATE_HOVER or state == GUI_STATE_PRESS) and props.HoverImageContent.Uri then
			content = props.HoverImageContent
		end
	end
	local source = content.Uri or (if content.Object then content.Object.ClassName else "")
	if source == "" or props.ImageTransparency >= 1 then
		return nil
	end
	local slice = props.SliceCenter
	return {
		source = source,
		color = hex(props.ImageColor3),
		transparency = props.ImageTransparency,
		scaleType = ENUM_NAMES.scaleType[props.ScaleType.Value],
		slice = { slice.Min.X, slice.Min.Y, slice.Max.X, slice.Max.Y },
		sliceScale = props.SliceScale * box.scale,
		tile = {
			props.TileSize.X.Scale * box.width + props.TileSize.X.Offset * box.scale,
			props.TileSize.Y.Scale * box.height + props.TileSize.Y.Offset * box.scale,
		},
		rectOffset = { props.ImageRectOffset.X, props.ImageRectOffset.Y },
		rectSize = { props.ImageRectSize.X, props.ImageRectSize.Y },
		pixelated = props.ResampleMode.Value == 1,
	}
end

local function scrollBarsOf(node: Node, box: Box, shiftX: number, shiftY: number): any
	local scroll, props = box.scroll, node.props
	if not scroll or props.ScrollBarImageTransparency >= 1 then
		return nil
	end
	local bars = {}
	local thickness = scroll.barThickness
	if scroll.showsVerticalBar then
		local length = math.max(thickness, scroll.windowHeight * scroll.windowHeight / scroll.canvasHeight)
		local travel = scroll.windowHeight - length
		local position = scroll.offsetY / math.max(1, scroll.canvasHeight - scroll.windowHeight) * travel
		local isLeft = props.VerticalScrollBarPosition.Value == 1
		table.insert(bars, {
			x = (if isLeft then box.x else box.x + box.width - thickness) + shiftX,
			y = box.y + position + shiftY,
			width = thickness,
			height = length,
		})
	end
	if scroll.showsHorizontalBar then
		local length = math.max(thickness, scroll.windowWidth * scroll.windowWidth / scroll.canvasWidth)
		local travel = scroll.windowWidth - length
		local position = scroll.offsetX / math.max(1, scroll.canvasWidth - scroll.windowWidth) * travel
		table.insert(bars, {
			x = scroll.windowX + position + shiftX,
			y = box.y + box.height - thickness + shiftY,
			width = length,
			height = thickness,
		})
	end
	if #bars == 0 then
		return nil
	end
	return {
		bars = bars,
		color = hex(props.ScrollBarImageColor3),
		transparency = props.ScrollBarImageTransparency,
	}
end

local GRADIENT_UNSUPPORTED = { ScrollingFrame = true, TextBox = true }

local function finite(value: number): number?
	return if math.abs(value) == math.huge then nil else value
end

local describeAll

local function describe(entry: Entry, shiftX: number, shiftY: number): any
	local node = entry.node
	local props, box = node.props, node.box
	local className = node.className
	local state = if props.GuiState then props.GuiState.Value else 0
	local isText = Layout.TEXT_OBJECTS[className]
	local textSize = if isText then Layout.textOf(node).size else nil
	local borders, glyphStrokes = strokesOf(node, box, textSize)
	local background = props.BackgroundColor3
	local hasPicture = className == "ImageButton" and props.ImageContent.Uri
	if
		props.AutoButtonColor
		and not hasPicture
		and (state == GUI_STATE_HOVER or state == GUI_STATE_PRESS)
	then
		background = darker(background)
	end
	local corners = cornersOf(node, box)
	local described: any = {
		name = node.name or node.props.Name,
		class = className,
		x = box.x + shiftX,
		y = box.y + shiftY,
		width = box.width,
		height = box.height,
		rotation = box.rotation,
		clip = {
			left = finite(box.clipLeft + shiftX),
			top = finite(box.clipTop + shiftY),
			right = finite(box.clipRight + shiftX),
			bottom = finite(box.clipBottom + shiftY),
		},
		corners = corners,
		shadows = shadowsOf(node, box),
		strokes = borders,
	}
	if props.BackgroundTransparency < 1 then
		described.background = { color = hex(background), transparency = props.BackgroundTransparency }
		-- The old pixel border is not drawn around rounded corners.
		if props.BorderSizePixel > 0 and not corners then
			described.border = {
				size = props.BorderSizePixel * box.scale,
				color = hex(props.BorderColor3),
				mode = ENUM_NAMES.borderMode[props.BorderMode.Value],
			}
		end
	end
	if not GRADIENT_UNSUPPORTED[className] then
		described.gradient = gradientOf(node)
	end
	if isText then
		described.text = textOf(node, box, shiftX, shiftY)
		if described.text then
			described.text.strokes = glyphStrokes
		end
	elseif className == "ImageLabel" or className == "ImageButton" then
		described.image = imageOf(node, box, state)
	elseif className == "ViewportFrame" or className == "VideoFrame" then
		described.placeholder = className
		described.scene = if className == "ViewportFrame" and Paint.viewport
			then Paint.viewport(node)
			else nil
	elseif className == "ScrollingFrame" then
		described.scrollBars = scrollBarsOf(node, box, shiftX, shiftY)
	elseif className == "CanvasGroup" then
		described.group = {
			color = hex(props.GroupColor3),
			transparency = props.GroupTransparency,
			children = describeAll(entry.children or {}, shiftX, shiftY),
		}
	end
	return described
end

function describeAll(entries: { Entry }, shiftX: number, shiftY: number): { any }
	local result = {}
	for index, entry in entries do
		result[index] = describe(entry, shiftX, shiftY)
	end
	return result
end

Paint.describe = describeAll

return Paint
