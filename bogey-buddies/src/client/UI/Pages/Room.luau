--!strict
--[[
	Private rooms. In an open game: open a room, or get into one with its code. In a room: the code to read out, who the
	host is, what is being played, and for the host everything they may change.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Controllers = script.Parent.Parent.Parent.Controllers
local CodePad = require(script.Parent.CodePad)
local Content = require(ReplicatedStorage.Shared.Content)
local CoursePicture = require(script.Parent.Parent.CoursePicture)
local Kit = require(script.Parent.Parent.Kit)
local Modes = require(ReplicatedStorage.Shared.Modes)
local Parts = require(script.Parent.Parts)
local Racer = require(script.Parent.Parent.Racer)
local Social = require(Controllers.Social)
local State = require(Controllers.State)
local ask = require(script.Parent.Ask)

local make = Kit.make
local theme = Kit.theme

type Kind = "open" | "guest" | "host"
type Rule = { name: string, icon: string, words: string, options: { Parts.Option } }

-- The settings as the server knows them (Services/Rooms/HouseRules). Their values are the attributes House<Name>.
local RULES: { Rule } = {
	{
		name = "holes",
		icon = "flag",
		words = "Holes",
		options = {
			{ value = 3, text = "3 holes" },
			{ value = 9, text = "9 holes" },
			{ value = 18, text = "18 holes" },
		},
	},
	{
		name = "clock",
		icon = "clock",
		words = "Clock",
		options = {
			{ value = 1, text = "Normal" },
			{ value = 2, text = "Relaxed" },
			{ value = 0, text = "Off" },
		},
	},
	{
		name = "strokes",
		icon = "strokes",
		words = "Most hits",
		options = {
			{ value = "mode", text = "Auto" },
			{ value = 6, text = "6" },
			{ value = 8, text = "8" },
			{ value = 12, text = "12" },
			{ value = 20, text = "20" },
		},
	},
	{
		name = "bumps",
		icon = "ball",
		words = "Balls bump",
		options = {
			{ value = "mode", text = "Auto" },
			{ value = true, text = "Yes" },
			{ value = false, text = "No" },
		},
	},
}
local SWITCHES = {
	{ name = "bots", icon = "bot", words = "Practice robots play along" },
	{ name = "voting", icon = "vote", words = "Everybody votes for the next course" },
	{ name = "friends", icon = "friends", words = "Friends may come in without the code" },
}
local MODE_ORDER = { "Classic", "Party", "Rush" }

type View = {
	gui: Frame,
	host: Parts.Host,
	active: boolean, -- the player is looking at it
	kind: Kind?,
	content: Frame?,
	refresh: (() -> ())?, -- fills in what can change without another layout
	listen: ((on: boolean) -> ())?,
}

local me = Players.LocalPlayer
local view: View? = nil
local pick: { course: string, mode: string }? = nil -- what the host has tapped so far

local function kindOfRoom(): Kind
	local host = State.get("HostId") or 0
	return if host == 0 then "open" elseif host == me.UserId then "host" else "guest"
end

local function house(name: string): any
	return State.get(`House{string.upper(string.sub(name, 1, 1))}{string.sub(name, 2)}`)
end

-- "482735" as people read it aloud.
local function readable(code: string): string
	return `{string.sub(code, 1, 3)} {string.sub(code, 4)}`
end

local function hostRecord(): State.Record?
	for _, record in State.records() do
		if record:GetAttribute("UserId") == State.get("HostId") then
			return record
		end
	end
	return nil
end

-- In an open game ------------------------------------------------------------------------

local function buildOpen(parent: Frame, current: View)
	local height = math.min(parent.AbsoluteSize.Y / Kit.display.factor, 330)
	local card = Kit.card({ Name = "OpenRoom", Size = UDim2.new(0.42, -5, 0, height), Parent = parent })
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 12),
		Parent = card,
	})
	Kit.icon("room", { size = if current.host.narrow then 48 else 84, cut = theme.shade }, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Parent = card,
	})
	-- Fills the place between the door and the button, whatever the size of the letters.
	local above = if current.host.narrow then 58 else 104
	Kit.text("body", "A game of your own. Only your friends and people with the code can come in.", {
		Name = "About",
		Position = UDim2.fromOffset(0, above),
		Size = UDim2.new(1, 0, 0, math.min(height - above - 80, 100)),
		TextScaled = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = card,
	})
	Kit.button({
		text = "Open a room",
		kind = "main",
		onClick = function()
			ask("CreateRoom")
		end,
		props = {
			Name = "OpenButton",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 52),
			Parent = card,
		},
	})

	local side = make("Frame", {
		Name = "Join",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.42, 0) + UDim2.fromOffset(7, 0),
		Size = UDim2.new(0.58, -7, 0, height),
		Parent = parent,
	})
	local pad = CodePad(height, function(code)
		return (ask("JoinRoom", code))
	end)
	pad.gui.Size = UDim2.fromScale(1, 1)
	pad.gui.Parent = side
	current.listen = pad.listen
