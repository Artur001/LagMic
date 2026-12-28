--!strict
--[[
	The shop: balls, trails, hats and what happens when a ball drops. A tap on a thing shows it large at the side, the
	button there buys it or puts it on. Everything costs coins that are earned by playing, or has something to do for it;
	there is no real money anywhere, and when something is missing the page says how to get it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent.Parent.Parent.Controllers
local Balls = require(Controllers.Balls)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Kit = require(script.Parent.Parent.Kit)
local Parts = require(script.Parent.Parts)
local Profile = require(ReplicatedStorage.Shared.Profile)
local Quality = require(script.Parent.Parent.Parent.Quality)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Store = require(script.Parent.Store)
local ask = require(script.Parent.Ask)

local make = Kit.make
local theme = Kit.theme

type Entry = Catalog.Entry
-- `entry` is nil for "no hat" and "no trail".
type Item = { kind: string, id: string, name: string, entry: Entry? }
type Status = "on" | "owned" | "price" | "poor" | "level" | "earn"

type Tile = {
	gui: TextButton,
	stage: Frame,
	name: TextLabel,
	price: Kit.Price,
	mark: Frame,
	markIcon: Kit.Icon,
	rim: UIStroke,
	item: Item?,
	shown: string?, -- what the preview shows
}

type View = {
	gui: Frame,
	host: Parts.Host,
	active: boolean, -- the player is looking at it
	list: Kit.List,
	loading: Frame,
	contents: Frame,
	stage: Frame,
	stageShows: string?,
	name: TextLabel,
	words: TextLabel,
	bar: Kit.Progress,
	button: Kit.Button,
	buttonShows: Status?,
}

local TABS: { Parts.Option } = {
	{ value = "Skin", text = "Balls", icon = "ball" },
	{ value = "Trail", text = "Trails", icon = "trail" },
	{ value = "Hat", text = "Hats", icon = "hat" },
	{ value = "Celebration", text = "Cheers", icon = "celebrate" },
}
local NOTHING: { [string]: string } = { Hat = "No hat", Trail = "No trail" }
local GOOD_FOR: { [string]: string } = {
	Skin = "All balls roll the same way.",
	Trail = "Your ball leaves it behind when it rolls.",
	Hat = "Your ball wears it all the time.",
	Celebration = "This happens when your ball drops into the cup.",
}

local view: View? = nil
local kind = "Skin"
local chosen: Item? = nil

local function itemsOf(shelf: string): { Item }
	local items: { Item } = {}
	if NOTHING[shelf] then
		table.insert(items, { kind = shelf, id = "", name = NOTHING[shelf] })
	end
	for _, entry in Catalog.list(shelf) do
		table.insert(items, { kind = shelf, id = entry.id, name = entry.name, entry = entry })
	end
	return items
end

local function statusOf(item: Item, profile: Profile.Profile): Status
	local entry = item.entry
	if (profile.equipped[item.kind] or "") == item.id then
		return "on"
	elseif not entry or Catalog.owned(entry, profile) then
		return "owned"
	elseif entry.unlock then
		return "earn"
	elseif Rules.level(profile.xp) < entry.level then
		return "level"
	end
	return if profile.coins >= entry.price then "price" else "poor"
end

local function putPreview(stage: Frame, item: Item)
	Parts.clear(stage)
	if item.entry then
		Balls.preview(item.kind, item.id).Parent = stage
	else
		Kit.icon("cross", { size = 34, colour = theme.muted }, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = stage,
		})
	end
end

-- The shelf ------------------------------------------------------------------------------

local pickItem: any

local function newTile(): Tile
	local stage = make("Frame", {
		Name = "Stage",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -46),
	})
	local name = Kit.text("strong", "", {
		Name = "Name",
		TextSize = 13,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 3, 1, -21),
		Size = UDim2.new(1, -6, 0, 21),
	})
	local price = Kit.price(0, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -3),
	}, 14)
	local markIcon = Kit.icon("check", { size = 15, colour = theme.white, cut = theme.good, plain = true }, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
	})
	local mark = make("Frame", {
		Name = "Mark",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.fromOffset(34, 19),
	}, { make("UICorner", { CornerRadius = UDim.new(0.5, 0) }), markIcon.gui })
	local rim = make(
		"UIStroke",
		{ Thickness = 2, Color = theme.edge, BorderStrokePosition = Enum.BorderStrokePosition.Inner }
	)
	local tile: Tile
	local gui: TextButton = make("TextButton", {
		Name = "Item",
		BackgroundTransparency = 0,
		BackgroundColor3 = theme.shade,
		Activated = function()
			if tile.item then
				Kit.sound("ui_click")
				pickItem(tile.item)
			end
		end,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0, theme.roundCard) }),
		rim,
		stage,
		name,
		price.gui,
		mark,
	})
	tile = {
		gui = gui,
		stage = stage,
		name = name,
		price = price,
		mark = mark,
		markIcon = markIcon,
		rim = rim,
		item = nil,
		shown = nil,
	} :: any
	return tile
