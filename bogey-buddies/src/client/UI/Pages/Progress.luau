--!strict
--[[
	What one has reached: level, today's goals, the medals of every course with what is missing for the next one, numbers to
	be proud of, and the lists of the best players.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent.Parent.Parent.Controllers
local Colours = require(ReplicatedStorage.Shared.Colours)
local Content = require(ReplicatedStorage.Shared.Content)
local CoursePicture = require(script.Parent.Parent.CoursePicture)
local PatchPicture = require(script.Parent.Parent.PatchPicture)
local Kit = require(script.Parent.Parent.Kit)
local Mastery = require(ReplicatedStorage.Shared.Mastery)
local Missions = require(ReplicatedStorage.Shared.Missions)
local Parts = require(script.Parent.Parts)
local Profile = require(ReplicatedStorage.Shared.Profile)
local Rules = require(ReplicatedStorage.Shared.Rules)
local State = require(Controllers.State)
local Store = require(script.Parent.Store)
local ask = require(script.Parent.Ask)

local make = Kit.make
local theme = Kit.theme

type Section = { gui: Frame, refresh: (profile: Profile.Profile) -> () }
type View = {
	gui: Frame,
	host: Parts.Host,
	active: boolean, -- the player is looking at it
	body: Frame,
	loading: Frame,
	sections: { [string]: Section },
}

local TABS: { Parts.Option } = {
	{ value = "Today", text = "Goals", icon = "star" },
	{ value = "Medals", text = "Medals", icon = "medal_gold" },
	{ value = "Numbers", text = "Me", icon = "strokes" },
	{ value = "Boards", text = "Best", icon = "crown" },
}

local view: View? = nil
local tab = "Today"

-- Goals ---------------------------------------------------------------------------------

local function hoursLeft(): string
	local minutes = math.ceil(Missions.secondsLeft() / 60)
	return if minutes >= 60 then `{minutes // 60} h {minutes % 60} min` else `{minutes} min`
end

type Goal = {
	gui: Frame,
	icon: Kit.Icon,
	text: TextLabel,
	bar: Kit.Progress,
	count: TextLabel,
	button: Kit.Button,
	done: Frame,
}

local function newGoal(index: number, parent: Instance): Goal
	local icon = Kit.icon("star", { size = 30, cut = theme.shade }, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
	})
	local text = Kit.text("strong", "", {
		Name = "Words",
		TextSize = 14,
		TextWrapped = true,
		Position = UDim2.fromOffset(54, 0),
		Size = UDim2.new(1, -170, 0, 42),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local bar = Kit.progress({
		colour = theme.info,
		props = { Position = UDim2.fromOffset(54, 42), Size = UDim2.new(1, -244, 0, 12) },
	})
	local count = Kit.text("strong", "", {
		Name = "Count",
		TextSize = 13,
		TextColor3 = theme.muted,
		Position = UDim2.new(1, -184, 0, 38),
		Size = UDim2.fromOffset(56, 20),
	})
	local button = Kit.button({
		text = "0",
		icon = "coin",
		size = "small",
		sound = "",
		onClick = function()
			if ask("ClaimMission", index) then
				Kit.sound("coin")
			end
		end,
		props = {
			Name = `Claim{index}`,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 1),
			Size = UDim2.fromOffset(108, 48),
		},
	})
	local done = make("Frame", {
		Name = "Done",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -44, 0.5, 0),
		Size = UDim2.fromOffset(36, 36),
		BackgroundColor3 = theme.good,
		Visible = false,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Kit.icon("check", { size = 24, colour = theme.white, cut = theme.good }, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
		}).gui,
	})
	local gui = Kit.card({
		Name = `Goal{index}`,
		LayoutOrder = 10 + index,
		Size = UDim2.new(1, 0, 0, 62),
		Parent = parent,
	}, { icon.gui, text, bar.gui, count, button.gui, done })
	return { gui = gui, icon = icon, text = text, bar = bar, count = count, button = button, done = done }