end

-- In a room -------------------------------------------------------------------------------

local function addCode(column: ScrollingFrame, updates: { () -> () })
	local card = Kit.card({
		Name = "Code",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 128),
		Parent = column,
	})
	local canCopy = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	local words = if canCopy
		then "Tell your friends this code, or mark it and copy it with Ctrl+C"
		else "Tell your friends this code"
	Kit.text("strong", words, {
		TextSize = 14,
		TextColor3 = theme.muted,
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 0, 18),
		Parent = card,
	})
	-- Roblox lets nobody write to the clipboard, but in a box that cannot be edited people can mark and copy the text.
	local code: TextBox = make("TextBox", {
		Name = "RoomCode",
		FontFace = theme.fonts.title,
		TextSize = 42,
		TextEditable = false,
		ClearTextOnFocus = false,
		Selectable = false,
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 0, 46),
		Parent = card,
	})
	local waiting = Kit.spinner(28, theme.muted, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(0, 50) + UDim2.fromScale(0.5, 0),
		Parent = card,
	})
	Kit.button({
		text = "Invite friends",
		icon = "invite",
		kind = "main",
		size = "small",
		onClick = function()
			Social.invite()
		end,
		props = {
			Name = "InviteToRoom",
			Position = UDim2.fromOffset(10, 76),
			Size = UDim2.new(0.5, -14, 0, 44),
			Parent = card,
		},
	})
	Kit.button({
		text = "Leave the room",
		icon = "home",
		size = "small",
		onClick = function()
			Kit.dialog({
				title = "Leave the room?",
				icon = "home",
				text = "You go on playing in an open game. With the code you can come back at any time.",
				choices = {
					{ text = "Stay" },
					{
						text = "Leave",
						kind = "main",
						onClick = function()
							ask("LeaveRoom")
						end,
					},
				},
			})
		end,
		props = {
			Name = "LeaveRoom",
			Position = UDim2.new(0.5, 4, 0, 76),
			Size = UDim2.new(0.5, -14, 0, 44),
			Parent = card,
		},
	})
	table.insert(updates, function()
		local digits = State.get("RoomCode") or ""
		code.Text = if digits ~= "" then readable(digits) else ""
		waiting.Visible = digits == ""
	end)
end

