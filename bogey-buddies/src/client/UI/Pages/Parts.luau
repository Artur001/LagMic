--!strict
--[[
	What the pages of the menu are put together from. A page is a table with its `gui`, which fills the space it gets
	(at least 440 x 230 units), and functions that the menu calls when the page comes and goes.
]]

local GuiService = game:GetService("GuiService")

local Kit = require(script.Parent.Parent.Kit)

local make = Kit.make
local theme = Kit.theme

export type Page = {
	gui: Frame,
	show: (() -> ())?, -- the page is in front now
	hide: (() -> ())?,
}

-- What the menu offers its pages.
export type Host = {
	go: (page: string) -> (), -- shows another page
	narrow: boolean, -- a phone: little height
}

local Parts = {}

local RING = 6 -- lists cut off what sticks out, and the ring around a selected button does

function Parts.page(name: string, parent: Instance): Frame
	return make("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = parent,
	})
end

-- A scrolling column: things put into it lie below each other.
function Parts.column(parent: Instance, gap: number?, props: Kit.Props?): ScrollingFrame
	local column: ScrollingFrame = make("ScrollingFrame", { Name = "Column", Size = UDim2.fromScale(1, 1) })
	for name, value in props or {} do
		(column :: any)[name] = value
	end
	make("UIPadding", {
		PaddingLeft = UDim.new(0, RING),
		PaddingRight = UDim.new(0, RING),
		PaddingTop = UDim.new(0, RING),
		PaddingBottom = UDim.new(0, RING),
		Parent = column,
	})
	local layout: UIListLayout = make("UIListLayout", { Padding = UDim.new(0, gap or 10), Parent = column })
	local function fit()
		local height = layout.AbsoluteContentSize.Y / Kit.display.factor
		column.CanvasSize = UDim2.fromOffset(0, math.ceil(height) + 2 * RING)
	end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
	fit()
	column.Parent = parent
	return column
end

