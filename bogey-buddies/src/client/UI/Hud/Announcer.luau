--!strict
--[[
	The two big moments of a hole: the card that introduces it, and the ribbon that says how the own
	round on it ended.
]]

local Kit = require(script.Parent.Parent.Kit)

local make = Kit.make

local INTRO_SECONDS, LOW_SECONDS = 2.8, 2.3
local RESULT_SECONDS, ACE_SECONDS = 2.8, 4.2
local WIDE = 570

export type Hole = {
	number: number,
	name: string,
	par: number,
	hint: string?,
	bold: number?, -- strokes that earn the stamp of the hole
	golden: boolean?, -- counts double
	low: boolean?, -- like the title of a film, at the lower edge, because the scenery is shown at the moment
}

export type Result = {
	title: string,
	text: string, -- the line below: "2 strokes · Par 3"
	mood: "ace" | "great" | "good" | "fine",
}

export type Announcer = {
	intro: (hole: Hole) -> (),
	hideIntro: () -> (),
	result: (result: Result) -> (),
	coins: (amount: number) -> boolean, -- adds coins to the ribbon; false when there is none
	busy: () -> boolean, -- a card or a ribbon is on the screen
	clear: () -> (),
}

local Announcer = {}

local function top(): number
	return Kit.display.top + (if Kit.display.isCompact() then 16 else 50)
end