end

local MARKS: { [Status]: { icon: string, colour: Color3 } } = {
	on = { icon = "check", colour = theme.good },
	earn = { icon = "star", colour = theme.info },
	level = { icon = "lock", colour = theme.muted },
}

local function fillTile(tile: Tile, item: Item)
	local profile = Store.profile
	if not profile then
		return
	end
	local status = statusOf(item, profile)
	local selected = chosen ~= nil and chosen.kind == item.kind and chosen.id == item.id
	tile.item = item
	tile.gui.Name = `Item_{item.id}`
	tile.name.Text = item.name
	-- What a ball wears in the picture is the player's own ball.
	local shows = `{item.kind} {item.id} {if item.kind == "Hat" then profile.equipped.Skin else ""}`
	if tile.shown ~= shows then
		tile.shown = shows
		putPreview(tile.stage, item)
	end
	-- On a weak device only the chosen thing turns.
	local preview = tile.stage:GetChildren()[1]
	if preview then
		preview:SetAttribute("Still", (Kit.calm() or Quality.level < 3) and not selected)
	end
	tile.rim.Color = if selected then theme.info else theme.edge
	tile.rim.Thickness = if selected then 4 else 2
	local forSale = status == "price" or status == "poor"
	tile.price.gui.Visible = forSale
	if forSale and item.entry then
		tile.price.set(item.entry.price)
		tile.price.label.TextColor3 = if status == "poor" then theme.muted else theme.ink
	end
	local mark = MARKS[status]
	tile.mark.Visible = mark ~= nil
	if mark then
		tile.mark.BackgroundColor3 = mark.colour
		tile.markIcon.set(mark.icon)
		tile.markIcon.colour(theme.white, mark.colour)
	end
end

-- The chosen thing -----------------------------------------------------------------------

local LOOKS: { [Status]: { text: string, icon: string, kind: any } } = {
	on = { text = "In use", icon = "check", kind = "plain" },
	owned = { text = "Use it", icon = "check", kind = "main" },
	price = { text = "Buy", icon = "coin", kind = "good" },
	poor = { text = "Get coins", icon = "coin", kind = "main" },
	level = { text = "Level up", icon = "star", kind = "main" },
	earn = { text = "My goals", icon = "star", kind = "main" },
}

local function showChosen(current: View, profile: Profile.Profile)
	local item = chosen
	if not item then
		return
	end
	local entry = item.entry
	local status = statusOf(item, profile)
	local shows = `{item.kind} {item.id} {if item.kind == "Hat" then profile.equipped.Skin else ""}`
	if current.stageShows ~= shows then
		current.stageShows = shows
		putPreview(current.stage, item)
		Kit.pop(current.stage, 1.12)
	end
	current.name.Text = item.name
	local words = GOOD_FOR[item.kind]
	current.bar.gui.Visible = false
	if not entry then
		words = "Plain and simple."
	elseif status == "earn" and entry.unlock then
		local _, have, need = Catalog.reached(entry, profile)
		words = `{entry.unlock.text}: {have} of {need}`
		if need > 0 then
			current.bar.gui.Visible = true
			current.bar.set(have / need, true)
		end
	elseif status == "level" then
		local level = Rules.level(profile.xp)
		words = `You can buy it from level {entry.level} on. You are at level {level}.`
	elseif status == "poor" then
		words = `You need {entry.price - profile.coins} more coins. Every hole brings some!`
		current.bar.gui.Visible = true
		current.bar.set(profile.coins / entry.price, true)
	end
	current.words.Text = words
	local look = LOOKS[status]
	current.button.setText(if status == "price" and entry then `Buy for {entry.price}` else look.text)
	current.button.setIcon(look.icon)
	current.button.setKind(look.kind)
	current.button.setEnabled(status ~= "on")
	current.button.gui.Name = `Do_{status}`
	current.buttonShows = status
end

local function refresh()
	local current = view
	if not current or not current.active then
		return
	end
	local profile = Store.profile
	current.loading.Visible = profile == nil
	current.contents.Visible = profile ~= nil
	if profile then
		current.list.refresh()
		showChosen(current, profile)
	end
end

local function openShelf(shelf: string)
	local current = view
	local profile = Store.profile
	if not current or not profile then
		return
	end
	kind = shelf
	local items = itemsOf(shelf)
	local wearing = profile.equipped[shelf] or ""
	local at = 1
	for index, item in items do
		if item.id == wearing then
			at = index
		end
	end
	chosen = items[at]
	current.list.set(items)
	current.list.reveal(at)
	refresh()
