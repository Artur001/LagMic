--!strict
--[[
	Connects the layout solver to instances: notes what changed, places a layer when somebody asks for a result, answers
	AbsolutePosition, TextBounds and the like, and announces changes of these once per frame.

	Only clients lay anything out. On the server, and for layers that are not on a screen (StarterGui, no parent), sizes
	stay at 0, as on the platform.
]]

return function(engine, Screens)
	local Kit = engine.include("gui/lib/kit.luau")
	local Layout, Paint, RichText = Kit.Layout, Kit.Paint, Kit.RichText
	local datatypes, Enum = engine.datatypes, engine.Enum
	local Vector2 = datatypes.Vector2
	local rawOf, setInternal = engine.raw, engine.setInternal
	local Elements = {}

	local function set(names: string): { [string]: boolean }
		local result = {}
		for name in string.gmatch(names, "%a+") do
			result[name] = true
		end
		return result
	end

	-- ------------------------------------------------------------ state of a client

	-- layers: the ScreenGuis, BillboardGuis and SurfaceGuis of the client, oldest first.
	-- moved: elements whose results changed since the last frame.
	local states: { [any]: { layers: { any }, moved: { any } } } = {}

	local function stateOf(peer)
		local state = states[peer]
		if not state then
			state = { layers = {}, moved = {} }
			states[peer] = state
		end
		return state
	end

	engine.onPeerRemoved(function(peer)
		states[peer] = nil
	end)
	engine.onCreate("LayerCollector", function(peer, self)
		if not peer.isServer then
			table.insert(stateOf(peer).layers, rawOf(self))
		end
	end)
	engine.onDestroy("LayerCollector", function(peer, self)
		local layers = stateOf(peer).layers
		local index = table.find(layers, rawOf(self))
		if index then
			table.remove(layers, index)
		end
	end)

	-- ------------------------------------------------------------ what makes a layout out of date

	local PLACING = set([[
		AnchorPoint AutomaticSize ClipsDescendants LayoutOrder Name Position Rotation Size SizeConstraint Visible ZIndex
		AutomaticCanvasSize CanvasPosition CanvasSize HorizontalScrollBarInset ScrollBarThickness ScrollingDirection
		ScrollingEnabled VerticalScrollBarInset VerticalScrollBarPosition
	]])
	local WRITING = set("FontFace LineHeight PlaceholderText RichText Text TextScaled TextSize TextWrapped")
	local LAYER = set("ScreenInsets ClipToDeviceSafeArea CanvasSize PixelsPerStud SizingMode Size ZIndexBehavior")

	-- The signal arrives after the change, so every node remembers its parent for the next time.
	local function parentChanged(node)
		if node.lastParent then
			Layout.invalidate(node.lastParent)
		end
		node.lastParent = node.parent
		Layout.invalidate(node)
	end

	local function noteMoved(node)
		if not node.hasMoved then
			node.hasMoved = true
			table.insert(stateOf(node.peer).moved, node)
		end
	end

	engine.onChanged("GuiObject", function(peer, self, property)
		if peer.isServer then
			return
		end
		local node = rawOf(self)
		if property == "Parent" then
			parentChanged(node)
		elseif PLACING[property] then
			Layout.invalidate(node)
		elseif WRITING[property] then
			if node.props.AutomaticSize == Enum.AutomaticSize.None then
				node.textLayout = nil -- the box stays as it is
				noteMoved(node)
			else
				Layout.invalidate(node)
			end
		end
	end)

	for className in Layout.MODIFIER_ROLES do
		engine.onChanged(className, function(peer, self, property)
			if peer.isServer then
				return
			elseif property == "Parent" then
				parentChanged(rawOf(self))
			elseif string.sub(property, 1, 8) ~= "Absolute" and property ~= "CurrentPage" then
				Layout.invalidate(rawOf(self))
			end
		end)
	end

	for _, className in { "Folder", "Configuration" } do
		engine.onChanged(className, function(peer, self, property)
			if property == "Parent" and not peer.isServer then
				parentChanged(rawOf(self))
			end
		end)
	end

	engine.onChanged("LayerCollector", function(_, self, property)
		if LAYER[property] or property == "Parent" then
			local node = rawOf(self)
			node.clean = false
			node.order = nil
		end
	end)

	-- How much larger GuiService.PreferredTextSize makes texts. Roblox gives no numbers, these are estimates.
	local TEXT_FACTORS = {
		[Enum.PreferredTextSize.Medium] = 1,
		[Enum.PreferredTextSize.Large] = 1.15,
		[Enum.PreferredTextSize.Larger] = 1.3,
		[Enum.PreferredTextSize.Largest] = 1.5,
	}

	local function textFactorOf(peer): number
		return TEXT_FACTORS[rawOf(engine.service(peer, "GuiService")).props.PreferredTextSize] or 1
	end

	-- ------------------------------------------------------------ placing

	local function isOnScreen(layer): boolean
		if layer.peer.isServer then
			return false
		end
		local ancestor = layer.parent
		while ancestor do
			local className = ancestor.className
			if className == "PlayerGui" or className == "CoreGui" then
				return true
			elseif className == "Workspace" then
				return layer.className ~= "ScreenGui"
			end
			ancestor = ancestor.parent
		end
		return false
	end

	local listeners = {
		moved = noteMoved,
		contentSize = noteMoved,
	}

	-- Brings a layer up to date. Returns where it is, or nil when it cannot be seen.
	function Elements.place(layer)
		if not isOnScreen(layer) then
			return nil
		end
		local projection, clip = Screens.place(layer.peer, layer)
		if projection then
			local factor = textFactorOf(layer.peer)
			if layer.textFactor ~= factor then
				layer.textFactor = factor
				Layout.invalidateAll(layer)
			end
			Layout.solve(
				layer,
				projection.x,
				projection.y,
				projection.width,
				projection.height,
				clip[1],
				clip[2],
				clip[3],
				clip[4],
				listeners
			)
		end
		return projection
	end

	function Elements.layerOf(node)
		while node and not Layout.LAYER_COLLECTORS[node.className] do
			node = node.parent
		end
		return node
	end

	-- The current box of an element, or nil while it has never been on a screen.
	function Elements.boxOf(node)
		local layer = Elements.layerOf(node)
		if layer then
			Elements.place(layer)
		end
		return node.box
	end

	-- The part of an element that is on the screen and not clipped, in the coordinates of its layer: left, top, right,
	-- bottom. nil when there is none. Rotation is not taken into account.
	function Elements.visiblePart(node): (number?, number, number, number)
		local box = Elements.boxOf(node)
		if box then
			local left, top = math.max(box.x, box.clipLeft), math.max(box.y, box.clipTop)
			local right = math.min(box.x + box.width, box.clipRight)
			local bottom = math.min(box.y + box.height, box.clipBottom)
			if right > left and bottom > top then
				return left, top, right, bottom
			end
		end
		return nil, 0, 0, 0
	end

	-- Text as it is laid out right now (Layout.TextLayout), or nil.
	function Elements.textOf(node)
		return if Elements.boxOf(node) then Layout.textOf(node) else nil
	end

	local function drawnBefore(a, b)
		if a.group ~= b.group then
			return a.group < b.group
		elseif a.rank ~= b.rank then
			return a.rank < b.rank
		end
		return a.index < b.index
	end

	-- Everything that is shown right now, first drawn first: { node, projection, entries }.
	function Elements.layers(peer)
		local shown = {}
		for index, node in stateOf(peer).layers do
			local projection = if node.props.Enabled then Elements.place(node) else nil
			if projection then
				node.order = node.order or Paint.order(node)
				local isScreen = node.className == "ScreenGui"
				table.insert(shown, {
					node = node,
					projection = projection,
					entries = node.order,
					-- things in the world, those that show through walls, then the screens
					group = if isScreen then 3 elseif node.props.AlwaysOnTop then 2 else 1,
					rank = if isScreen then node.props.DisplayOrder else -projection.depth,
					index = index,
				})
			end
		end
		table.sort(shown, drawnBefore)
		return shown
	end

	-- Viewport position to the coordinates of a layer.
	function Elements.toLayer(peer, layer, x: number, y: number): (number?, number?)
		if layer.projection.unproject then
			return layer.projection.unproject(x, y)
		end
		local insetX, insetY = Screens.inset(peer)
		return x - insetX, y - insetY
	end

	-- All elements under a viewport position, topmost first. Layers in the world count if a player could use them:
	-- they have to be Active and in the PlayerGui.
	function Elements.at(peer, x: number, y: number)
		local found = {}
		local layers = Elements.layers(peer)
		for index = #layers, 1, -1 do
			local layer = layers[index]
			local node = layer.node
			local usable = node.className == "ScreenGui"
				or (node.props.Active and peer.player and node.instance:IsDescendantOf(peer.player))
			local layerX, layerY = Elements.toLayer(peer, layer, x, y)
			if usable and layerX then
				Paint.collectAt(layer.entries, layerX, layerY, found)
			end
		end
		return found
	end

	-- Why a player cannot see an element, or nil if nothing hides it (it may still be off the screen or covered).
	function Elements.hiddenBecause(node): string?
		local current = node
		while not Layout.LAYER_COLLECTORS[current.className] do
			if current.props.Visible == false then
				return if current == node then "it is not Visible" else `{Elements.path(current)} is not Visible`
			end
			current = current.parent
			if not current then
				return "it is not in a ScreenGui, BillboardGui or SurfaceGui"
			end
		end
		if not current.props.Enabled then
			return `{Elements.path(current)} is not Enabled`
		elseif not isOnScreen(current) then
			return `{Elements.path(current)} is not in the PlayerGui`
		elseif not Elements.place(current) then
			return `{Elements.path(current)} is out of sight`
		end
		return nil
	end

	-- "Hud.Root.Timer": the full name from the layer on.
	function Elements.path(node): string
		local names = {}
		local current = node
		while current do
			table.insert(names, 1, current.name)
			if Layout.LAYER_COLLECTORS[current.className] then
				break
			end
			current = current.parent
		end
		return table.concat(names, ".")
	end

	-- ------------------------------------------------------------ announcing changes

	-- Whether anybody would notice a change signal (looks at how core/instances.luau keeps connections).
	local function isWatched(node, property: string): boolean
		local signals, events = node.propertySignals, node.events
		return (signals ~= nil and signals[property] ~= nil) or (events ~= nil and events.Changed ~= nil)
	end

	local ANNOUNCED = {
		"AbsoluteSize",
		"AbsolutePosition",
		"AbsoluteRotation",
		"AbsoluteWindowSize",
		"AbsoluteCanvasSize",
		"AbsoluteContentSize",
		"AbsoluteCellCount",
		"AbsoluteCellSize",
		"TextBounds",
		"TextFits",
	}

	local function announce(peer)
		local state = stateOf(peer)
		local moved = state.moved
		if moved[1] == nil then
			return
		end
		state.moved = {}
		for _, node in moved do
			node.hasMoved = false
			local members = node.class.members
			for _, property in ANNOUNCED do
				if members[property] and not node.destroyed and isWatched(node, property) then
					setInternal(node.instance, property, node.instance[property])
				end
			end
		end
	end

	engine.onFrame(function(peer)
		if peer.isServer then
			return
		end
		for _, layer in stateOf(peer).layers do
			-- The free part of the top bar changes without anything in the layer changing.
			local follows = layer.props.ScreenInsets == Enum.ScreenInsets.TopbarSafeInsets
			if layer.className == "ScreenGui" and (follows or not layer.clean) then
				Elements.place(layer)
			end
		end
		announce(peer)
		local guiService = engine.service(peer, "GuiService")
		if isWatched(rawOf(guiService), "TopbarInset") then
			setInternal(guiService, "TopbarInset", guiService.TopbarInset)
		end
	end)

	-- ------------------------------------------------------------ results as properties

	-- Getter that reads something from the up-to-date box.
	local function fromBox(read, default)
		return function(_, self)
			local node = rawOf(self)
			local box = Elements.boxOf(node)
			return if box then read(box, node) else default
		end
	end

	engine.getters("GuiBase2d", {
		AbsolutePosition = fromBox(function(box)
			return Vector2.new(box.x, box.y)
		end, Vector2.zero),
		AbsoluteSize = fromBox(function(box)
			return Vector2.new(box.width, box.height)
		end, Vector2.zero),
		AbsoluteRotation = fromBox(function(box)
			return box.rotation
		end, 0),
	})
	engine.getters("ScrollingFrame", {
		AbsoluteWindowSize = fromBox(function(box)
			return Vector2.new(box.scroll.windowWidth, box.scroll.windowHeight)
		end, Vector2.zero),
		AbsoluteCanvasSize = fromBox(function(box)
			return Vector2.new(box.scroll.canvasWidth, box.scroll.canvasHeight)
		end, Vector2.zero),
		-- Reads back within the limits of the canvas.
		CanvasPosition = function(_, self)
			local node = rawOf(self)
			local box = Elements.boxOf(node)
			local wanted = node.props.CanvasPosition
			if not box or (box.scroll.offsetX == wanted.X and box.scroll.offsetY == wanted.Y) then
				return wanted
			end
			return Vector2.new(box.scroll.offsetX, box.scroll.offsetY)
		end,
	})

	for className in Layout.TEXT_OBJECTS do
		engine.getters(className, {
			TextBounds = function(_, self)
				local text = Elements.textOf(rawOf(self))
				return if text then Vector2.new(text.width, text.height) else Vector2.zero
			end,
			TextFits = function(_, self)
				local text = Elements.textOf(rawOf(self))
				return text ~= nil and text.fits
			end,
			ContentText = function(_, self)
				local text, isRich = Layout.shownText(rawOf(self))
				return if isRich then RichText.strip(text) else text
			end,
		})
	end

	-- Results of a layout object: its parent has to be placed first.
	local function fromLayout(read)
		return function(_, self)
			local node = rawOf(self)
			if node.parent then
				Elements.boxOf(node.parent)
			end
			return read(node) or Vector2.zero
		end
	end
	engine.getters("UIGridStyleLayout", {
		AbsoluteContentSize = fromLayout(function(node)
			return if node.contentSize then Vector2.new(node.contentSize.width, node.contentSize.height) else nil
		end),
	})
	engine.getters("UIGridLayout", {
		AbsoluteCellCount = fromLayout(function(node)
			return if node.gridInfo then Vector2.new(node.gridInfo.columns, node.gridInfo.rows) else nil
		end),
		AbsoluteCellSize = fromLayout(function(node)
			return if node.gridInfo then Vector2.new(node.gridInfo.cellWidth, node.gridInfo.cellHeight) else nil
		end),
	})
	engine.getters("BillboardGui", {
		CurrentDistance = function(_, self)
			local node = rawOf(self)
			Elements.place(node)
			return node.distance or 0
		end,
	})

	local function objectsAt(peer, _, x, y)
		local insetX, insetY = Screens.inset(peer)
		local result = {}
		for index, node in Elements.at(peer, x + insetX, y + insetY) do
			result[index] = node.instance
		end
		return result
	end
	engine.methods("BasePlayerGui", { GetGuiObjectsAtPosition = objectsAt })
	engine.methods("LayerCollector", {
		GetGuiObjectsAtPosition = function(peer, self, x, y)
			local result = {}
			for _, instance in objectsAt(peer, self, x, y) do
				if instance:IsDescendantOf(self) then
					table.insert(result, instance)
				end
			end
			return result
		end,
	})

	-- ------------------------------------------------------------ properties with two names

	-- `name` shows the same value as `source` in another form. Writing one updates the other, so both keep their signals.
	local function mirror(className: string, name: string, source: string, fromSource, toSource)
		engine.setters(className, {
			[name] = function(_, self, value)
				if fromSource(rawOf(self).props[source]) ~= value then
					setInternal(self, source, toSource(value))
				end
			end,
			[source] = function(_, self, value)
				setInternal(self, name, fromSource(value))
			end,
		})
	end

	local function mirrorContent(className: string, name: string)
		mirror(className, name, name .. "Content", function(content)
			return content.Uri or ""
		end, datatypes.Content.fromUri)
	end
	mirrorContent("ImageLabel", "Image")
	mirrorContent("ImageButton", "Image")
	mirrorContent("ImageButton", "HoverImage")
	mirrorContent("ImageButton", "PressedImage")

	local enumOfFont = {} -- finding the enum item means comparing with all of them
	for className in Layout.TEXT_OBJECTS do
		mirror(className, "Font", "FontFace", function(font)
			local key = tostring(font)
			enumOfFont[key] = enumOfFont[key] or datatypes.fontToEnum(font)
			return enumOfFont[key]
		end, datatypes.Font.fromEnum)
	end

	mirror("ScreenGui", "IgnoreGuiInset", "ScreenInsets", function(insets)
		return insets == Enum.ScreenInsets.DeviceSafeInsets or insets == Enum.ScreenInsets.None
	end, function(ignores)
		return if ignores then Enum.ScreenInsets.DeviceSafeInsets else Enum.ScreenInsets.CoreUISafeInsets
	end)

	-- Writes all four corners and reads the first.
	engine.getters("UICorner", {
		CornerRadius = function(_, self)
			return rawOf(self).props.TopLeftRadius
		end,
	})
	engine.writers("UICorner", {
		CornerRadius = function(node, radius)
			for _, name in { "TopLeftRadius", "TopRightRadius", "BottomLeftRadius", "BottomRightRadius" } do
				setInternal(node.instance, name, radius)
			end
		end,
	})

	return Elements
end
