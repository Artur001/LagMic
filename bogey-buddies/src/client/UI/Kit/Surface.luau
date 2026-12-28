--!strict
--[[
	Things to put things on: stitched paper panels, cards, chips, badges, bars, prices.
]]

local Button = require(script.Parent.Button)
local Icon = require(script.Parent.Icon)
local Motion = require(script.Parent.Motion)
local Screen = require(script.Parent.Screen)
local Theme = require(script.Parent.Theme)
local make = require(script.Parent.Make)
local text = require(script.Parent.Text)

local Surface = {}

local DASH, GAP = 9, 6

--[[
	A dashed line of thread along the edge of an element. It is one outline with a repeating see-through
	gradient at 45 degrees, so that the dashes are equally long on all four sides.
]]
function Surface.stitch(parent: GuiObject, colour: Color3, inset: number?, radius: number?): Frame
	local gap = inset or 6
	local gradient = make("UIGradient", {
		Rotation = 45,
		TileMode = Enum.GradientTileMode.Repeat,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(DASH / (DASH + GAP), 0),
			NumberSequenceKeypoint.new(DASH / (DASH + GAP) + 0.001, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	local seam = make("Frame", {
		Name = "Seam",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(gap, gap),
		Size = UDim2.new(1, -2 * gap, 1, -2 * gap),
		Parent = parent,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0, math.max((radius or Theme.round) - gap, 3)) }),
		make("UIStroke", { Color = colour, Thickness = 2 }, { gradient }),
	})
	-- The gradient spans the whole diagonal, so its scale depends on the size of the element.
	local scaled: number? = nil
	local function measure()
		local size = seam.AbsoluteSize
		local factor = Screen.factor
		local diagonal = (size.X + size.Y) / factor * math.sqrt(0.5)
		if diagonal > 1 then
			local repeats = math.max(math.round(diagonal / ((DASH + GAP) * math.sqrt(0.5))), 1)
			if scaled ~= repeats then
				scaled = repeats
				gradient.Scale = 1 / repeats
			end
		end
	end
	seam:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
	measure()
	return seam
end

export type PanelOptions = {
	title: string?,
	icon: string?,
	onClose: (() -> ())?, -- adds a close button
	padding: number?,
	stitched: boolean?, -- true by default
	props: make.Props?,
}
export type Panel = {
	gui: Frame,
	body: Frame, -- put the contents in here
	setTitle: (title: string) -> (),
	close: Button.Button?,
}

local HEADER = 44

-- A piece of paper with a thick edge, a seam and, if it has a title, a felt patch that carries it.
function Surface.panel(options: PanelOptions): Panel
	local padding = options.padding or 14
	local gui: Frame = make("Frame", {
		Name = "Panel",
		Active = true, -- clicks on paper do not reach the game
	}, {
		make("UICorner", { CornerRadius = UDim.new(0, Theme.round) }),
		make("UIShadow", {
			Color = Theme.edge,
			Offset = UDim2.fromOffset(0, 5),
			BlurRadius = UDim.new(0, 0),
			Transparency = 0,
			ZIndex = 1,
		}),
		make("UIShadow", {
			Color = Theme.ink,
			Offset = UDim2.fromOffset(0, 10),
			BlurRadius = UDim.new(0, 18),
			Transparency = 0.6,
			ZIndex = 0,
		}),
	})
	for name, value in options.props or {} do
		(gui :: any)[name] = value
	end
	if options.stitched ~= false then
		Surface.stitch(gui, Theme.thread)
	end
	local top = if options.title or options.onClose then HEADER + padding + 6 else padding
	local body = make("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(padding, top),
		Size = UDim2.new(1, -2 * padding, 1, -top - padding),
		ZIndex = 2,
		Parent = gui,
	})
	local title: TextLabel? = nil
	if options.title then
		title = text("title", options.title, { TextSize = Theme.heading, LayoutOrder = 2 })
		local symbol = options.icon and Icon.new(options.icon, { size = 24 }, { LayoutOrder = 1 })
		local patch = make("Frame", {
			Name = "Title",
			Position = UDim2.fromOffset(padding, padding),
			Size = UDim2.fromOffset(0, HEADER),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = 2,
			Parent = gui,
		}, {
			make("UICorner", { CornerRadius = UDim.new(0, Theme.roundCard) }),
		})
		local row = make("Frame", {
			Name = "Row",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = 2,
			Parent = patch,
		}, {
			make("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 18) }),
			make("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
			}),
			symbol and symbol.gui,
			title,
		})
		local seam = Surface.stitch(patch, Theme.white, 4, Theme.roundCard)
		local thread: any = seam:FindFirstChildOfClass("UIStroke")
		thread.Thickness = 1.5
		Theme.follow(row, function(accent)
			patch.BackgroundColor3 = accent.base
			thread.Color = accent.dark:Lerp(accent.base, 0.35);
			(title :: TextLabel).TextColor3 = accent.on
			if symbol then
				symbol.colour(accent.on, accent.base)
			end
		end)
	end
	local close: Button.Button? = nil
	if options.onClose then
		close = Button({
			icon = "cross",
			round = true,
			sound = "ui_close",
			onClick = options.onClose,
			props = {
				Name = "Close",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -padding, 0, padding),
				Size = UDim2.fromOffset(46, 46),
				ZIndex = 3,
				Parent = gui,
			},
		})
	end
	return {
		gui = gui,
		body = body,
		close = close,
		setTitle = function(words: string)
			if title then
				title.Text = words
			end
		end,
	}