end

local function newToday(parent: Frame): Section
	local column = Parts.column(parent, 8)
	local card = Kit.card({ Name = "Level", LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 58), Parent = column })
	Kit.icon("star", { size = 40, cut = theme.shade }, { Position = UDim2.fromOffset(8, 9), Parent = card })
	local level = Kit.text("title", "", {
		Name = "Number",
		TextSize = 20,
		Position = UDim2.fromOffset(56, 3),
		Size = UDim2.fromOffset(130, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = card,
	})
	local missing = Kit.text("strong", "", {
		Name = "Missing",
		TextSize = 14,
		TextColor3 = theme.muted,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 7),
		Size = UDim2.new(1, -200, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = card,
	})
	local bar = Kit.progress({
		props = { Position = UDim2.fromOffset(56, 34), Size = UDim2.new(1, -70, 0, 14), Parent = card },
	})
	local goals: { Goal } = {}
	for index = 1, 3 do
		goals[index] = newGoal(index, column)
	end
	local footer = Parts.words("", {
		Name = "Footer",
		LayoutOrder = 20,
		TextSize = 14,
		TextColor3 = theme.muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = column,
	})
	return {
		gui = column :: any,
		refresh = function(profile)
			local number, part, need = Rules.level(profile.xp)
			level.Text = `Level {number}`
			missing.Text = `{need - part} coins to level {number + 1}`
			bar.set(part / need, true)
			local open = 0
			for index, goal in goals do
				local mission = profile.missions.list[index]
				local template = mission and Missions.get(mission.id)
				goal.gui.Visible = template ~= nil
				if mission and template then
					local ready = mission.progress >= mission.goal
					if not mission.claimed then
						open += 1
					end
					goal.icon.set(template.icon)
					goal.text.Text = template.text
					goal.bar.set(mission.progress / mission.goal, true)
					goal.count.Text = `{mission.progress} of {mission.goal}`
					goal.done.Visible = mission.claimed
					goal.button.gui.Visible = not mission.claimed
					goal.button.setEnabled(ready)
					goal.button.setKind("good")
					goal.button.setText(if ready then `Get {template.coins}` else tostring(template.coins))
				end
			end
			footer.Text = if open == 0
				then `All done, great! New goals in {hoursLeft()}.`
				else `All three together bring {Missions.ALL_DONE} extra coins. New goals in {hoursLeft()}.`
		end,
	}
end

-- Medals --------------------------------------------------------------------------------

local MEDALS = { "bronze", "silver", "gold" }
local NAMES: { [string]: string } = { bronze = "Bronze", silver = "Silver", gold = "Gold" }

local pars: { [string]: number } = {}

local function parOf(course: Content.Course): number
	local par = pars[course.id]
	if not par then
		par = 0
		for _, id in course.holes do
			par += Content.hole(id).par
		end
		pars[course.id] = par
	end
	return par
end

-- The most hits a round may have for this medal.
local function hitsFor(medal: string, par: number): number
	local place = table.find(MEDALS, medal) or 1
	for strokes = 2 * par, 1, -1 do
		if (table.find(MEDALS, Rules.medal(strokes, par) or "") or 0) >= place then
			return strokes
		end
	end
	return 1
end

local function newMedals(parent: Frame): Section
	local column = Parts.column(parent, 8)
	local cards: { (Profile.Profile) -> () } = {}
	for index, course in Content.courses() do
		-- A course somebody is still working on may lack holes.
		local ok, par = pcall(parOf, course)
		if not ok then
			continue
		end
		local card = Kit.card({
			Name = `Medals_{course.id}`,
			LayoutOrder = index,
			Size = UDim2.new(1, 0, 0, 76),
			Parent = column,
		}, {
			CoursePicture(course, {
				Position = UDim2.fromOffset(8, 8),
				Size = UDim2.fromOffset(100, 60),
			}, 9),
			Kit.text("title", course.name, {
				TextSize = 17,
				Position = UDim2.fromOffset(118, 7),
				Size = UDim2.new(1, -244, 0, 22),
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
		})
		local best = Kit.text("strong", "", {
			Name = "Best",
			TextSize = 13,
			Position = UDim2.fromOffset(118, 29),
			Size = UDim2.new(1, -242, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = card,
		})
		local nextOne = Kit.text("body", "", {
			Name = "Next",
			TextSize = 13,
			TextColor3 = theme.muted,
			Position = UDim2.fromOffset(118, 48),
			Size = UDim2.new(1, -126, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = card,
		})
		local medals: { Kit.Icon } = {}
		for place, medal in MEDALS do
			medals[place] = Kit.icon(`medal_{medal}`, { size = 34, cut = theme.shade }, {
				Name = medal,
				Position = UDim2.new(1, place * 38 - 158, 0, 8),
				Parent = card,
			})
		end
		local patch = PatchPicture(course.id, 46, {
			Position = UDim2.fromOffset(69, 27),
			ZIndex = 4,
			Parent = card,
		})
		local shades: { Frame } = {}
		for place, medal in medals do
			-- A medal that is still missing lies under a sheet of paper.
			shades[place] = make("Frame", {
				Name = "Missing",
				BackgroundColor3 = theme.shade,
				BackgroundTransparency = 0.3,
				Position = medal.gui.Position - UDim2.fromOffset(1, 1),
				Size = UDim2.fromOffset(37, 37),
				ZIndex = 5,
				Parent = card,
			})
		end
		table.insert(cards, function(profile: Profile.Profile)
			local record = profile.best[course.id]
			local won = record and table.find(MEDALS, record.medal) or 0
			for place, shade in shades do
				shade.Visible = place > won
			end
			patch.set(profile.patches[course.id] == true)
			local bold = Mastery.count(profile, course.id)
			best.Text = if record
				then `Best round: {record.strokes} hits. Bold lines: {bold} of {Mastery.HOLES}`
				elseif bold > 0 then `Bold lines: {bold} of {Mastery.HOLES}`
				else "Not played to the end yet"
			local target = MEDALS[won + 1]
			nextOne.Text = if target
				then `{NAMES[target]}: all {#course.holes} holes with {hitsFor(target, par)} hits or less`
				else "All medals won. You are a master of this course!"
		end)
	end

	-- The patch that nobody can earn alone.
	local company = Kit.card({
		Name = "Medals_friends",
		LayoutOrder = #Content.courses() + 1,
		Size = UDim2.new(1, 0, 0, 76),
		Parent = column,
	}, {
		Kit.text("title", "Good company", {
			TextSize = 17,
			Position = UDim2.fromOffset(118, 14),
			Size = UDim2.new(1, -126, 0, 22),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
	})
	local friendly = PatchPicture("friends", 60, { Position = UDim2.fromOffset(28, 8), Parent = company })
	local together = Kit.text("body", "", {
		Name = "Next",
		TextSize = 13,
		TextColor3 = theme.muted,
		Position = UDim2.fromOffset(118, 40),
		Size = UDim2.new(1, -126, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = company,
	})
	table.insert(cards, function(profile: Profile.Profile)
		local matches = profile.stats.friendMatches
		friendly.set(profile.patches.friends == true)
		together.Text = if matches == 0
			then "Play a whole match with a friend to get this patch"
			elseif matches == 1 then "One match with friends so far"
			else `{matches} matches with friends so far`
	end)
	return {
		gui = column :: any,
		refresh = function(profile)
			for _, update in cards do
				update(profile)
			end
		end,
	}
end

-- Numbers ---------------------------------------------------------------------------------

local NUMBERS: { { icon: string, words: string, read: (Profile.Profile) -> number } } = {
	{
		icon = "trophy",
		words = "Matches won",
		read = function(profile)
			return profile.stats.wins
		end,
	},
	{
		icon = "star",
		words = "Holes in one",
		read = function(profile)
			return profile.stats.aces
		end,
	},
	{
		icon = "friends",
		words = "Matches with friends",
		read = function(profile)
			return profile.stats.friendMatches
		end,
	},
	{
		icon = "play",
		words = "Matches played",
		read = function(profile)
			return profile.stats.matches
		end,
	},
	{
		icon = "flag",
		words = "Holes finished",
		read = function(profile)
			return profile.stats.holes
		end,
	},
	{
		icon = "strokes",
		words = "Hits",
		read = function(profile)
			return profile.stats.strokes
		end,
	},
	{
		icon = "clock",
		words = "Days in a row",
		read = function(profile)
			return profile.streak
		end,
	},
	{
		icon = "shop",
		words = "Things bought",
		read = function(profile)
			local count = 0
			for _ in profile.owned do
				count += 1
			end
			return count
		end,
	},
	{
		icon = "medal_gold",
		words = "Gold medals",
		read = function(profile)
			local count = 0
			for _, best in profile.best do
				if best.medal == "gold" then
					count += 1
				end
			end
			return count
		end,
	},
}

local function newNumbers(parent: Frame): Section
	local column = Parts.column(parent)
	local height = 94
	local grid = make("Frame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, math.ceil(#NUMBERS / 3) * (height + 8) - 8),
		Parent = column,
	})
	local labels: { TextLabel } = {}
	for index, number in NUMBERS do
		local place, line = (index - 1) % 3, (index - 1) // 3
		labels[index] = Kit.text("title", "0", {
			TextSize = 28,
			Position = UDim2.fromOffset(48, 6),
			Size = UDim2.new(1, -54, 0, 44),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		Kit.card({
			Position = UDim2.new(place / 3, place * 8 / 3, 0, line * (height + 8)),
			Size = UDim2.new(1 / 3, -16 / 3, 0, height),
			Parent = grid,
		}, {
			Kit.icon(number.icon, { size = 30, cut = theme.shade }, { Position = UDim2.fromOffset(10, 12) }).gui,
			labels[index],
			Kit.text("strong", number.words, {
				TextSize = 13,
				TextColor3 = theme.muted,
				Position = UDim2.fromOffset(8, 46),
				Size = UDim2.new(1, -16, 0, 42), -- two lines, even in the largest letters
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
		})
	end
	return {
		gui = column :: any,
		refresh = function(profile)
			for index, number in NUMBERS do
				labels[index].Text = tostring(number.read(profile))
			end
		end,
	}
end

-- The best players ------------------------------------------------------------------------

type BoardRow = {
	gui: Frame,
	place: TextLabel,
	avatar: Kit.Avatar,
	name: TextLabel,
	value: TextLabel,
}
type Answer = { rows: { any }, me: { value: number, place: number? }?, time: number }

local BOARDS: { Parts.Option } = {
	{ value = "Friends", text = "Friends", icon = "friends" },
	{ value = "Wins", text = "Wins", icon = "trophy" },
	{ value = "Aces", text = "Holes in one", icon = "star" },
}
local FRESH = 60 -- seconds; the server does not look more often either
local PLACES: { [number]: Color3 } = { theme.gold, theme.silver, theme.bronze }

local answers: { [string]: Answer } = {}
local board = "Friends"
local week = true
local course: string? = nil

local function newBoardRow(): BoardRow
	local place = Kit.text("title", "", {
		Name = "Place",
		TextSize = 16,
		BackgroundTransparency = 0,
		Position = UDim2.fromOffset(8, 7),
		Size = UDim2.fromOffset(32, 32),
	})
	make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = place })
	local avatar = Kit.avatar(nil, 32, { Position = UDim2.fromOffset(50, 7) })
	local name = Kit.text("strong", "", {
		Name = "Name",
		Position = UDim2.fromOffset(94, 0),
		Size = UDim2.new(1, -190, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local value = Kit.text("title", "", {
		Name = "Value",
		TextSize = 17,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 0),
		Size = UDim2.new(0, 80, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	return {
		gui = Kit.card({ Name = "Row" }, { place, avatar.gui, name, value }),
		place = place,
		avatar = avatar,
		name = name,
		value = value,
	}
end

local function fillBoardRow(row: BoardRow, item: any)
	local mine = item.userId == Players.LocalPlayer.UserId
	local medal = PLACES[item.place]
	row.gui.BackgroundColor3 = if mine then theme.accent.light else theme.shade
	row.place.Text = if item.place then tostring(item.place) else "–"
	row.place.BackgroundColor3 = medal or theme.paper
	row.avatar.set({
		userId = item.userId,
		name = item.name,
		colour = Colours.of(item.userId % 12 + 1),
	})
	row.name.Text = if mine then `{item.name} (you)` else item.name
	row.value.Text = tostring(item.value)
end

local function newBoards(parent: Frame, host: Parts.Host): Section
	local gui = Parts.page("Boards", parent)
	-- A phone has little height: both choices share a line, and the lists are pictures without words.
	local share = if host.narrow then 0.4 else 0
	local beside = UDim2.new(share, if host.narrow then 8 else 0, 0, if host.narrow then 0 else 50)
	local rest = UDim2.new(1 - share, if host.narrow then -8 else 0, 0, 46)
	local boards: { Parts.Option } = {}
	for _, option in BOARDS do
		table.insert(boards, {
			value = option.value,
			icon = option.icon,
			text = if host.narrow then nil else option.text,
		})
	end
	local courses = Content.courses()
	course = course or State.get("Course")
	local load: () -> ()

	Parts.choices({
		options = boards,
		selected = board,
		onChoose = function(name)
			board = name
			load()
			return true
		end,
		props = {
			Name = "Which",
			Size = UDim2.new(if host.narrow then share else 1, 0, 0, 44),
			Parent = gui,
		},
	})
	local times = Parts.choices({
		options = { { value = true, text = "This week" }, { value = false, text = "All time" } },
		selected = week,
		onChoose = function(value)
			week = value
			load()
			return true
		end,
		props = { Name = "Time", Position = beside, Size = rest, Parent = gui },
	})
	local function turn(by: number)
		local index = 1
		for position, known in courses do
			if known.id == course then
				index = position
			end
		end
		course = courses[(index - 1 + by) % #courses + 1].id
		load()
	end
	local where = Kit.text("strong", "", {
		Name = "Where",
		TextSize = 15,
		TextWrapped = true,
		Position = UDim2.fromOffset(54, 0),
		Size = UDim2.new(1, -108, 1, 0),
	})
	local picker = make("Frame", {
		Name = "Course",
		BackgroundTransparency = 1,
		Position = beside,
		Size = rest,
		Parent = gui,
	}, {
		where,
		Kit.button({
			icon = "arrow_left",
			onClick = function()
				turn(-1)
			end,
			props = { Name = "Before", Size = UDim2.fromOffset(46, 46) },
		}).gui,
		Kit.button({
			icon = "arrow_right",
			onClick = function()
				turn(1)
			end,
			props = {
				Name = "After",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromOffset(46, 46),
			},
		}).gui,
	})
	local top = if host.narrow then 54 else 104
	local area = {
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(1, 0, 1, -top),
		Parent = gui,
	}
	local list: Kit.List = (Kit.list :: any)({
		rowHeight = 46,
		create = newBoardRow,
		fill = fillBoardRow,
		props = area,
	})
	local spinner = make("Frame", {
		Name = "Loading",
		BackgroundTransparency = 1,
		Position = area.Position,
		Size = area.Size,
		Visible = false,
		Parent = gui,
	}, {
		Kit.spinner(36, theme.muted, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.45),
		}),
	})
	local empty = Parts.notice("trophy", "Nobody is on this list yet. It could be you!", area)
	local again = Kit.button({
		text = "Try again",
		icon = "reset",
		size = "small",
		onClick = function()
			load()
		end,
	})
	local failed = Parts.notice("info", "This list cannot be reached right now.", area, again)
	failed.Name = "Failed"

	local wanted = ""
	local function present(answer: Answer?, state: "loading" | "failed" | "ready")
		local rows = if answer and state == "ready" then table.clone(answer.rows) else {}
		-- Whoever is not among the best still finds their own number, at the end.
		local mine = answer and answer.me
		if state == "ready" and mine and not mine.place then
			table.insert(rows, {
				userId = Players.LocalPlayer.UserId,
				name = Players.LocalPlayer.DisplayName,
				value = mine.value,
			})
		end
		list.set(rows)
		list.gui.Visible = state == "ready" and #rows > 0
		empty.Visible = state == "ready" and #rows == 0
		failed.Visible = state == "failed"
		spinner.Visible = state == "loading"
		Parts.keepSelection(gui)
	end
	load = function()
		times.gui.Visible = board ~= "Friends"
		picker.Visible = board == "Friends"
		for _, known in courses do
			if known.id == course then
				where.Text = `Fewest hits on {known.name}`
			end
		end
		local name = if board ~= "Friends" and week then `{board}Week` else board
		local key = if board == "Friends" then `Friends {course}` else name
		wanted = key
		local known = answers[key]
		if known and os.clock() - known.time < FRESH then
			present(known, "ready")
			return
		end
		present(nil, "loading")
		task.spawn(function()
			local ok, answer = State.request("Board", name, if board == "Friends" then course else nil)
			local good = ok and type(answer) == "table" and type(answer.rows) == "table"
			if good then
				answers[key] = { rows = answer.rows, me = answer.me, time = os.clock() }
			end
			-- Meanwhile the player may have gone on to another list.
			if wanted == key and gui.Parent then
				present(answers[key], if good then "ready" else "failed")
			end
		end)
	end
	local started = false
	return {
		gui = gui,
		refresh = function()
			if not started then
				started = true
				load()
			end
		end,
	}
end

-- -------------------------------------------------------------------------------------------

local MAKERS: { [string]: (Frame, Parts.Host) -> Section } = {
	Today = newToday,
	Medals = newMedals,
	Numbers = newNumbers,
	Boards = newBoards,
}

local function refresh()
	local current = view
	if not current or not current.active then
		return
	end
	local profile = Store.profile
	current.loading.Visible = profile == nil
	current.body.Visible = profile ~= nil
	if not profile then
		return
	end
	local section = current.sections[tab]
	if not section then
		section = MAKERS[tab](current.body, current.host)
		current.sections[tab] = section
	end
	for name, other in current.sections do
		other.gui.Visible = name == tab
	end
	section.refresh(profile)
end

local Progress = {}

function Progress.new(parent: Frame, host: Parts.Host): Parts.Page
	local gui = Parts.page("Progress", parent)
	Parts.choices({
		options = TABS,
		selected = tab,
		onChoose = function(name)
			tab = name
			refresh()
			return true
		end,
		props = { Name = "Sections", Parent = gui },
	})
	local top = 52
	local body = make("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(1, 0, 1, -top),
		Parent = gui,
	})
	local current: View = {
		gui = gui,
		host = host,
		active = false,
		body = body,
		loading = Parts.notice("star", "One moment, your results are being fetched.", { Parent = gui }),
		sections = {},
	}
	view = current
	return {
		gui = gui,
		show = function()
			current.active = true
			refresh()
		end,
		hide = function()
			current.active = false
		end,
	}
end

Store.changed:connect(refresh)

return Progress
