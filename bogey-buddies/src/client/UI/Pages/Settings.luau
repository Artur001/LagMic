--!strict
--[[
	The player's settings. The most important question comes first and is asked with pictures: how much help do you want?
	Everything works at once; Controllers/Settings saves it.
]]

local Kit = require(script.Parent.Parent.Kit)
local Parts = require(script.Parent.Parts)
local Pictures = require(script.Parent.Pictures)
local Settings = require(script.Parent.Parent.Parent.Controllers.Settings)

local make = Kit.make
local theme = Kit.theme

local HELP = {
	{ id = "big", text = "Lots of help" },
	{ id = "some", text = "A little help" },
	{ id = "none", text = "No help" },
}
local SOUNDS = {
	{ name = "music", icon = "music", words = "Music" },
	{ name = "sounds", icon = "sound", words = "Sounds" },
	{ name = "ambience", icon = "gust", words = "Wind and birds" },
}
local SWITCHES = {
	{ name = "leftHanded", icon = "hand", words = "Buttons for left-handers" },
	{ name = "buttonMode", icon = "crosshair", words = "Aim first, then hit with a button" },
	{ name = "invert", icon = "arrow_up", words = "Push forward to aim instead of pulling back" },
	{ name = "lastPower", icon = "strokes", words = "Show how hard the last hit was" },
	{ name = "otherAims", icon = "friends", words = "Show where the others aim" },
	{ name = "reduceMotion", icon = "eye", words = "Less movement on the screen" },
	{ name = "captions", icon = "sound", words = "Show sounds as small pictures" },
	{ name = "ghost", icon = "ball", words = "Play against a ghost of my best round when I am alone" },
}
local QUALITY: { Parts.Option } = {
	{ value = "auto", text = "Auto" },
	{ value = "low", text = "Simple" },
	{ value = "medium", text = "Good" },
	{ value = "high", text = "Best" },
}

-- What shows a setting at the moment, by its name.
local controls: { [string]: (value: any) -> () } = {}

local function control(name: string, set: (value: any) -> ())
	controls[name] = set
	set(Settings.get(name))
end

local function addHelp(column: ScrollingFrame)
	local group = Parts.group(column, 1, "How much help do you want?", "ball")
	local row = make("Frame", {
		Name = "Help",
		LayoutOrder = 1,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 116),
		Parent = group,
	})
	local cards: { [string]: { gui: TextButton, rim: UIStroke, tick: Frame } } = {}
	for index, level in HELP do
		local rim = make("UIStroke", {
			Color = theme.edge,
			Thickness = 2,
			BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		})
		local tick = make("Frame", {
			Name = "Tick",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -7, 0, 7),
			Size = UDim2.fromOffset(26, 26),
			BackgroundColor3 = theme.good,
			ZIndex = 5,
		}, {
			make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Kit.icon("check", { size = 17, colour = theme.white, cut = theme.good }, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}).gui,
		})
		local gui = make("TextButton", {
			Name = `Help_{level.id}`,
			BackgroundTransparency = 0,
			BackgroundColor3 = theme.white,
			Position = UDim2.new((index - 1) / 3, (index - 1) * 8 / 3, 0, 0),
			Size = UDim2.new(1 / 3, -16 / 3, 1, 0),
			Parent = row,
			Activated = function()
				Kit.sound("ui_click")
				Settings.set("help", level.id)
			end,
		}, {
			make("UICorner", { CornerRadius = UDim.new(0, theme.roundCard) }),
			rim,
			tick,
			Pictures.help(level.id, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 10),
				Size = UDim2.new(1, -20, 0, 70),
			}),
			Kit.text("title", level.text, {
				TextScaled = true, -- three cards beside each other, whatever the size of the letters
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 7, 1, -8),
				Size = UDim2.new(1, -14, 0, 21),
			}),
		})
		cards[level.id] = { gui = gui, rim = rim, tick = tick }
	end
	Kit.text("body", "After the first hit it counts from the next hole on.", {
		LayoutOrder = 2,
		TextSize = 14,
		TextColor3 = theme.muted,
		Size = UDim2.new(1, 0, 0, 20),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = group,
	})
	control("help", function(value)
		for id, card in cards do
			local on = id == value
			card.rim.Color = if on then theme.good else theme.edge
			card.rim.Thickness = if on then 4 else 2
			card.tick.Visible = on
			card.gui.BackgroundColor3 = if on then theme.white else theme.paper
		end
	end)
end

local function addSlider(group: Frame, order: number, name: string, icon: string, words: string, options: any)
	options.value = Settings.get(name)
	options.onChange = function(value: number)
		Settings.set(name, value)
	end
	options.props = { Name = `Slider_{name}` }
	local slider = Kit.slider(options)
	Parts.setting(group, order, icon, words, slider.gui, 0.66)
	control(name, slider.set)
end

local Page = {}

function Page.new(parent: Frame, _: Parts.Host): Parts.Page
	local gui = Parts.page("Settings", parent)
	local column = Parts.column(gui)
	addHelp(column)

	local sounds = Parts.group(column, 2, "What you hear", "sound")
	for index, sound in SOUNDS do
		addSlider(sounds, index, sound.name, sound.icon, sound.words, {})
	end

	local play = Parts.group(column, 3, "How you play", "strokes")
	addSlider(play, 1, "sensitivity", "camera", "Camera speed", { min = 0.5, max = 2, step = 0.1 })
	for index, switch in SWITCHES do
		local toggle = Kit.toggle({
			on = Settings.get(switch.name) == true,
			onChange = function(on)
				Settings.set(switch.name, on)
			end,
			props = { Name = `Switch_{switch.name}` },
		})
		Parts.setting(play, 1 + index, switch.icon, switch.words, toggle.gui)
		control(switch.name, function(value)
			toggle.set(value == true)
		end)
	end

	local look = Parts.group(column, 4, "How it looks", "eye")
	local quality = Parts.choices({
		options = QUALITY,
		selected = Settings.get("quality"),
		onChoose = function(value)
			Settings.set("quality", value)
			return true
		end,
		props = { Name = "Quality", LayoutOrder = 1, Parent = look },
	})
	control("quality", quality.set)
	Parts.words("Choose Simple if the game does not run smoothly.", {
		LayoutOrder = 2,
		TextSize = 14,
		TextColor3 = theme.muted,
		Parent = look,
	})
	return { gui = gui }
end

local function watch(name: string)
	Settings.watch(name, function(value)
		local set = controls[name]
		if set then
			set(value)
		end
	end)
end
for _, name in { "help", "sensitivity", "quality" } do
	watch(name)
end
for _, list in { SOUNDS, SWITCHES } :: { any } do
	for _, entry in list do
		watch(entry.name)
	end
end

return Page