-- A card as high as what is in it.
function Parts.group(parent: Instance, order: number, title: string?, icon: string?): Frame
	local group = Kit.card({
		Name = "Group",
		LayoutOrder = order,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = parent,
	}, {
		make("UIPadding", {
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 12),
			PaddingTop = UDim.new(0, 10),
			PaddingBottom = UDim.new(0, 12),
		}),
		make("UIListLayout", { Padding = UDim.new(0, 8) }),
	})
	if title then
		local row = make("Frame", {
			Name = "Heading",
			LayoutOrder = -1,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 28),
			Parent = group,
		}, {
			Kit.text("title", title, {
				Size = UDim2.new(1, if icon then -32 else 0, 1, 0),
				Position = UDim2.fromOffset(if icon then 32 else 0, 0),
				TextSize = 18,
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
		})
		if icon then
			Kit.icon(icon, { size = 24, cut = theme.shade }, { Parent = row })
		end
	end
	return group
end

-- Running text that takes as many lines as it needs.
function Parts.words(words: string, props: Kit.Props?): TextLabel
	local all: Kit.Props = {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for name, value in props or {} do
		all[name] = value
	end
	return Kit.text("body", words, all)
end

-- A picture and a name at the left, something to set at the right. `share`: how much of the width the right side gets.
function Parts.setting(
	parent: Instance,
	order: number,
	icon: string,
	words: string,
	control: GuiObject,
	share: number?
): Frame
	local row = make("Frame", {
		Name = "Setting",
		LayoutOrder = order,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 46),
		Parent = parent,
	}, {
		Kit.icon(icon, { size = 24, cut = theme.shade }, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
		}).gui,
		Kit.text("strong", words, {
			Name = "Words",
			Position = UDim2.fromOffset(34, 0),
			Size = UDim2.new(1 - (share or 0), if share then -40 else -108, 1, 0),
			TextWrapped = true,
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
	})
	control.AnchorPoint = Vector2.new(1, 0.5)
	control.Position = UDim2.fromScale(1, 0.5)
	if share then
		control.Size = UDim2.new(share, 0, 0, control.Size.Y.Offset)
	end
	control.Parent = row
	return row
end

export type Tab = { gui: TextButton, select: (on: boolean) -> () }

--[[
	A button of which one in a row is pressed in. Some pictures are golden, and so is the accent of some courses: the chosen
	button therefore shows its picture in the colour of its letters.
]]
function Parts.tab(options: Kit.ButtonOptions): Tab
	local name = options.icon
	options.icon = nil
	local button = Kit.button(options)
	local pictures: { Kit.Icon } = {}
	if name then
		local face = button.gui:FindFirstChild("Face")
		local size = if options.text then 20 else 24
		for index = 1, 2 do
			pictures[index] = Kit.icon(
				name,
				{ size = size, cut = theme.white, plain = index == 2 },
				{ LayoutOrder = 1, Parent = face }
			)
		end
	end
	local function choose(on: boolean)
		button.setKind(if on then "main" else "plain")
		for index, picture in pictures do
			picture.gui.Visible = on == (index == 2)
		end
	end
	if name then
		Kit.follow(pictures[2].gui, function(accent)
			pictures[2].colour(accent.on, accent.base)
		end)
	end
	choose(false)
	return { gui = button.gui, select = choose }
end

export type Option = { value: any, text: string?, icon: string? }
export type Choices = { gui: Frame, set: (value: any) -> () }

--[[
	Buttons side by side, all equally wide, of which one is chosen. `onChoose` may wait: then the button shows that it is
	busy, and the choice counts when `set` is called or when `onChoose` returns true.
]]
function Parts.choices(options: {
	options: { Option },
	selected: any,
	onChoose: (value: any) -> boolean?,
	props: Kit.Props?,
}): Choices
	local count = #options.options
	local gui = make("Frame", {
		Name = "Choices",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 44),
	})
	for name, value in options.props or {} do
		gui[name] = value
	end
	local buttons: { [any]: Tab } = {}
	local selected = options.selected
	local function set(value: any)
		selected = value
		for other, button in buttons do
			button.select(other == value)
		end
	end
	for index, option in options.options do
		buttons[option.value] = Parts.tab({
			text = option.text,
			icon = option.icon,
			size = "small",
			onClick = function()
				if option.value ~= selected and options.onChoose(option.value) then
					set(option.value)
				end
			end,
			props = {
				Name = `Choice_{option.value}`,
				Position = UDim2.new((index - 1) / count, if index > 1 then 3 else 0, 0, 0),
				Size = UDim2.new(1 / count, if index == 1 or index == count then -3 else -6, 0, 44),
				Parent = gui,
			},
		})
	end
	set(selected)
	return { gui = gui, set = set }
end

-- A friendly word where a list would be, with a picture and maybe a button below it.
function Parts.notice(icon: string, words: string, props: Kit.Props?, button: Kit.Button?): Frame
	local notice = make("Frame", {
		Name = "Notice",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		make("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 10),
		}),
		Kit.icon(icon, { size = 44, colour = theme.muted }, { LayoutOrder = 1 }).gui,
		Kit.text("strong", words, {
			LayoutOrder = 2,
			Size = UDim2.fromScale(0.8, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			TextColor3 = theme.muted,
		}),
	})
	if button then
		button.gui.LayoutOrder = 3
		button.gui.Parent = notice
	end
	for name, value in props or {} do
		notice[name] = value
	end
	return notice
end

function Parts.clear(parent: Instance, class: string?)
	for _, child in parent:GetChildren() do
		if child:IsA(class or "GuiObject") then
			child:Destroy()
		end
	end
end

-- Whether the thing that a gamepad has selected lies in here.
function Parts.holdsSelection(gui: GuiObject): boolean
	local selected = GuiService.SelectedObject
	return selected ~= nil and selected:IsDescendantOf(gui)
end

-- Lists hide rows they no longer need. If a gamepad stood on one of them, it needs a new place.
function Parts.keepSelection(gui: GuiObject)
	local selected = GuiService.SelectedObject
	if not selected or not Parts.holdsSelection(gui) then
		return
	end
	local above: Instance? = selected
	while above and above ~= gui do
		if above:IsA("GuiObject") and not above.Visible then
			GuiService.SelectedObject = nil -- the menu chooses another one
			return
		end
		above = above.Parent
	end
end

return Parts