end

-- A flat area on paper that groups things.
function Surface.card(props: make.Props?, children: { any }?): Frame
	local card = make("Frame", { Name = "Card", BackgroundColor3 = Theme.shade }, children)
	make("UICorner", { CornerRadius = UDim.new(0, Theme.roundCard), Parent = card })
	for name, value in props or {} do
		card[name] = value
	end
	return card
end

export type Chip = {
	gui: Frame,
	setText: (text: string) -> (),
	setIcon: (icon: string) -> (),
	setColour: (colour: Color3) -> (),
}

-- A small label with a background, as wide as its text.
function Surface.chip(
	options: {
		text: string,
		icon: string?,
		colour: Color3?, -- `shade` by default
		size: number?, -- of the letters
		props: make.Props?,
	}
): Chip
	local letters = options.size or Theme.small
	local label = text("strong", options.text, { TextSize = letters, LayoutOrder = 2 })
	local symbol = options.icon and Icon.new(options.icon, { size = letters + 3 }, { LayoutOrder = 1 })
	local gui = make("Frame", {
		Name = "Chip",
		Size = UDim2.fromOffset(0, letters + 12),
		AutomaticSize = Enum.AutomaticSize.X,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 11) }),
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 5),
		}),
		symbol and symbol.gui,
		label,
	})
	for name, value in options.props or {} do
		gui[name] = value
	end
	local function setColour(colour: Color3)
		gui.BackgroundColor3 = colour
		label.TextColor3 = Theme.on(colour)
		if symbol then
			symbol.colour(Theme.on(colour), colour)
		end
	end
	setColour(options.colour or Theme.shade)
	return {
		gui = gui,
		setText = function(words: string)
			label.Text = words
		end,
		setIcon = function(icon: string)
			if symbol then
				symbol.set(icon)
			end
		end,
		setColour = setColour,
	}
end

-- A round number at the corner of something: "3 new".
function Surface.badge(words: string, props: make.Props?): TextLabel
	local badge = text("title", words, {
		Name = "Badge",
		TextSize = 13,
		TextColor3 = Theme.white,
		BackgroundColor3 = Theme.bad,
		BackgroundTransparency = 0,
		Size = UDim2.fromOffset(20, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 5,
	})
	make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = badge })
	make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), Parent = badge })
	make("UIStroke", { Color = Theme.paper, Thickness = 2, Parent = badge })
	for name, value in props or {} do
		(badge :: any)[name] = value
	end
	return badge
end

-- "x2": counts double. `letters`: how large. It sticks to the corner of a number, so it does not grow with the player's text size.
function Surface.double(letters: number, props: make.Props?): TextLabel
	local sign = Surface.badge("x2", {
		Name = "Double",
		TextScaled = true,
		TextColor3 = Theme.gold,
		BackgroundColor3 = Theme.ink,
		Size = UDim2.fromOffset(letters + 10, letters + 6),
		AutomaticSize = Enum.AutomaticSize.None,
	})
	make("UITextSizeConstraint", { MaxTextSize = letters, Parent = sign })
	local inside = sign:FindFirstChildOfClass("UIPadding") :: UIPadding
	inside.PaddingLeft, inside.PaddingRight = UDim.new(0, 2), UDim.new(0, 2)
	for name, value in props or {} do
		(sign :: any)[name] = value
	end
	return sign
end

export type Progress = { gui: Frame, set: (value: number, instant: boolean?) -> () }

-- A bar from 0 to 1. Its colour is the accent unless another one is given.
function Surface.progress(options: { value: number?, colour: Color3?, props: make.Props? }): Progress
	local fill = make("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1) }, {
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		make("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(214, 206, 220)),
		}),
	})
	local gui = make("Frame", {
		Name = "Progress",
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundColor3 = Theme.edge,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		make("UIPadding", {
			PaddingLeft = UDim.new(0, 2),
			PaddingRight = UDim.new(0, 2),
			PaddingTop = UDim.new(0, 2),
			PaddingBottom = UDim.new(0, 2),
		}),
		fill,
	})
	for name, value in options.props or {} do
		gui[name] = value
	end
	if options.colour then
		fill.BackgroundColor3 = options.colour
	else
		Theme.follow(fill, function(accent)
			fill.BackgroundColor3 = accent.base
		end)
	end
	local function set(value: number, instant: boolean?)
		local size = UDim2.fromScale(math.clamp(value, 0, 1), 1)
		fill.Visible = value > 0
		if instant then
			fill.Size = size
		else
			Motion.tween(fill, 0.6, { Size = size })
		end
	end
	set(options.value or 0, true)
	return { gui = gui, set = set }
end

export type Price = { gui: Frame, set: (amount: number) -> (), label: TextLabel }

-- A coin and a number.
function Surface.price(amount: number, props: make.Props?, size: number?): Price
	local letters = size or 18
	local label = text("title", tostring(amount), { TextSize = letters, LayoutOrder = 2 })
	local gui = make("Frame", {
		Name = "Price",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, letters + 6),
		AutomaticSize = Enum.AutomaticSize.X,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 5),
		}),
		Icon.new("coin", { size = letters + 4, cut = Theme.darker(Theme.gold, 0.3) }, { LayoutOrder = 1 }).gui,
		label,
	})
	for name, value in props or {} do
		gui[name] = value
	end
	return {
		gui = gui,
		label = label,
		set = function(value: number)
			label.Text = tostring(value)
		end,
	}
end

return Surface