end

pickItem = function(item: Item)
	local again = chosen ~= nil and chosen.kind == item.kind and chosen.id == item.id
	local profile = Store.profile
	chosen = item
	refresh()
	-- A second tap on something one owns puts it on. Coins are only spent with the button.
	if again and profile and statusOf(item, profile) == "owned" then
		if ask("Equip", item.kind, item.id) then
			Kit.sound("ui_equip")
		end
	end
end

local function deed(current: View)
	local item, status = chosen, current.buttonShows
	if not item then
		return
	end
	if status == "price" and item.entry then
		if ask("Buy", item.entry.key) then
			Kit.sound("ui_buy")
			Kit.pop(current.stage, 1.3)
		end
	elseif status == "owned" then
		if ask("Equip", item.kind, item.id) then
			Kit.sound("ui_equip")
		end
	elseif status ~= "on" then
		current.host.go("Progress")
	end
end

local Shop = {}

function Shop.new(parent: Frame, host: Parts.Host): Parts.Page
	local gui = Parts.page("Shop", parent)
	local width = parent.AbsoluteSize.X / Kit.display.factor
	local sideWidth = if width < 480 then 168 else 184
	local shelfWidth = width - sideWidth - 10

	local loading = Parts.notice("shop", "One moment, your things are being fetched.", { Parent = gui })
	local contents = Parts.page("Contents", gui)
	-- A phone has little height: the chosen thing gets all of it, and the shelves are pictures without words.
	local tabs = TABS
	if host.narrow then
		tabs = {}
		for _, tab in TABS do
			table.insert(tabs, { value = tab.value, text = nil, icon = tab.icon } :: Parts.Option)
		end
	end
	Parts.choices({
		options = tabs,
		selected = kind,
		onChoose = function(shelf)
			openShelf(shelf)
			return true
		end,
		props = {
			Name = "Shelves",
			Size = UDim2.new(1, if host.narrow then -sideWidth - 10 else 0, 0, 44),
			Parent = contents,
		},
	})
	local columns = math.max(math.floor(shelfWidth / 122), 2)
	local list: Kit.List = (Kit.list :: any)({
		rowHeight = if host.narrow then 104 else 124,
		columns = columns,
		gap = 8,
		create = newTile,
		fill = fillTile,
		props = {
			Name = "Shelf",
			Position = UDim2.fromOffset(0, 54),
			Size = UDim2.new(1, -sideWidth - 10, 1, -54),
			Parent = contents,
		},
	})

	local sideTop = if host.narrow then 0 else 54
	local side = Kit.card({
		Name = "Chosen",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, sideTop),
		Size = UDim2.new(0, sideWidth, 1, -sideTop),
		Parent = contents,
	})
	local below = 142 -- what stands under the picture
	local stage = make("Frame", {
		Name = "Stage",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, -below / 2),
		Size = UDim2.new(1, -8, 1, -below - 4),
		Parent = side,
	})
	local name = Kit.text("title", "", {
		Name = "Name",
		TextSize = 17,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 4, 1, -116),
		Size = UDim2.new(1, -8, 0, 27),
		Parent = side,
	})
	local words = Kit.text("body", "", {
		Name = "Words",
		TextSize = 13,
		TextColor3 = theme.muted,
		TextWrapped = true,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -72),
		Size = UDim2.new(1, -16, 0, 46),
		Parent = side,
	})
	local bar = Kit.progress({
		colour = theme.info,
		props = {
			Size = UDim2.new(1, -24, 0, 10),
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 12, 1, -60),
			Visible = false,
			Parent = side,
		},
	})
	local current: View
	local button = Kit.button({
		text = "Use it",
		icon = "check",
		size = "small",
		onClick = function()
			deed(current)
		end,
		props = {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 8, 1, -7),
			Size = UDim2.new(1, -16, 0, 48),
			Parent = side,
		},
	})
	current = {
		gui = gui,
		host = host,
		active = false,
		list = list,
		loading = loading,
		contents = contents,
		stage = stage,
		stageShows = nil,
		name = name,
		words = words,
		bar = bar,
		button = button,
		buttonShows = nil,
	} :: any
	view = current
	local filled = false
	return {
		gui = gui,
		show = function()
			current.active = true
			refresh()
			if not filled and Store.profile then
				filled = true
				openShelf(kind)
			end
		end,
		hide = function()
			current.active = false
		end,
	}
end

Store.changed:connect(function()
	local current = view
	if current and current.active and not chosen then
		openShelf(kind) -- the first news of the profile arrived while somebody was waiting for it
	else
		refresh()
	end
end)

return Shop
