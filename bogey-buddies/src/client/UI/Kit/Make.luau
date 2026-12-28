--!strict
--[[
	Creates instances from tables: make("Frame", { Size = ... }, { child, child }).
	Functions connect to the event of that name. Ugly engine defaults are replaced here once.
]]

local Theme = require(script.Parent.Theme)

local DEFAULTS: { [string]: { [string]: any } } = {
	Frame = { BorderSizePixel = 0, BackgroundColor3 = Theme.paper },
	CanvasGroup = { BorderSizePixel = 0, BackgroundTransparency = 1 },
	ImageLabel = { BorderSizePixel = 0, BackgroundTransparency = 1 },
	ViewportFrame = { BorderSizePixel = 0, BackgroundTransparency = 1 },
	TextLabel = {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		FontFace = Theme.fonts.body,
		TextSize = Theme.body,
		TextColor3 = Theme.ink,
		Text = "",
	},
	TextButton = { BorderSizePixel = 0, BackgroundTransparency = 1, AutoButtonColor = false, Text = "" },
	TextBox = {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		FontFace = Theme.fonts.strong,
		TextSize = Theme.body,
		TextColor3 = Theme.ink,
		PlaceholderColor3 = Theme.muted,
		Text = "",
	},
	ScrollingFrame = {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Theme.edge,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
		Selectable = false,
	},
	UIListLayout = { SortOrder = Enum.SortOrder.LayoutOrder },
	UIGridLayout = { SortOrder = Enum.SortOrder.LayoutOrder },
	UIStroke = { ApplyStrokeMode = Enum.ApplyStrokeMode.Border },
	ScreenGui = { ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling },
}

export type Props = { [string]: any }

local function make(class: string, props: Props?, children: { any }?): any
	local instance: any = Instance.new(class :: any)
	for name, value in DEFAULTS[class] or {} do
		instance[name] = value
	end
	for name, value in props or {} do
		if name == "Parent" then
			continue
		elseif type(value) == "function" then
			instance[name]:Connect(value)
		else
			instance[name] = value
		end
	end
	for _, child in children or {} do
		if child then -- so that callers can write `condition and make(...)`
			child.Parent = instance
		end
	end
	if props and props.Parent then
		instance.Parent = props.Parent
	end
	return instance
end

return make