local function addHost(column: ScrollingFrame, updates: { () -> () })
	local card = Kit.card({
		Name = "Host",
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 52),
		Parent = column,
	})
	local avatar = Kit.avatar(nil, 36, { Position = UDim2.fromOffset(10, 8), Parent = card })
	Kit.icon(
		"crown",
		{ size = 24, cut = theme.shade },
		{ Position = UDim2.fromOffset(56, 14), Parent = card }
	)
	local words = Kit.text("strong", "", {
		Position = UDim2.fromOffset(88, 0),
		Size = UDim2.new(1, -96, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = card,
	})
	table.insert(updates, function()
		local record = hostRecord()
		if record then
			avatar.set(Racer.who(record))
			words.Text = if Racer.isMe(record)
				then "You are the host. You choose what we play!"
				else `{Racer.name(record)} is the host and chooses what we play.`
		else
			words.Text = "The host is on the way."
		end
	end)
end

local function wordFor(rule: Rule, value: any): string
	for _, option in rule.options do
		if option.value == value then
			return option.text or ""
		end
	end
	return tostring(value)
end

-- Guests see what is set, but nothing they could press.
local function addRulesToRead(column: ScrollingFrame, updates: { () -> () })
	local group = Parts.group(column, 3, "In this room", "gear")
	for index, rule in RULES do
		local value = Kit.text("title", "", {
			Size = UDim2.fromOffset(160, 24),
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		Parts.setting(group, index, rule.icon, rule.words, value).Size = UDim2.new(1, 0, 0, 30)
		table.insert(updates, function()
			local words = wordFor(rule, house(rule.name))
			-- A match goes on with as many holes as it began with.
			local later = rule.name == "holes" and house("holes") ~= State.get("HoleCount")
			value.Text = if later then `{words}, next time` else words
		end)
	end
	for index, switch in SWITCHES do
		local value = Kit.text("title", "", {
			Size = UDim2.fromOffset(60, 24),
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		Parts.setting(group, 10 + index, switch.icon, switch.words, value).Size = UDim2.new(1, 0, 0, 30)
		table.insert(updates, function()
			value.Text = if house(switch.name) then "Yes" else "No"
		end)
	end
end

local function addRules(column: ScrollingFrame, updates: { () -> () })
	local group = Parts.group(column, 5, "Rules of the room", "gear")
	for index, rule in RULES do
		local choices = Parts.choices({
			options = rule.options,
			selected = house(rule.name),
			onChoose = function(value)
				return (ask("House", { [rule.name] = value }))
			end,
		})
		Parts.setting(group, 2 * index, rule.icon, rule.words, choices.gui, 0.7)
		if rule.name == "holes" then
			Parts.words("The number of holes counts from the next match on.", {
				Name = "Later",
				LayoutOrder = 2 * index - 1, -- above, so that a phone shows it together with the choice
				TextSize = 13,
				TextColor3 = theme.muted,
				Parent = group,
			})
		end
		table.insert(updates, function()
			choices.set(house(rule.name))
		end)
	end
	for index, switch in SWITCHES do
		local toggle: Kit.Toggle
		toggle = Kit.toggle({
			on = house(switch.name) == true,
			onChange = function(on)
				if not ask("House", { [switch.name] = on }) then
					toggle.set(house(switch.name) == true)
				end
			end,
			props = { Name = `Switch_{switch.name}` },
		})
		Parts.setting(group, 20 + index, switch.icon, switch.words, toggle.gui)
		table.insert(updates, function()
			toggle.set(house(switch.name) == true)
		end)
	end
end

local function addNext(column: ScrollingFrame, updates: { () -> () })
	local group = Parts.group(column, 3, "What do we play next?", "flag")
	local courses = Content.courses()
	local columns = if #courses == 4 then 4 else 3 -- nobody stands alone in the second line
	local tiles = make("Frame", {
		Name = "Courses",
		LayoutOrder = 1,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, math.ceil(#courses / columns) * 102 - 8),
		Parent = group,
	})
	local rims: { [string]: { rim: UIStroke, tick: Frame } } = {}
	local chosen = pick or { course = "", mode = State.get("Mode") or "Classic" }
	pick = chosen
	local start: Kit.Button
	local modes: Parts.Choices
	local function show()
		local ready = State.get("NextCourse") or ""
		for id, parts in rims do
			local on = id == chosen.course
			parts.rim.Color = if on then theme.good else theme.edge
			parts.rim.Thickness = if on then 4 else 2
			parts.tick.Visible = on
		end
		modes.set(chosen.mode)
		local same = chosen.course ~= "" and ready == chosen.course and State.get("NextMode") == chosen.mode
		start.setEnabled(chosen.course ~= "" and not same)
		start.setText(if same then "Comes next!" else "Play this next")
		start.setIcon(if same then "check" else "play")
	end
	for index, course in courses do
		local place, line = (index - 1) % columns, (index - 1) // columns
		local rim = make("UIStroke", { Color = theme.edge, Thickness = 2 })
		local tick = make("Frame", {
			Name = "Tick",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -5, 0, 5),
			Size = UDim2.fromOffset(24, 24),
			BackgroundColor3 = theme.good,
			ZIndex = 5,
			Visible = false,
		}, {
			make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Kit.icon("check", { size = 16, colour = theme.white, cut = theme.good }, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}).gui,
		})
		rims[course.id] = { rim = rim, tick = tick }
		make("TextButton", {
			Name = `Course_{course.id}`,
			BackgroundTransparency = 0,
			BackgroundColor3 = theme.white,
			Position = UDim2.new(place / columns, place * 8 / columns, 0, line * 102),
			Size = UDim2.new(1 / columns, -(columns - 1) * 8 / columns, 0, 94),
			Parent = tiles,
			Activated = function()
				Kit.sound("ui_click")
				chosen.course = course.id
				show()
			end,
		}, {
			make("UICorner", { CornerRadius = UDim.new(0, 12) }),
			rim,
			CoursePicture(course, { Size = UDim2.new(1, 0, 0, 68) }, 12),
			Kit.text("strong", course.name, {
				TextSize = 13,
				Position = UDim2.fromOffset(2, 70),
				Size = UDim2.new(1, -4, 0, 22),
			}),
			tick,
		})
	end
	local options: { Parts.Option } = {}
	for _, id in MODE_ORDER do
		table.insert(options, { value = id, text = Modes[id].name, icon = Modes[id].icon })
	end
	modes = Parts.choices({
		options = options,
		selected = chosen.mode,
		onChoose = function(mode)
			chosen.mode = mode
			show()
			return true
		end,
		props = { LayoutOrder = 2, Parent = group },
	})
	start = Kit.button({
		text = "Play this next",
		icon = "play",
		kind = "good",
		onClick = function()
			if ask("Host", "Next", chosen.course, chosen.mode) then
				show()
			end
		end,
		props = {
			Name = "PlayNext",
			LayoutOrder = 3,
			Size = UDim2.new(1, 0, 0, 50),
			Parent = group,
		},
	})
	table.insert(updates, show)
end

local function sure(title: string, words: string, yes: string, command: string, argument: any?)
	Kit.dialog({
		title = title,
		icon = "help",
		text = words,
		choices = {
			{ text = "No" },
			{
				text = yes,
				kind = "main",
				onClick = function()
					ask("Host", command, argument)
				end,
			},
		},
	})
end

local function addNow(column: ScrollingFrame, updates: { () -> () })
	local row = make("Frame", {
		Name = "Now",
		LayoutOrder = 4,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 48),
		Parent = column,
	})
	local skip = Kit.button({
		text = "Skip this hole",
		icon = "skip",
		size = "small",
		onClick = function()
			ask("Host", "SkipHole")
		end,
		props = { Name = "SkipHole", Size = UDim2.new(0.5, -4, 0, 48), Parent = row },
	})
	local stop = Kit.button({
		text = "End this match",
		icon = "trophy",
		size = "small",
		onClick = function()
			sure(
				"End this match?",
				"Everybody goes to the prize ceremony, and then the next course begins.",
				"End it",
				"EndMatch"
			)
		end,
		props = {
			Name = "EndMatch",
			Position = UDim2.new(0.5, 4, 0, 0),
			Size = UDim2.new(0.5, -4, 0, 48),
			Parent = row,
		},
	})
	table.insert(updates, function()
		local phase = State.get("Phase")
		skip.setEnabled(phase == "Play")
		stop.setEnabled(phase == "Play" or phase == "HoleResult")
	end)
end

local function addGuests(column: ScrollingFrame, updates: { () -> () })
	local group = Parts.group(column, 6, "Players", "friends")
	local shownFor = ""
	table.insert(updates, function()
		local guests = {}
		local key = ""
		for _, record in State.records() do
			local userId = record:GetAttribute("UserId") :: number? or 0
			if userId ~= 0 and userId ~= me.UserId then
				table.insert(guests, record)
				key ..= `{userId} `
			end
		end
		group.Visible = #guests > 0
		if key == shownFor then
			return
		end
		shownFor = key
		for _, child in group:GetChildren() do
			if child.Name == "Guest" then
				child:Destroy()
			end
		end
		for index, record in guests do
			local who = Racer.who(record)
			make("Frame", {
				Name = "Guest",
				LayoutOrder = index,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 46),
				Parent = group,
			}, {
				Kit.avatar(who, 34, { Position = UDim2.fromOffset(2, 6) }).gui,
				Kit.text("strong", who.name, {
					AutoLocalize = false,
					Position = UDim2.fromOffset(48, 0),
					Size = UDim2.new(1, -180, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
				}),
				Kit.button({
					text = "Remove",
					icon = "cross",
					size = "small",
					onClick = function()
						sure(
							`Remove {who.name}?`,
							"They go to an open game and cannot come back into this room.",
							"Remove",
							"Kick",
							who.userId
						)
					end,
					props = {
						Name = `Remove_{who.userId}`,
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.new(1, 0, 0, 1),
						Size = UDim2.fromOffset(122, 44),
					},
				}).gui,
			})
		end
	end)
end

local function buildRoom(parent: Frame, current: View, kind: Kind)
	local column = Parts.column(parent)
	local updates: { () -> () } = {}
	addCode(column, updates)
	addHost(column, updates)
	if kind == "host" then
		addNext(column, updates)
		addNow(column, updates)
		addRules(column, updates)
		addGuests(column, updates)
	else
		addRulesToRead(column, updates)
	end
	current.refresh = function()
		for _, update in updates do
			update()
		end
	end
end

-- -------------------------------------------------------------------------------------------

local function refresh()
	local current = view
	if not current or not current.active then
		return
	end
	local kind = kindOfRoom()
	if kind ~= current.kind then
		if current.listen then
			current.listen(false)
		end
		if current.content then
			current.content:Destroy()
		end
		current.kind, current.refresh, current.listen = kind, nil, nil
		local content = Parts.page("Content", current.gui)
		current.content = content
		if kind == "open" then
			buildOpen(content, current)
		else
			buildRoom(content, current, kind)
		end
	end
	if current.refresh then
		current.refresh()
	end
	if current.listen then
		current.listen(true)
	end
end

local waiting = false
local function refreshSoon()
	if not waiting then
		waiting = true
		task.defer(function()
			waiting = false
			refresh()
		end)
	end
end

local Room = {}

function Room.new(parent: Frame, host: Parts.Host): Parts.Page
	local gui = Parts.page("Room", parent)
	local mine: View = {
		gui = gui,
		host = host,
		active = false,
		kind = nil,
		content = nil,
		refresh = nil,
		listen = nil,
	}
	view = mine
	return {
		gui = gui,
		show = function()
			mine.active = true
			refresh()
		end,
		hide = function()
			mine.active = false
			if mine.listen then
				mine.listen(false)
			end
		end,
	}
end

for _, name in
	{
		"HostId",
		"RoomCode",
		"Phase",
		"NextCourse",
		"NextMode",
		"HoleCount",
		"HouseHoles",
		"HouseClock",
		"HouseStrokes",
		"HouseBumps",
		"HouseBots",
		"HouseVoting",
		"HouseFriends",
	}
do
	State.watch(name, refreshSoon)
end
State.racerAdded:connect(refreshSoon)
State.racerRemoved:connect(refreshSoon)

return Room
