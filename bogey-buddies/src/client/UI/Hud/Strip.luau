--!strict
--[[
	The top of the screen: which hole, par, own strokes, the clock, and the menu button. It sits in the
	free part of Roblox's top bar.
]]

local Kit = require(script.Parent.Parent.Kit)

local make = Kit.make

local HEIGHT = 50
local GAP = 9
local DISC, STROKES, CLOCK = 38, 62, 76
local MENU = 46
local MOST_PIPS = 8
local LAST_SECONDS = 10

-- "quiet": small and never in another colour. "up": counts the time somebody has needed, so there are no last seconds.
export type ClockLook = "normal" | "quiet" | "up"

export type Strip = {
	pill: Frame,
	menu: Kit.Button,
	setHole: (number: number, name: string, par: number, golden: boolean) -> (), -- golden: counts double
	setStrokes: (strokes: number?) -> (), -- nil: not playing
	setClock: (seconds: number?, look: ClockLook?) -> (),
	popClock: () -> (), -- it was changed
	setNews: (count: number) -> (), -- rewards that wait in the menu
}

local Strip = {}

function Strip.new(onMenu: () -> ()): Strip
	local screen = Kit.screen("HudTop", 11, Enum.ScreenInsets.TopbarSafeInsets)
	local par, strokes = 3, nil :: number?
	local clock: number? = nil
	local clockLook: ClockLook = "normal"

	local pill = Kit.panel({
		stitched = false,
		padding = 0,
		props = { Name = "Status", Size = UDim2.fromOffset(300, HEIGHT), Position = UDim2.fromOffset(0, 4) },
	}).gui
	pill.Parent = screen.root

	local number = Kit.text("title", "1", {
		TextSize = 23,
		Size = UDim2.fromScale(1, 1),
	})
	local disc = make("Frame", {
		Name = "Number",
		Position = UDim2.fromOffset(7, 6),
		Size = UDim2.fromOffset(DISC, DISC),
		ZIndex = 2,
		Parent = pill,
	}, { make("UICorner", { CornerRadius = UDim.new(0.5, 0) }), number })
	local seam = Kit.stitch(disc, Kit.theme.white, 3, DISC / 2)
	local thread = seam:FindFirstChildOfClass("UIStroke") :: UIStroke
	thread.Thickness = 1.5
	local double = Kit.double(12, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 2, 1, -2),
		ZIndex = 4,
		Visible = false,
		Parent = disc,
	})
	local function paintDisc()
		local accent = Kit.theme.accent
		local face = if double.Visible then Kit.theme.gold else accent.base
		disc.BackgroundColor3 = face
		number.TextColor3 = if double.Visible then Kit.theme.on(face) else accent.on
		thread.Color = if double.Visible
			then Kit.theme.darker(face, 0.3)
			else accent.dark:Lerp(accent.base, 0.35)
	end
	Kit.follow(disc, paintDisc)

	local name = Kit.text("title", "", {
		Name = "HoleName",
		TextScaled = true, -- as large as the place allows, so that large letters do not run into the strokes
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(7 + DISC + GAP, 7),
		ZIndex = 2,
		Parent = pill,
	})
	local parLabel = Kit.text("strong", "", {
		Name = "Par",
		TextSize = 14,
		TextColor3 = Kit.theme.muted,
		Position = UDim2.fromOffset(7 + DISC + GAP, 26),
		ZIndex = 2,
		Parent = pill,
	})

	local counter = make("Frame", {
		Name = "Strokes",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(STROKES, HEIGHT),
		ZIndex = 2,
		Parent = pill,
	})
	local count = Kit.text("title", "0", {
		Name = "Count",
		TextSize = 27,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(STROKES / 2, 20),
		Size = UDim2.fromOffset(STROKES, 28),
		AutomaticSize = Enum.AutomaticSize.None,
		Parent = counter,
	})
	local pips = make("Frame", {
		Name = "Pips",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 35),
		Size = UDim2.fromOffset(STROKES, 8),
		Parent = counter,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 2),
		}),
	})
	local dots: { Frame } = {}
	for i = 1, MOST_PIPS do
		dots[i] = make("Frame", { Size = UDim2.fromOffset(6, 6), LayoutOrder = i, Parent = pips }, {
			make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		})
	end

	local capsule = make("Frame", {
		Name = "Clock",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(CLOCK, 34),
		BackgroundColor3 = Kit.theme.ink,
		ZIndex = 2,
		Parent = pill,
	}, { make("UICorner", { CornerRadius = UDim.new(0, 12) }) })
	local digits = Kit.text("clock", "", {
		TextSize = 20,
		TextColor3 = Kit.theme.white,
		Size = UDim2.fromScale(1, 1),
		Parent = capsule,
	})

	local menu = Kit.button({
		icon = "toybox",
		round = true,
		sound = "ui_open",
		onClick = onMenu,
		props = {
			Name = "Menu",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 5),
			Size = UDim2.fromOffset(MENU, MENU + 2),
			Parent = screen.root,
		},
	})
	Kit.tooltip(menu.gui, "Menu: friends, shop, settings")
	Kit.hint(menu.gui, Enum.KeyCode.DPadDown, "M")
	local news = Kit.badge("1", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 5, 0, -4),
		Visible = false,
		Parent = menu.gui,
	})

	-- In the middle of the screen as long as Roblox's buttons on the left and ours on the right leave room.
	local function layout()
		local room = screen.root.AbsoluteSize.X / Kit.display.factor - MENU - 30
		local free = room - DISC - 7 - 3 * GAP - STROKES - CLOCK - 8
		local nameWidth = math.clamp(free, 70, if Kit.display.isCompact() then 138 else 176)
		local x = 7 + DISC + GAP + nameWidth
		name.Size = UDim2.fromOffset(nameWidth, 20)
		counter.Visible = strokes ~= nil
		counter.Position = UDim2.fromOffset(x + 2, 0)
		x += if strokes then STROKES + 6 else 6
		capsule.Visible = clock ~= nil
		capsule.Position = UDim2.fromOffset(x + CLOCK / 2, HEIGHT / 2)
		x += if clock then CLOCK + 9 else 4
		pill.Size = UDim2.fromOffset(x, HEIGHT)

		local left = screen.root.AbsolutePosition.X / Kit.display.factor
		local centred = Kit.display.size.X / 2 - x / 2 - left
		pill.Position = UDim2.fromOffset(math.clamp(centred, 6, math.max(room - x, 6)), 4)
	end
	Kit.display.changed:connect(layout)
	screen.root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	screen.root:GetPropertyChangedSignal("AbsolutePosition"):Connect(layout)

	local function showPips()
		local used = strokes or 0
		for i, dot in dots do
			dot.Visible = i <= math.max(par, used)
			dot.BackgroundColor3 = if i > used
				then Kit.theme.thread
				elseif i > par then Kit.theme.bronze
				else Kit.theme.good
		end
	end

	layout()
	return {
		pill = pill,
		menu = menu,
		setNews = function(rewards: number)
			local more = rewards > (tonumber(news.Text) or 0) or not news.Visible
			news.Visible = rewards > 0
			news.Text = tostring(rewards)
			if rewards > 0 and more then
				Kit.pop(news, 1.4)
			end
		end,
		setHole = function(holeNumber: number, holeName: string, holePar: number, golden: boolean)
			double.Visible = golden
			paintDisc()
			number.Text = tostring(holeNumber)
			name.Text = holeName
			parLabel.Text = `Par {holePar}`
			par = holePar
			showPips()
			Kit.pop(disc, 1.3)
		end,
		setStrokes = function(new: number?)
			if new == strokes then
				return
			end
			local appears = (new == nil) ~= (strokes == nil)
			local more = (new or 0) > (strokes or 0)
			strokes = new
			count.Text = tostring(new or 0)
			showPips()
			if appears then
				layout()
			elseif more then
				Kit.pop(count, 1.5)
			end
		end,
		popClock = function()
			Kit.pop(capsule, 1.35)
		end,
		setClock = function(seconds: number?, wanted: ClockLook?)
			local look: ClockLook = wanted or "normal"
			if seconds == clock and look == clockLook then
				return
			end
			local appears = (seconds == nil) ~= (clock == nil)
			clock, clockLook = seconds, look
			if seconds then
				digits.Text = string.format("%d:%02d", seconds // 60, seconds % 60)
				-- The last seconds are golden, and that is all: nothing blinks, nobody is hurried.
				local quiet = look == "quiet"
				local last = look == "normal" and seconds <= LAST_SECONDS
				local face = if quiet then Kit.theme.shade elseif last then Kit.theme.gold else Kit.theme.ink
				capsule.BackgroundColor3 = face
				digits.TextColor3 = if quiet then Kit.theme.muted else Kit.theme.on(face)
				digits.TextSize = if quiet then 16 else 20
			end
			if appears then
				layout()
			end
		end,
	}
end

return Strip
