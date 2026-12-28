--!strict
--[[
	How to play: four moving pictures for the device in use, the buttons worth knowing, the ways to play and the party items
	in one line each. Pictures first; the words are for those who can read them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Items = require(ReplicatedStorage.Shared.Items)
local Kit = require(script.Parent.Parent.Kit)
local Modes = require(ReplicatedStorage.Shared.Modes)
local Parts = require(script.Parent.Parts)
local Pictures = require(script.Parent.Pictures)

local make = Kit.make
local theme = Kit.theme

type Device = Pictures.Device
type View = {
	gui: Frame,
	device: Device?,
	active: boolean, -- the player is looking at it
	column: ScrollingFrame?,
	plays: { (on: boolean) -> () },
}

local LESSONS: { Pictures.Lesson } = { "Pull", "Power", "Look", "Back" }
local MODE_ORDER = { "Classic", "Party", "Rush" }

-- Buttons are called "Cross" on some gamepads and "A" on others; Roblox knows which one is connected.
local function button(code: Enum.KeyCode): string
	local ok, name = pcall(function(): string
		return UserInputService:GetStringForKeyCode(code)
	end)
	if not ok or type(name) ~= "string" or name == "" then
		name = code.Name
	end
	local short = string.gsub(name, "^Button", "")
	return short
end

local function wordsFor(device: Device): { [Pictures.Lesson]: string }
	if device == "Touch" then
		return {
			Pull = "Put a finger on the ball, pull back and let go.",
			Power = "Pull further and the ball rolls further.",
			Look = "Drag beside the ball to look around. Two fingers zoom.",
			Back = "Ball in a bad spot? This button puts it back.",
		}
	elseif device == "Mouse" then
		return {
			Pull = "Hold the left mouse button, pull back and let go.",
			Power = "Pull further and the ball rolls further.",
			Look = "Hold the right mouse button to look around. The wheel zooms.",
			Back = "Ball in a bad spot? Hold R and it goes back.",
		}
	end
	local hit = button(Enum.KeyCode.ButtonA)
	return {
		Pull = `Hold {hit}, pull the left stick back and let go of {hit}.`,
		Power = "Pull further and the ball rolls further.",
		Look = "Look around with the right stick.",
		Back = `Ball in a bad spot? Hold {button(Enum.KeyCode.ButtonX)} and it goes back.`,
	}
end

local function keysFor(device: Device): { { string } }
	if device == "Mouse" then
		return {
			{ "M", "Menu" },
			{ "Tab", "Score card" },
			{ "G", "Cheer and wave" },
			{ "E", "Use a party item" },
			{ "F", "Look around freely" },
			{ "Q  E", "Watch the others" },
		}
	elseif device == "Gamepad" then
		return {
			{ "D-pad down", "Menu" },
			{ button(Enum.KeyCode.ButtonSelect), "Score card" },
			{ "D-pad up", "Cheer and wave" },
			{ button(Enum.KeyCode.ButtonR2), "Use a party item" },
			{ button(Enum.KeyCode.ButtonY), "Look around freely" },
			{
				`{button(Enum.KeyCode.ButtonL1)}  {button(Enum.KeyCode.ButtonR1)}`,
				"Zoom, or watch the others",
			},
		}
	end
	return {}
end

local function currentDevice(): Device
	local input = UserInputService.PreferredInput
	return if input == Enum.PreferredInput.Touch
		then "Touch"
		elseif input == Enum.PreferredInput.Gamepad then "Gamepad"
		else "Mouse"
end

local function addLine(
	parent: Instance,
	order: number,
	icon: string,
	colour: Color3,
	name: string,
	words: string
)
	make("Frame", {
		Name = "Line",
		LayoutOrder = order,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 50),
		Parent = parent,
	}, {
		make("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(40, 40),
			BackgroundColor3 = colour,
		}, {
			make("UICorner", { CornerRadius = UDim.new(0, 11) }),
			Kit.icon(icon, { size = 26, colour = theme.on(colour), cut = colour }, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}).gui,
		}),
		Kit.text("title", name, {
			TextSize = 16,
			Position = UDim2.fromOffset(52, 0),
			Size = UDim2.new(1, -52, 0, 25),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
		Kit.text("body", words, {
			TextSize = 15,
			TextColor3 = theme.muted,
			Position = UDim2.fromOffset(52, 24),
			Size = UDim2.new(1, -52, 0, 25),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
	})
end

local function addKeys(column: ScrollingFrame, device: Device)
	local keys = keysFor(device)
	if #keys == 0 then
		return
	end
	local group = Parts.group(column, 2, "Good to know", "help")
	for index, entry in keys do
		make("Frame", {
			Name = "Key",
			LayoutOrder = index,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 30),
			Parent = group,
		}, {
			Kit.chip({
				text = entry[1],
				colour = theme.white,
				size = 15,
				props = { Position = UDim2.fromOffset(0, 1) },
			}).gui,
			Kit.text("strong", entry[2], {
				Position = UDim2.fromOffset(124, 0),
				Size = UDim2.new(1, -124, 1, 0),
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
		})
	end
end

local view: View? = nil

local function play(current: View, on: boolean)
	for _, picture in current.plays do
		picture(on)
	end
end

local function build(current: View, device: Device)
	if current.column then
		current.column:Destroy()
	end
	table.clear(current.plays)
	current.device = device
	local column = Parts.column(current.gui)
	current.column = column

	local words = wordsFor(device)
	local lessons = make("Frame", {
		Name = "Lessons",
		LayoutOrder = 1,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 2 * 192 + 8),
		Parent = column,
	})
	for index, lesson in LESSONS do
		local picture, playPicture = Pictures.lesson(lesson, device, {
			Position = UDim2.fromOffset(8, 8),
			Size = UDim2.new(1, -16, 0, 116),
		})
		table.insert(current.plays, playPicture)
		local card = Kit.card({
			Name = `Lesson_{lesson}`,
			Position = UDim2.new(
				(index - 1) % 2 / 2,
				if index % 2 == 0 then 4 else 0,
				0,
				(index - 1) // 2 * 200
			),
			Size = UDim2.new(0.5, -4, 0, 192),
			Parent = lessons,
		}, {
			picture,
			Kit.text("strong", words[lesson], {
				TextSize = 14,
				TextWrapped = true,
				Position = UDim2.fromOffset(10, 125),
				Size = UDim2.new(1, -20, 0, 64),
			}),
		})
		Kit.badge(tostring(index), {
			Position = UDim2.fromOffset(4, 4),
			BackgroundColor3 = theme.info,
			Size = UDim2.fromOffset(26, 26),
			TextSize = 16,
			Parent = card,
		})
	end
	addKeys(column, device)

	local modes = Parts.group(column, 3, "Ways to play", "flag")
	for index, id in MODE_ORDER do
		local mode = Modes[id]
		addLine(modes, index, mode.icon, theme.gold, mode.name, mode.tagline)
	end
	local items = Parts.group(column, 4, "Party items", "party")
	Parts.words("Roll through a present to get one.", { LayoutOrder = 0, TextSize = 15, Parent = items })
	for index, id in Items.ORDER do
		local item = Items.get(id)
		if item then
			addLine(items, index, item.icon, Color3.fromHex(item.colour), item.name, item.text)
		end
	end
	play(current, current.active)
end

local Help = {}

function Help.new(parent: Frame, _: Parts.Host): Parts.Page
	local current: View = {
		gui = Parts.page("Help", parent),
		device = nil,
		active = false,
		column = nil,
		plays = {},
	}
	view = current
	return {
		gui = current.gui,
		show = function()
			current.active = true
			local device = currentDevice()
			if device ~= current.device then
				build(current, device)
			else
				play(current, true)
			end
		end,
		hide = function()
			current.active = false
			play(current, false)
		end,
	}
end

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	local current = view
	if current and current.active and currentDevice() ~= current.device then
		build(current, currentDevice())
	end
end)

return Help
