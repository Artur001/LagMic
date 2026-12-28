--!strict
--[[
	The one menu: friends, private room, shop, progress, settings, help. It slides in over the right side of the screen while
	the game goes on, so the ball stays in sight on everything larger than a phone. It never opens by itself, and comes
	back on the page where it was left.

		Menu.toggle()          -- the menu button, M, D-pad down
		Menu.open("Shop")      -- a certain page
		Menu.changed           -- (open)
		Menu.covers()          -- the share of the screen's width that it hides, on the right
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UI = script.Parent.Parent.UI
local Camera = require(script.Parent.Camera)
local Controls = require(script.Parent.Controls)
local Kit = require(UI.Kit)
local Parts = require(UI.Pages.Parts)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Store = require(UI.Pages.Store)

local make = Kit.make
local theme = Kit.theme

local ORDER = 40
local TURN_PAGE = "BogeyMenuPage"
local TALLEST = 528 -- room for the six tabs and five friends; more paper than that stays empty on most pages

type Entry = {
	id: string,
	icon: string,
	title: string,
	new: (parent: Frame, host: Parts.Host) -> Parts.Page,
}

local PAGES: { Entry } = {
	{ id = "Friends", icon = "friends", title = "Friends", new = require(UI.Pages.Friends).new },
	{ id = "Room", icon = "room", title = "Private room", new = require(UI.Pages.Room).new },
	{ id = "Shop", icon = "shop", title = "Shop", new = require(UI.Pages.Shop).new },
	{ id = "Progress", icon = "trophy", title = "Progress", new = require(UI.Pages.Progress).new },
	{ id = "Settings", icon = "gear", title = "Settings", new = require(UI.Pages.Settings).new },
	{ id = "Help", icon = "help", title = "How to play", new = require(UI.Pages.Help).new },
}

-- What exists while the window is built for the present size of the screen.
type Window = {
	screen: Kit.Screen,
	shade: Kit.Screen,
	backdrop: TextButton,
	panel: Kit.Panel,
	place: UDim2,
	title: TextLabel,
	icon: Kit.Icon,
	coins: Kit.Price,
	badge: TextLabel,
	content: Frame,
	tabs: { [string]: Parts.Tab },
	pages: { [string]: Parts.Page },
}

local Menu = {
	changed = Signal.new(), -- (open)
}

local window: Window? = nil
local shown = false
local page = PAGES[1].id
local shownCoins: number? = nil
local leave: (() -> ())? = nil

function Menu.isOpen(): boolean
	return shown
end

function Menu.covers(): number
	local current = window
	if not shown or not current then
		return 0
	end
	local whole = Kit.display.size.X
	local edge = (whole - current.screen.root.AbsoluteSize.X / Kit.display.factor) / 2
	return math.min((edge + current.panel.gui.Size.X.Offset - current.place.X.Offset) / whole, 1)
end

local function entryOf(id: string): Entry
	for _, entry in PAGES do
		if entry.id == id then
			return entry
		end
	end
	return PAGES[1]
end

local function showStore()
	local current = window
	if not current then
		return
	end
	local profile = Store.profile
	current.coins.gui.Visible = profile ~= nil
	if profile then
		local coins = profile.coins
		Kit.count(current.coins.label, shownCoins or coins, coins, 0.6)
		if shownCoins and coins > shownCoins then
			Kit.pop(current.coins.gui, 1.2)
		end
		shownCoins = coins
	end
	local ready = Store.claimable()
	current.badge.Visible = ready > 0
	current.badge.Text = tostring(ready)
end

local function turnTo(id: string)
	local current = window
	if not current then
		page = id
		return
	end
	local before = current.pages[page]
	if before and id ~= page then
		before.gui.Visible = false
		if before.hide then
			before.hide()
		end
	end
	page = id
	local entry = entryOf(id)
	current.title.Text = entry.title
	current.icon.set(entry.icon)
	for other, tab in current.tabs do
		tab.select(other == id)
	end
	local new = current.pages[id]
	if not new then
		new = entry.new(current.content, {
			go = turnTo,
			narrow = Kit.display.isCompact(),
		})
		current.pages[id] = new
	end
	new.gui.Visible = true
	if new.show then
		new.show()
	end
	-- Whoever plays without a cursor stood on something that is gone now.
	if GuiService.SelectedObject and not Parts.holdsSelection(new.gui) then
		GuiService.SelectedObject = current.tabs[id].gui
	end
end

-- Building the window --------------------------------------------------------------------

local function newTab(rail: Frame, entry: Entry, index: number, height: number, labelled: boolean): Parts.Tab
	local width = rail.Size.X.Offset
	local tab = Parts.tab({
		icon = entry.icon,
		props = {
			Name = entry.id,
			Size = UDim2.fromOffset(width, if labelled then height - 24 else height - 1),
			Position = UDim2.fromOffset(0, (index - 1) * height),
			Parent = rail,
		},
		onClick = function()
			turnTo(entry.id)
		end,
	})
	if labelled then
		Kit.text("strong", entry.id, {
			Name = "Label",
			TextSize = 13,
			Position = UDim2.fromOffset(-4, index * height - 25),
			Size = UDim2.fromOffset(width + 8, 20), -- enough for the largest letters
			Parent = rail,
		})
	end
	return tab
end

local function build(): Window
	local size = Kit.display.size
	local narrow = Kit.display.isCompact()
	local margin, bottom = 10, if narrow then 5 else 8

	local shade = Kit.screen("MenuShade", ORDER - 1, Enum.ScreenInsets.None)
	local screen = Kit.screen("Menu", ORDER)
	local room = screen.root.AbsoluteSize / Kit.display.factor
	local width = if narrow
		then math.floor(math.min(room.X * 0.82, 600))
		else math.floor(math.clamp(size.X / 2 - margin - 16, 560, 660))
	local top = Kit.display.top
	local height = math.floor(math.min(room.Y - top - bottom, TALLEST))
	local padding = if narrow then 6 else 14 -- with 7 the tabs get too low for a finger on a small phone with a notch
	local tabHeight = math.min((height - 2 * padding + 1) / #PAGES, if narrow then 54 else 72)
	local railWidth = if narrow then 50 else 74

	local backdrop = make("TextButton", {
		Name = "Backdrop",
		BackgroundColor3 = theme.ink,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Selectable = false,
		Parent = shade.root,
	})
	local place = UDim2.new(1, -margin, 0, top)
	local panel = Kit.panel({
		padding = padding,
		props = {
			Name = "Window",
			AnchorPoint = Vector2.new(1, 0),
			Position = place,
			Size = UDim2.fromOffset(width, height),
			SelectionGroup = true,
			SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
			SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
			SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
			SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
			Parent = screen.root,
		},
	})
	local rail = make("Frame", {
		Name = "Rail",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 0),
		Size = UDim2.new(0, railWidth, 1, 0),
		ZIndex = 2,
		Parent = panel.body,
	})
	local tabs: { [string]: Parts.Tab } = {}
	for index, entry in PAGES do
		tabs[entry.id] = newTab(rail, entry, index, tabHeight, not narrow)
	end
	local badge = Kit.badge("1", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 5, 0, if narrow then 0 else -5), -- there is little room between the buttons
		Visible = false,
		Parent = tabs.Progress.gui,
	})

	local side = make("Frame", {
		Name = "Side",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(railWidth + 16, 0),
		Size = UDim2.new(1, -railWidth - 20, 1, 0),
		ZIndex = 2,
		Parent = panel.body,
	})
	local icon = Kit.icon(PAGES[1].icon, { size = 28 }, { Position = UDim2.fromOffset(6, 8), Parent = side })
	local title = Kit.text("title", "", {
		Name = "Title",
		TextSize = 24,
		Position = UDim2.fromOffset(42, 0),
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = side,
	})
	local coins = Kit.price(0, {
		Name = "Coins",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -60, 0, 10),
		Parent = side,
	}, 20)
	Kit.button({
		icon = "cross",
		round = true,
		sound = "ui_close",
		onClick = function()
			Menu.close()
		end,
		props = {
			Name = "Close",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromOffset(46, 46),
			Parent = side,
		},
	})
	local head = if narrow then 50 else 58
	local content = make("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, head),
		Size = UDim2.new(1, 0, 1, -head),
		Parent = side,
	})
	return {
		screen = screen,
		shade = shade,
		backdrop = backdrop,
		panel = panel,
		place = place,
		title = title,
		icon = icon,
		coins = coins,
		badge = badge,
		content = content,
		tabs = tabs,
		pages = {},
	}