function Announcer.new(parent: Instance): Announcer
	local card: Frame?, low = nil, false
	local ribbon: Frame? = nil
	local price: Kit.Price? = nil
	local coins = 0

	local function leave(object: Frame, down: boolean)
		Kit.fade(object, 0, 0.22)
		Kit.tween(
			object,
			0.22,
			{ Position = object.Position + UDim2.fromOffset(0, if down then 40 else -40) }
		)
		task.delay(0.25, object.Destroy, object)
	end

	local function hideIntro()
		if card then
			leave(card, low)
			card = nil
		end
	end
	local function hideResult()
		if ribbon then
			leave(ribbon, false)
			ribbon, price = nil, nil
		end
	end

	local function intro(hole: Hole)
		hideIntro()
		hideResult()
		low = hole.low == true
		local edge = if low then 1 else 0
		local golden = hole.golden == true
		-- What makes this hole special is more important than how to play it.
		local hint = if golden then "Golden hole: counts double!" else hole.hint
		local height = if hint then 92 else 76
		local panel = Kit.panel({
			padding = 0,
			props = {
				Name = "HoleIntro",
				Active = false,
				AnchorPoint = Vector2.new(0.5, edge),
				Position = UDim2.new(0.5, 0, edge, if low then height + 30 else -height - 30),
				Size = UDim2.fromOffset(math.min(WIDE, Kit.display.size.X - 40), height),
				Parent = parent,
			},
		})
		local gui = panel.gui
		if golden then
			-- The whole card is golden: nobody has to read to see that this one is special.
			gui.BackgroundColor3 = Kit.theme.gold
			for _, stroke in gui:GetDescendants() do
				if stroke:IsA("UIStroke") then
					stroke.Color = Kit.theme.darker(Kit.theme.gold, 0.3)
				end
			end
			local shadow = gui:FindFirstChildOfClass("UIShadow")
			if shadow then
				shadow.Color = Kit.theme.darker(Kit.theme.gold, 0.45)
			end
		end
		local patch = make("Frame", {
			Name = "Patch",
			Position = UDim2.fromOffset(12, 12),
			Size = UDim2.new(0, 78, 1, -24),
			ZIndex = 2,
			Parent = gui,
		}, {
			make("UICorner", { CornerRadius = UDim.new(0, Kit.theme.roundCard) }),
		})
		local seam = Kit.stitch(patch, Kit.theme.white, 5, Kit.theme.roundCard)
		local accent = Kit.theme.accent
		local face = if golden then Kit.theme.paper else accent.base
		patch.BackgroundColor3 = face;
		(seam:FindFirstChildOfClass("UIStroke") :: UIStroke).Color = if golden
			then Kit.theme.gold
			else accent.dark:Lerp(accent.base, 0.35)
		Kit.text("title", tostring(hole.number), {
			TextSize = 42,
			TextColor3 = if golden then Kit.theme.on(face) else accent.on,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = patch,
		})
		if golden then
			Kit.double(22, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(1, -6, 1, -8),
				Rotation = -10,
				Parent = patch,
			})
		end
		local chips = make("Frame", {
			Name = "Chips",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -18, 0.5, 0),
			Size = UDim2.fromOffset(if hole.bold then 128 else 76, 58),
			ZIndex = 2,
			Parent = gui,
		}, {
			make("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
			}),
			Kit.chip({ text = `Par {hole.par}`, icon = "flag", props = { LayoutOrder = 1 } }).gui,
			hole.bold
				and Kit.chip({ text = `Bold line {hole.bold}`, icon = "star", props = { LayoutOrder = 2 } }).gui,
		})
		local left, right = 104, chips.Size.X.Offset + 28
		Kit.text("title", hole.name, {
			TextScaled = true,
			Position = UDim2.fromOffset(left, if hint then 12 else 23),
			Size = UDim2.new(1, -left - right, 0, 30),
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 2,
			Parent = gui,
		})
		if hint then
			Kit.text(if golden then "strong" else "body", hint, {
				Name = "Hint",
				TextSize = if golden then 18 else 15,
				TextColor3 = if golden then Kit.theme.ink else Kit.theme.muted,
				Position = UDim2.fromOffset(left, 43),
				Size = UDim2.new(1, -left - right, 0, 38),
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				ZIndex = 2,
				Parent = gui,
			})
		end
		card = gui
		Kit.sound("hole_start")
		local margin = if Kit.display.isCompact() then 14 else 34
		Kit.spring(gui, { Position = UDim2.new(0.5, 0, edge, if low then -margin else top()) }, 0.45)
		task.delay(if low then LOW_SECONDS else INTRO_SECONDS, function()
			if card == gui then
				hideIntro()
			end
		end)
	end

	local function result(what: Result)
		hideIntro()
		hideResult()
		local theme = Kit.theme
		local ace = what.mood == "ace"
		local colour = if ace
			then theme.gold
			elseif what.mood == "great" then theme.good
			elseif what.mood == "good" then theme.accent.base
			else theme.info
		local on = theme.on(colour)
		local letters = if ace then 40 else 34
		local width = math.max(#what.title * letters * 0.62 + (if ace then 130 else 90), 240)
		local gui: Frame = make("Frame", {
			Name = "Result",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, top()),
			Size = UDim2.fromOffset(width, 104),
			Parent = parent,
		})
		-- The ends of the ribbon hang down behind it.
		for side = -1, 1, 2 do
			make("Frame", {
				Name = "End",
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = theme.darker(colour, 0.35),
				Position = UDim2.new(0.5, side * (width / 2 - 2), 0, 42),
				Rotation = side * 9,
				Size = UDim2.fromOffset(56, 44),
				ZIndex = 1,
				Parent = gui,
			}, { make("UICorner", { CornerRadius = UDim.new(0, 8) }) })
		end
		local band = make("Frame", {
			Name = "Band",
			BackgroundColor3 = colour,
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(1, -20, 0, 66),
			ZIndex = 2,
			Parent = gui,
		}, {
			make("UICorner", { CornerRadius = UDim.new(0, Kit.theme.round) }),
			make("UIShadow", {
				Color = theme.darker(colour, 0.45),
				Offset = UDim2.fromOffset(0, 5),
				Transparency = 0,
				BlurRadius = UDim.new(0, 0),
			}),
		})
		Kit.stitch(band, theme.darker(colour, 0.3), 6)
		local title = Kit.text("title", what.title, {
			TextSize = letters,
			TextColor3 = on,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 3,
			Parent = band,
		})
		if ace then
			for side = -1, 1, 2 do
				local star = Kit.icon("star", { size = 42 }, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(0.5, side * (width / 2 - 8), 0, 6),
					Rotation = side * 14,
					ZIndex = 4,
					Parent = gui,
				})
				Kit.spring(star.gui, { Rotation = side * 374 }, 1.4)
			end
		end
		local slip = make("Frame", {
			Name = "Slip",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 58),
			Size = UDim2.fromOffset(0, 34),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = 5,
			Parent = gui,
		}, {
			make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			make("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16) }),
			make("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 12),
			}),
			make("UIStroke", { Color = theme.edge, Thickness = 2 }),
			Kit.text("strong", what.text, { TextSize = 16, LayoutOrder = 1 }),
		})
		ribbon = gui
		price = Kit.price(0, { LayoutOrder = 2, Visible = false, Parent = slip })
		coins = 0
		Kit.appear(gui, 0.45)
		Kit.pop(title, if ace then 1.6 else 1.3)
		task.delay(if ace then ACE_SECONDS else RESULT_SECONDS, function()
			if ribbon == gui then
				hideResult()
			end
		end)
	end

	return {
		intro = intro,
		hideIntro = hideIntro,
		result = result,
		coins = function(amount: number): boolean
			if not price then
				return false
			end
			price.gui.Visible = true
			Kit.count(price.label, coins, coins + amount, 0.7, function(value: number)
				return `+{value}`
			end)
			coins += amount
			Kit.sound("coin")
			return true
		end,
		busy = function(): boolean
			return card ~= nil or ribbon ~= nil
		end,
		clear = function()
			hideIntro()
			hideResult()
		end,
	}
end

return Announcer