end

local function dismantle()
	local current = window
	window = nil
	if current then
		for _, built in current.pages do
			if built.hide then
				built.hide()
			end
		end
		current.screen.gui:Destroy()
		current.shade.gui:Destroy()
	end
end

-- Opening and closing -----------------------------------------------------------------------

local function enter(current: Window)
	leave = Kit.focus.enter(current.panel.gui, Menu.close, current.tabs[page].gui)
end

local function step(by: number)
	local index = 1
	for position, entry in PAGES do
		if entry.id == page then
			index = position
		end
	end
	turnTo(PAGES[(index - 1 + by) % #PAGES + 1].id)
end

local function onShoulder(_, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		Kit.sound("ui_click")
		step(if input.KeyCode == Enum.KeyCode.ButtonL1 then -1 else 1)
	end
	return Enum.ContextActionResult.Sink
end

local function prepare(): Window
	local current = window
	if not current then
		current = build()
		window = current
		local built = current :: Window
		built.backdrop.Activated:Connect(function()
			Kit.sound("ui_close")
			Menu.close()
		end)
		showStore()
	end
	return current :: Window
end

function Menu.open(id: string?)
	local new = if id then entryOf(id).id else page
	if shown then
		turnTo(new)
		return
	end
	shown = true
	Controls.locked = true
	local current = prepare()
	current.screen.gui.Enabled = true
	current.shade.gui.Enabled = true
	turnTo(new)
	current.panel.gui.Position = current.place + UDim2.fromOffset(current.panel.gui.Size.X.Offset + 90, 0)
	Kit.spring(current.panel.gui, { Position = current.place }, 0.3)
	Kit.tween(current.backdrop, 0.2, { BackgroundTransparency = 0.72 })
	enter(current)
	ContextActionService:BindActionAtPriority(
		TURN_PAGE,
		onShoulder,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.ButtonL1,
		Enum.KeyCode.ButtonR1
	)
	Kit.sound("ui_open")
	Camera.aside(Menu.covers())
	Menu.changed:fire(true)
end

function Menu.close()
	if not shown then
		return
	end
	shown = false
	Controls.locked = false
	Camera.aside(0)
	ContextActionService:UnbindAction(TURN_PAGE)
	if leave then
		leave()
		leave = nil
	end
	local current = window
	if current then
		local open = current.pages[page]
		if open and open.hide then
			open.hide()
		end
		-- What slides away must not be hit any more.
		current.shade.gui.Enabled = false
		current.backdrop.BackgroundTransparency = 1
		local away = current.place + UDim2.fromOffset(current.panel.gui.Size.X.Offset + 90, 0)
		Kit.tween(
			current.panel.gui,
			0.18,
			{ Position = away },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		task.delay(0.2, function()
			if not shown and window == current then
				current.screen.gui.Enabled = false
			end
		end)
	end
	Menu.changed:fire(false)
end

function Menu.toggle()
	if shown then
		Menu.close()
	else
		Menu.open()
	end
end

-- Another size of screen or letters: everything is put together again.
local function rebuild()
	if not window then
		return
	end
	if leave then
		leave()
		leave = nil
	end
	dismantle()
	if shown then
		local current = prepare()
		current.backdrop.BackgroundTransparency = 0.72
		turnTo(page)
		enter(current)
		Camera.aside(Menu.covers())
	end
end

local ARROWS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.Up] = true,
	[Enum.KeyCode.Down] = true,
	[Enum.KeyCode.Left] = true,
	[Enum.KeyCode.Right] = true,
}

function Menu.start()
	Store.changed:connect(showStore)
	Kit.display.changed:connect(rebuild)
	UserInputService.InputBegan:Connect(function(input)
		local current = window
		if not shown or not current then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			Menu.close()
		elseif ARROWS[input.KeyCode] and not GuiService.SelectedObject then
			-- Only a keyboard: the arrow keys walk through the menu, Enter presses.
			if not UserInputService:GetFocusedTextBox() then
				GuiService.SelectedObject = current.tabs[page].gui
			end
		elseif
			input.UserInputType == Enum.UserInputType.MouseButton1
			and not Kit.focus.usesGamepad()
			and Parts.holdsSelection(current.panel.gui)
		then
			GuiService.SelectedObject = nil
		end
	end)
	-- A list was sorted anew and took away what a gamepad had selected.
	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
		if shown and Kit.focus.usesGamepad() and not GuiService.SelectedObject then
			task.wait()
			local current = window
			if shown and current and Kit.focus.usesGamepad() and not GuiService.SelectedObject then
				GuiService.SelectedObject = current.tabs[page].gui
			end
		end
	end)
end

return Menu
