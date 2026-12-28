--!strict
--[[
	The end of a match on one screen: who won, what the player got for it, and the vote for the next
	course. Behind it the winners stand on the podium. Nobody has to press anything; the next match
	starts by itself.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UI = script.Parent.Parent.UI
local Content = require(ReplicatedStorage.Shared.Content)
local CoursePicture = require(UI.CoursePicture)
local PatchPicture = require(UI.PatchPicture)
local Device = require(script.Parent.Parent.Device)
local Frame = require(script.Parent.Parent.Frame)
local Kit = require(UI.Kit)
local Missions = require(ReplicatedStorage.Shared.Missions)
local Modes = require(ReplicatedStorage.Shared.Modes)
local Racer = require(UI.Racer)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Scores = require(script.Parent.Scores)
local State = require(script.Parent.State)
local Store = require(UI.Pages.Store)
local Titles = require(ReplicatedStorage.Shared.Titles)
local Toasts = require(script.Parent.Toasts)
local others = require(UI.Others)

local make = Kit.make

local Podium = {}

local ORDER = 18 -- below the score card, which can be opened on top of it
local LEVEL_LATER = 1.2 -- the bar grows when the coins are counted
local WINNERS_FIRST = 1.6 -- seconds in which only the podium is to be seen
local WINNERS_ALONE = 3.4 -- the same on a phone, where the cards take most of the screen
local RESULT_WIDTH, RESULT_HEIGHT = 252, 306
local CARD_WIDTH, CARD_GAP = 146, 10
local PICTURE, CARD_HEIGHT = 74, 142
local EDGE, BOTTOM = 12, 20
local FINGER = 46
local MENU = 62 -- the room of the menu button in the top bar (UI/Hud/Strip)
local VOTE_WIDTH = 3 * CARD_WIDTH + 2 * CARD_GAP
local NEEDED_WIDTH = RESULT_WIDTH + VOTE_WIDTH + 14
local MOST_REASONS, FEW_REASONS = 4, 3 -- lines about where the coins come from, and with very large letters
local PATCH, PATCH_OF_TWO = 70, 58 -- size of a cloth patch that was just earned
local LINE = 18 -- height of a line about coins
local GOAL = 38 -- height of the next goal of the day
local FACES = 6 -- small avatars on a vote card

type Card = {
	index: number,
	gui: TextButton,
	inner: Frame, -- everything that turns over
	front: Frame,
	outline: UIStroke,
	check: Kit.Icon,
	faces: { any },
	more: TextLabel,
	course: string,
	mode: string,
}
type Reward = {
	coins: number,
	reasons: { { text: string, coins: number } },
	medal: string?,
	patches: { string }?, -- new ones
}
type Goal = { gui: Frame, icon: Kit.Icon, words: TextLabel, count: TextLabel }
-- Everything that exists while the podium is on the screen.
type Show = {
	screen: Kit.Screen,
	head: Kit.Screen, -- the top bar, for the title on a phone
	sheet: Frame,
	scale: UIScale,
	title: Frame,
	cards: { Card },
	heading: TextLabel,
	clock: TextLabel,
	vote: Frame,
	result: Frame,
	scoreCard: Kit.Button,
	honour: Kit.Chip, -- the title for something they did
	lines: Frame,
	patches: Frame,
	column: Frame,
	goal: Goal,
	coins: Kit.Price,
	medal: Kit.Chip,
	level: TextLabel,
	bar: Kit.Progress,
	walk: Kit.Button?, -- touch only: clears the way for the thumbs
	walking: boolean,
	oldHole: string, -- what NextHoleId was at first: after a match that was cut short, a hole of that match
	shownXp: number?, -- what the level bar shows
	titleHidden: boolean, -- a message needs its place
	tapped: boolean, -- somebody is impatient
	out: boolean, -- the panels are coming in, or there
	arrived: boolean, -- the panels are on the screen
	decided: boolean,
	leave: (() -> ())?, -- ends the selection of a gamepad
	again: boolean, -- the cards were selected once more with the D-pad: the stick stays free for walking
}

local show: Show? = nil
local xp: number? = nil -- from the saved profile
local reward: Reward? = nil -- of the match that just ended

-- The own result -----------------------------------------------------------------

local ORDINALS = { "1st", "2nd", "3rd" }
local function ordinal(place: number): string
	return ORDINALS[place] or `{place}th`
end

-- Lets the bar grow from what it shows to what the player has now.
local function showLevel(current: Show)
	local after = xp
	if not after or not current.arrived then
		return -- the panel is not on the screen yet, or nothing is known
	end
	local before = current.shownXp or after
	current.shownXp = after
	current.bar.gui.Visible = true
	local oldLevel, oldPart, oldNeed = Rules.level(before)
	local level, part, need = Rules.level(after)
	current.level.Text = `Level {oldLevel}`
	current.bar.set(oldPart / oldNeed, true)
	if level > oldLevel then
		current.bar.set(1)
		task.wait(0.7)
		if show ~= current then
			return
		end
		current.level.Text = `Level {level}`
		Kit.pop(current.level, 1.4)
		Kit.sound("level_up")
		current.bar.set(0, true)
	end
	current.bar.set(part / need)
end

-- One small title for everybody, for something they really did (Shared/Titles).
local function showHonour(current: Show)
	local title, words = Titles.read(State.mine("Title"))
	local chip = current.honour
	if title then
		chip.setIcon(title.icon)
		-- With the largest letters the number would stick out of the card.
		local largest = GuiService.PreferredTextSize == Enum.PreferredTextSize.Largest
		chip.setText(if largest then title.text else words)
		if current.arrived and not chip.gui.Visible then
			Kit.pop(chip.gui, 1.25)
		end
	end
	chip.gui.Visible = title ~= nil
end

local function clearLines(current: Show)
	for _, child in current.lines:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- The goal of the day that is nearest to done, if the card has room for it: a reason for one more match.
local function showGoal(current: Show)
	local profile = Store.profile
	local best: Missions.Template?, share, progress = nil, -1, 0
	for _, mission in if profile then profile.missions.list else {} do
		local template = Missions.get(mission.id)
		local done = mission.progress / math.max(mission.goal, 1)
		if template and done < 1 and done > share then
			best, share, progress = template, done, mission.progress
		end
	end
	local goal = current.goal
	goal.gui.Visible = false
	local used = 0
	for _, child in current.column:GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			used += child.AbsoluteSize.Y / current.scale.Scale / Kit.display.factor + 5
		end
	end
	local room = current.column.AbsoluteSize.Y / current.scale.Scale / Kit.display.factor
	local patched = #current.patches:GetChildren() > 0
	if best and not patched and used + GOAL <= room then
		goal.icon.set(best.icon)
		goal.words.Text = best.text
		goal.count.Text = `{progress} of {best.goal}`
		goal.gui.Visible = true
	end
end

-- Nothing was earned: a quiet word instead of a blank card that looks broken.
local function showNothing(current: Show)
	local words = "Coins come with the holes you play."
	if (State.mine("Place") or 0) == 0 then
		words = "You are just in time for the next match."
	elseif
		(State.get("HostId") or 0) ~= 0 and (State.get("HoleNumber") or 0) < (State.get("HoleCount") or 0)
	then
		words = "The host ended this match. Coins come with finished holes."
	end
	clearLines(current)
	Kit.text("body", words, {
		Name = "Quiet",
		TextSize = 15,
		TextColor3 = Kit.theme.muted,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = current.lines,
	})
end

local function showReward(current: Show)
	local got = reward
	if not got then
		showNothing(current)
		return
	end
	clearLines(current)
	local reasons = table.clone(got.reasons)
	local largest = GuiService.PreferredTextSize == Enum.PreferredTextSize.Largest
	local most = if largest and got.medal then FEW_REASONS else MOST_REASONS
	if #reasons > most then
		local rest = 0
		for index = most, #reasons do
			rest += reasons[index].coins
		end
		reasons = table.move(reasons, 1, most - 1, 1, {})
		table.insert(reasons, { text = "And some more", coins = rest })
	end
	for index, reason in reasons do
		make("Frame", {
			LayoutOrder = index,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, LINE),
			Parent = current.lines,
		}, {
			Kit.text("body", reason.text, {
				TextSize = 14,
				TextColor3 = Kit.theme.muted,
				Size = UDim2.new(1, -46, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}),
			Kit.text("strong", `+{reason.coins}`, {
				TextSize = 14,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.new(0, 44, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Right,
			}),
		})
	end
	if got.medal then
		current.medal.gui.Visible = true
		current.medal.setIcon(`medal_{got.medal}`)
		current.medal.setText(`{string.upper(string.sub(got.medal, 1, 1))}{string.sub(got.medal, 2)} medal`)
	end
	current.patches:ClearAllChildren()
	local new = got.patches or {}
	local size = if #new > 1 then PATCH_OF_TWO else PATCH
	for index, id in new do
		local patch = PatchPicture(id, size, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, (0.5 - index) * (size + 4), 1, -size / 2),
			Rotation = if index % 2 == 1 then 9 else -7,
			Parent = current.patches,
		})
		Kit.pop(patch.gui, 1.6)
	end
	current.coins.gui.Visible = true
	Kit.sound("coin")
	Kit.count(current.coins.label, 0, got.coins, 1.2, function(value: number)
		return `+{value}`
	end)
end

local function newResult(parent: Instance): (Frame, any)
	local me = State.me()
	local place = me and me:GetAttribute("Place") :: number? or 0
	local several = #State.records() > 1
	local mode = Racer.mode()
	local panel = Kit.panel({
		padding = 14,
		props = { Name = "MyResult", Size = UDim2.fromOffset(RESULT_WIDTH, RESULT_HEIGHT), Parent = parent },
	})
	local body = panel.body
	Kit.text(
		"title",
		if place == 0 then "Welcome!" elseif several then `{ordinal(place)} place` else "Well played!",
		{
			Name = "Place",
			TextSize = 25,
			Parent = body,
		}
	)
	local total = me and me:GetAttribute("Total") :: number? or 0
	local summary = ""
	if place > 0 and me then
		summary = if mode.scoring == "Time"
			then `{Rules.format(mode, total)} in total`
			else `{Racer.strokes(total)} · {Racer.standing(me, mode)}`
	end
	Kit.text("strong", summary, {
		Name = "Summary",
		TextSize = 15,
		TextColor3 = Kit.theme.muted,
		Position = UDim2.fromOffset(0, 34),
		Parent = body,
	})
	local card = Kit.button({
		icon = "strokes",
		round = true,
		onClick = function()
			Scores.toggle()
		end,
		props = {
			Name = "ScoreCard",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 2, 0, -2),
			Parent = body,
		},
	})
	Kit.tooltip(card.gui, "Score card (hold Tab)")
	-- What there is to tell, one below the other; what is not there takes no room.
	local column = make("Frame", {
		Name = "Column",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 1, -100),
		Parent = body,
	}, { make("UIListLayout", { Padding = UDim.new(0, 5) }) })
	local honour = Kit.chip({
		text = "",
		icon = "star",
		colour = Kit.theme.gold,
		size = 14,
		props = { Name = "Honour", LayoutOrder = 1, Visible = false, Parent = column },
	})
	local medal = Kit.chip({
		text = "",
		icon = "medal_gold",
		size = 14,
		props = { Name = "Medal", LayoutOrder = 2, Visible = false, Parent = column },
	})
	local lines = make("Frame", {
		Name = "Reasons",
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		Parent = column,
	}, { make("UIListLayout", { Padding = UDim.new(0, 1) }) })
	local coins = Kit.price(0, { Name = "Coins", LayoutOrder = 4, Visible = false, Parent = column }, 28)
	local goal: Goal = {
		gui = Kit.card({
			Name = "Goal",
			LayoutOrder = 5,
			Size = UDim2.new(1, 0, 0, GOAL),
			Visible = false,
			Parent = column,
		}),
		icon = Kit.icon("star", { size = 20 }, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 8, 0.5, 0),
		}),
		words = Kit.text("body", "", {
			Name = "Words",
			TextSize = 13,
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.None,
			Position = UDim2.fromOffset(35, 0),
			Size = UDim2.new(1, -35 - 52, 1, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
		count = Kit.text("strong", "", {
			Name = "Count",
			TextSize = 13,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -8, 0, 0),
			Size = UDim2.new(0, 44, 1, 0),
			TextXAlignment = Enum.TextXAlignment.Right,
		}),
	}
	goal.icon.gui.Parent, goal.words.Parent, goal.count.Parent = goal.gui, goal.gui, goal.gui
	-- Sewn over the corner of the paper.
	local patches = make("Frame", {
		Name = "Patches",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 8, 1, -14),
		Size = UDim2.fromOffset(2 * (PATCH_OF_TWO + 4), PATCH),
		ZIndex = 6,
		Parent = body,
	})
	local level = Kit.text("title", "", {
		Name = "Level",
		TextSize = 16,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -22),
		Parent = body,
	})
	local bar = Kit.progress({
		props = {
			Name = "LevelBar",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 16),
			Parent = body,
		},
	})
	return panel.gui,
		{
			scoreCard = card,
			honour = honour,
			lines = lines,
			patches = patches,
			column = column,
			goal = goal,
			coins = coins,
			medal = medal,
			level = level,
			bar = bar,
		}
end

-- The vote -------------------------------------------------------------------------

local function leaveCards(current: Show)
	local leave = current.leave
	current.leave, current.again = nil, false
	if leave then
		leave()
	end
end

local function isHost(): boolean
	return State.get("HostId") == game:GetService("Players").LocalPlayer.UserId
end

-- The gamepad selects the cards; B, a vote or the stick after a second look ends that.
local function enterCards(current: Show, first: Card)
	current.leave = Kit.focus.enter(current.vote, function()
		leaveCards(current)
	end, first.gui)
end

local function choose(card: Card)
	local current = show
	if not current or current.decided then
		return
	elseif State.get("Voting") then
		if State.mine("Vote") ~= card.index then
			Kit.sound("vote")
			State.act("Vote", card.index)
		end
		leaveCards(current) -- the stick moves the avatar again
	elseif isHost() then
		local ok, problem = State.request("Host", "Next", card.course, card.mode)
		if not ok then
			Toasts.show(
				if type(problem) == "string" then problem else "That did not work, try again.",
				nil,
				"bad"
			)
		end
	end
end

local function newCard(index: number, parent: Instance, head: GuiObject): Card
	local courseId = State.get(`Card{index}Course`)
	local mode = Modes[State.get(`Card{index}Mode`)] or Modes.Classic
	local course = Content.course(courseId)
	local gui: TextButton = make("TextButton", {
		Name = `Card{index}`,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset((index - 0.5) * CARD_WIDTH + (index - 1) * CARD_GAP, CARD_HEIGHT / 2),
		Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT),
		ZIndex = 2,
		Parent = parent,
	})
	local outline = make("UIStroke", {
		Thickness = 5,
		BorderStrokePosition = Enum.BorderStrokePosition.Outer,
		Transparency = 1,
	})
	local front = make(
		"Frame",
		{ Name = "Front", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 }
	)
	local inner = Kit.panel({
		stitched = false,
		padding = 0,
		props = {
			Name = "Inner",
			Active = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			Parent = gui,
		},
	}).gui
	front.Parent = inner
	outline.Parent = inner
	Kit.follow(inner, function(accent)
		outline.Color = accent.base
	end)
	CoursePicture(course, {
		Size = UDim2.new(1, 0, 0, PICTURE),
		Parent = front,
	}, Kit.theme.round)
	Kit.text("title", course.name, {
		-- The name has to be read to the end, in every language and with every text size: it fills its place, no more.
		TextScaled = true,
		Position = UDim2.fromOffset(9, PICTURE + 6),
		Size = UDim2.new(1, -18, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = front,
	})
	Kit.chip({
		text = mode.name,
		icon = mode.icon,
		size = 14,
		props = { Name = "Mode", Position = UDim2.fromOffset(8, PICTURE + 31), Parent = front },
	})
	if courseId == State.get("Course") and mode.id == State.get("Mode") then
		local again = Kit.icon("restart", { size = 24, colour = Kit.theme.ink, cut = Kit.theme.paper }, {
			Name = "Again",
			Position = UDim2.fromOffset(6, 6),
			ZIndex = 6,
			BackgroundTransparency = 0,
			BackgroundColor3 = Kit.theme.paper,
			Parent = front,
		})
		make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = again.gui })
	end
	local check = Kit.icon("check", { size = 22, colour = Kit.theme.white, cut = Kit.theme.good }, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -8, 0, 8),
		Visible = false,
		ZIndex = 6,
		BackgroundTransparency = 0,
		BackgroundColor3 = Kit.theme.good,
		Parent = inner,
	})
	make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = check.gui })
	local faces = {}
	for i = 1, FACES do
		faces[i] = Kit.avatar(nil, 20, {
			Position = UDim2.fromOffset(6 + (i - 1) * 18, PICTURE - 24),
			Visible = false,
			ZIndex = 4 + i,
			Parent = front,
		})
	end
	local more = Kit.text("strong", "", {
		Name = "More",
		TextSize = 13,
		BackgroundTransparency = 0,
		BackgroundColor3 = Kit.theme.paper,
		Position = UDim2.fromOffset(8 + FACES * 18, PICTURE - 24),
		Size = UDim2.fromOffset(24, 20),
		ZIndex = 12,
		Visible = false,
		Parent = front,
	})
	more.AutomaticSize = Enum.AutomaticSize.None
	make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = more })
	local card: Card = {
		index = index,
		gui = gui,
		inner = inner,
		front = front,
		outline = outline,
		check = check,
		faces = faces,
		more = more,
		course = courseId,
		mode = mode.id,
	}
	gui.Activated:Connect(function()
		choose(card)
	end)
	Kit.tooltip(gui, mode.tagline, head)
	Kit.hint(gui, nil, tostring(index), UDim2.new(0.5, 0, 0, 2))
	gui.MouseEnter:Connect(function()
		if show and not show.decided then
			Kit.spring(inner, { Position = UDim2.new(0.5, 0, 0.5, -5) }, 0.2)
		end
	end)
	gui.MouseLeave:Connect(function()
		Kit.spring(inner, { Position = UDim2.fromScale(0.5, 0.5) }, 0.2)
	end)
	return card
end

local function headingText(): string
	if State.get("Voting") then
		return "Vote for the next course!"
	elseif isHost() then
		return "Pick the next course!"
	end
	return "The host picks the next course"
end

local function showVotes(current: Show)
	local mine = State.mine("Vote")
	local list = State.records()
	for index, card in current.cards do
		card.outline.Transparency = if mine == index
				or (current.decided and card.outline.Transparency == 0)
			then 0
			else 1
		card.check.gui.Visible = mine == index
		local count = 0
		for _, record in list do
			if record:GetAttribute("Vote") == index then
				count += 1
				local face = card.faces[count]
				if face then
					face.set(Racer.who(record))
					if not face.gui.Visible then
						Kit.appear(face.gui, 0.25)
					end
				end
			end
		end
		for i = count + 1, FACES do
			card.faces[i].gui.Visible = false
		end
		card.more.Visible = count > FACES
		card.more.Text = `+{count - FACES}`
	end
end

-- Which card is played next, as soon as that is clear.
local function winner(current: Show): Card?
	local won = State.get("Winner") or 0
	if won > 0 then
		return current.cards[won]
	end
	local nextHole = State.get("NextHoleId") or ""
	if nextHole ~= "" then
		local course = Content.hole(nextHole).course
		for _, card in current.cards do
			if card.course == course then
				return card
			end
		end
	end
	return nil
end

-- The winning card turns over once and grows, the others step back.
local function decide(current: Show)
	local nextHole = State.get("NextHoleId") or ""
	if current.decided or nextHole == "" or nextHole == current.oldHole then
		return
	end
	current.decided = true
	leaveCards(current)
	local won = winner(current)
	local nextCourse = Content.course(Content.hole(nextHole).course)
	current.heading.Text = `Next: {nextCourse.name}!`
	Kit.pop(current.heading, 1.2)
	Kit.sound("countdown_go")
	for _, card in current.cards do
		if card ~= won then
			card.outline.Transparency = 1
			card.check.gui.Visible = false
			Kit.fade(card.gui, 0.45, 0.3)
		end
	end
	if won then
		won.gui.ZIndex = 5
		won.outline.Transparency = 0
		won.check.gui.Visible = false
		if not Kit.calm() then
			won.front.ClipsDescendants = true
			Kit.tween(
				won.inner,
				0.16,
				{ Size = UDim2.fromScale(0.02, 1) },
				Enum.EasingStyle.Quad,
				Enum.EasingDirection.In
			)
			task.wait(0.17)
			if show ~= current then
				return
			end
			Kit.spring(won.inner, { Size = UDim2.fromScale(1, 1) }, 0.4)
		end
		local scale = make("UIScale", { Parent = won.gui })
		Kit.spring(scale, { Scale = 1.1 }, 0.4)
	end
end

-- Putting it together ------------------------------------------------------------------

local function newTitle(parent: Instance): Frame
	local best = Racer.sorted()[1]
	local words = "What a round!"
	if best and (best:GetAttribute("Place") or 0) == 1 then
		-- Several people can share the first place.
		local shared = 0
		for _, record in State.records() do
			shared += if record:GetAttribute("Place") == 1 then 1 else 0
		end
		words = if shared > 1
			then "It is a draw!"
			elseif Racer.isMe(best) and #State.records() > 1 then "You win!"
			elseif #State.records() > 1 then `{Racer.name(best)} wins!`
			else words
	end
	local label = Kit.text("title", words, {
		TextSize = if #words > 20 then 22 else 28,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
	})
	local gui = make("Frame", {
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(0, 52),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = parent,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0, Kit.theme.round) }),
	})
	local row = make("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 2,
		Parent = gui,
	}, {
		make("UIPadding", { PaddingLeft = UDim.new(0, 22), PaddingRight = UDim.new(0, 24) }),
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 10),
		}),
		Kit.icon("crown", { size = 28, colour = Kit.theme.ink, plain = true }).gui,
		label,
	})
	row.Name = "Row"
	Kit.stitch(gui, Kit.theme.darker(Kit.theme.gold, 0.3), 5)
	gui.BackgroundColor3 = Kit.theme.gold
	make("UIShadow", {
		Color = Kit.theme.darker(Kit.theme.gold, 0.45),
		Offset = UDim2.fromOffset(0, 5),
		BlurRadius = UDim.new(0, 0),
		Transparency = 0,
		Parent = gui,
	})
	return gui
end

-- Everything lies on one sheet that gets as large as the screen allows: small phones have no room for
-- the normal size, televisions have plenty.
local function fit(current: Show)
	local free = current.screen.root.AbsoluteSize / Kit.display.factor
	if free.X < 1 then
		return -- not on the screen yet
	end
	local top = Kit.display.top
	local size = math.clamp(
		math.min((free.X - 2 * EDGE) / NEEDED_WIDTH, (free.Y - top) / (RESULT_HEIGHT + BOTTOM + 4)),
		0.5,
		math.clamp(free.Y / 560, 1, 1.35)
	)
	current.scale.Scale = size
	current.sheet.Size = UDim2.fromScale(1 / size, 1 / size)
	-- A phone has nothing to spare in the middle, there the winners stand: the title goes into the top bar. On a television,
	-- where everything is larger, too.
	local compact = Kit.display.isCompact()
	local inBar = compact or Device.screen == "TV"
	current.title.Parent = if inBar then current.head.root else current.sheet
	-- Where the panel with the own result takes much of the width, the title goes beside it.
	local width = free.X / size
	local middle = if width < 1000 and not current.walking
		then (EDGE + RESULT_WIDTH + width) / 2
		else width / 2
	Kit.spring(current.title, {
		Position = if inBar
			then UDim2.new(
				0.5,
				if compact then -MENU / 2 else 0,
				0,
				if current.titleHidden or current.walking then -90 else 4
			)
			else UDim2.fromOffset(middle, top / size - 2),
	}, 0.5)
	-- What a finger has to hit does not get smaller.
	local finger = math.max(FINGER / size, FINGER)
	current.scoreCard.gui.Size = UDim2.fromOffset(finger, finger)
	if current.walk then
		current.walk.gui.AnchorPoint = Vector2.new(if compact then 1 else 0.5, 0)
		current.walk.gui.Position = if compact
			then UDim2.new(1, -EDGE, 0, top / size)
			else UDim2.fromOffset(middle, top / size + 56)
		current.walk.gui.Size = UDim2.fromOffset(0, finger)
	end
	if compact and current.out and not Device.vr then
		-- The winners move into what is left of the screen: beside the own result, between the title and the vote.
		local clubhouse, camera = others("Clubhouse"), others("Camera")
		if clubhouse and camera then
			local root, whole = current.screen.root, camera.size()
			local corner = root.AbsolutePosition - GuiService:GetInsetArea(Enum.ScreenInsets.None).Min
			local pixels = Kit.display.factor
			clubhouse.makeRoom({
				left = (corner.X + (EDGE + RESULT_WIDTH) * size * pixels) / whole.X,
				top = (corner.Y + top * pixels) / whole.Y,
				right = (corner.X + root.AbsoluteSize.X) / whole.X,
				bottom = (corner.Y + root.AbsoluteSize.Y - (BOTTOM + CARD_HEIGHT + 46) * size * pixels)
					/ whole.Y,
			})
		end
	end
end

-- Where the two panels are: on the screen, or out of the way so that thumbs can walk around.
local function arrange(current: Show)
	local walking = current.walking
	current.out = true
	Kit.spring(
		current.result,
		{ Position = UDim2.new(0, if walking then -2 * RESULT_WIDTH else EDGE, 1, -BOTTOM) },
		0.45
	)
	Kit.spring(current.vote, {
		AnchorPoint = Vector2.new(if walking then 0.5 else 1, 1),
		Position = if walking then UDim2.new(0.5, 0, 1, CARD_HEIGHT - 6) else UDim2.new(1, -EDGE, 1, -BOTTOM),
	}, 0.45)
	if current.walk then
		current.walk.setText(if walking then "Vote" else "Walk around")
	end
	fit(current)
end

local function open()
	local screen = Kit.screen("Podium", ORDER)
	local head = Kit.screen("PodiumTitle", ORDER, Enum.ScreenInsets.TopbarSafeInsets)
	local scale = make("UIScale", {})
	local sheet = make("Frame", {
		Name = "Sheet",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = screen.root,
	}, { scale })
	local title = newTitle(sheet)
	title.Position = UDim2.new(0.5, 0, 0, -120)

	local result, parts = newResult(sheet)
	result.AnchorPoint = Vector2.new(0, 1)
	result.Position = UDim2.new(0, -RESULT_WIDTH - 90, 1, -BOTTOM)

	local vote = make("Frame", {
		Name = "Vote",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -EDGE, 1, CARD_HEIGHT + 90),
		Size = UDim2.fromOffset(VOTE_WIDTH, CARD_HEIGHT + 46),
		Parent = sheet,
	})
	local plate = Kit.panel({
		stitched = false,
		padding = 0,
		props = { Name = "Heading", Size = UDim2.new(1, 0, 0, 36), Parent = vote },
	}).gui
	local heading = Kit.text("title", headingText(), {
		TextSize = 18,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -90, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 2,
		Parent = plate,
	})
	local clock = Kit.text("clock", "", {
		TextSize = 18,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 0),
		Size = UDim2.new(0, 60, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 2,
		Parent = plate,
	})
	local holder = make("Frame", {
		Name = "Cards",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.fromOffset(VOTE_WIDTH, CARD_HEIGHT),
		Parent = vote,
	})
	local cards = {}
	for index = 1, 3 do
		cards[index] = newCard(index, holder, plate)
	end

	local current: Show = {
		screen = screen,
		head = head,
		sheet = sheet,
		scale = scale,
		title = title,
		cards = cards,
		heading = heading,
		clock = clock,
		vote = vote,
		result = result,
		scoreCard = parts.scoreCard,
		honour = parts.honour,
		lines = parts.lines,
		coins = parts.coins,
		medal = parts.medal,
		patches = parts.patches,
		column = parts.column,
		goal = parts.goal,
		level = parts.level,
		bar = parts.bar,
		walk = nil,
		walking = false,
		-- Somebody who joins after the vote sees the winner at once.
		oldHole = if (State.get("Winner") or 0) > 0 then "" else State.get("NextHoleId") or "",
		shownXp = xp,
		titleHidden = false,
		tapped = false,
		out = false,
		arrived = false,
		decided = false,
		leave = nil,
		again = false,
	}
	show = current
	showHonour(current)
	parts.level.Text = if xp then `Level {(Rules.level(xp))}` else ""
	parts.bar.gui.Visible = xp ~= nil
	if xp then
		local _, part, need = Rules.level(xp)
		parts.bar.set(part / need, true)
	end

	fit(current)
	screen.root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		fit(current)
	end)
	task.wait(WINNERS_FIRST)
	local camera, alone = others("Camera"), WINNERS_FIRST
	while
		show == current
		and alone < WINNERS_ALONE
		and not current.tapped
		and camera
		and camera.mode == "Show"
		and Kit.display.isCompact()
	do
		alone += task.wait()
	end
	if show ~= current then
		return
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		local walk = Kit.button({
			text = "Walk around",
			size = "small",
			onClick = function()
				current.walking = not current.walking
				arrange(current)
				local clubhouse = others("Clubhouse")
				if clubhouse and current.walking then
					clubhouse.walk() -- not after the picture of the winners, now
				end
			end,
			props = { Name = "Walk", Parent = sheet },
		})
		current.walk = walk
	end
	arrange(current)
	if Kit.focus.usesGamepad() then
		enterCards(current, cards[2])
	end
	task.wait(0.4)
	if show == current then
		current.arrived = true
		showReward(current)
		showVotes(current)
		decide(current)
		task.wait(LEVEL_LATER)
		if show == current then
			showGoal(current)
			showLevel(current)
		end
	end
end

local function close()
	local current = show
	show = nil
	if current then
		leaveCards(current)
		current.screen.gui:Destroy()
		current.head.gui:Destroy()
	end
end

-- Only the winners are to be seen; the cards come later.
function Podium.isAlone(): boolean
	return show ~= nil and not show.out
end

-- On a phone the winners stand where messages usually are. A message may have the place of the title in the top bar.
function Podium.isCrowded(): boolean
	return show ~= nil and show.out and Kit.display.isCompact()
end

function Podium.hideTitle(hidden: boolean)
	if show and show.titleHidden ~= hidden then
		show.titleHidden = hidden
		fit(show)
	end
end

function Podium.init()
	State.told:connect(function(name: string, payload: any)
		if type(payload) ~= "table" then
			return
		elseif name == "Profile" then
			xp = payload.xp
			if show then
				showLevel(show)
			end
		elseif name == "Reward" and State.get("Phase") == "Podium" then
			-- Usually one message; if there are more, they belong together.
			local sum: Reward = reward or { coins = 0, reasons = {}, medal = nil }
			sum.coins += payload.coins or 0
			for _, reason in payload.reasons or {} do
				table.insert(sum.reasons, reason)
			end
			sum.medal = payload.medal or sum.medal
			sum.patches = payload.patches or sum.patches
			reward = sum
			if show and show.arrived then
				showReward(show)
				showGoal(show)
			end
		end
	end)
end

--[[
	After a vote the stick walks, and the D-pad left and right goes back to the cards: it begins beside the card that was
	chosen, and A changes the vote.
]]
local SIDES: { [Enum.KeyCode]: number } = { [Enum.KeyCode.DPadLeft] = -1, [Enum.KeyCode.DPadRight] = 1 }
local function lookAgain(current: Show, side: number)
	local menu = others("Menu")
	if
		current.leave
		or not current.arrived
		or current.decided
		or not (State.get("Voting") or isHost())
		or GuiService.SelectedObject
		or (menu and menu.isOpen())
	then
		return
	end
	local mine = State.mine("Vote") or 0
	enterCards(current, current.cards[math.clamp((if mine > 0 then mine else 2) + side, 1, 3)])
	current.again = true
end

local STICK = 0.5 -- as far as this it is meant
local function stickMoved(input: InputObject)
	if
		show
		and show.again
		and input.KeyCode == Enum.KeyCode.Thumbstick1
		and input.Position.Magnitude > STICK
	then
		leaveCards(show)
	end
end

local KEYS: { [Enum.KeyCode]: number } =
	{ [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3 }

function Podium.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if show and input.UserInputType == Enum.UserInputType.Touch then
			show.tapped = true
		end
		local card = show and KEYS[input.KeyCode] and show.cards[KEYS[input.KeyCode]]
		if card and not processed and card.gui.Visible then
			choose(card)
		end
		if show and SIDES[input.KeyCode] and Kit.focus.usesGamepad() then
			lookAgain(show, SIDES[input.KeyCode])
		end
	end)
	UserInputService.InputChanged:Connect(stickMoved)
	State.watch("Phase", function(phase)
		if phase == "Podium" then
			close()
			open()
		else
			close()
			reward = nil
		end
	end)
	State.racerChanged:connect(function(record, attribute: string)
		if show and attribute == "Vote" then
			showVotes(show)
		elseif show and attribute == "Title" and Racer.isMe(record) then
			showHonour(show)
		end
	end)
	State.racerRemoved:connect(function()
		if show then
			showVotes(show)
		end
	end)
	for _, name in { "Winner", "NextHoleId" } do
		State.watch(name, function()
			if show then
				decide(show)
			end
		end)
	end
	Kit.display.changed:connect(function()
		if show then
			fit(show)
		end
	end)
	State.watch("Voting", function()
		if show and not show.decided then
			show.heading.Text = headingText()
		end
	end)
	local shownSeconds = -1
	Frame.on("Overlay", function()
		if show then
			local seconds = math.ceil(State.timeLeft() or 0)
			if seconds ~= shownSeconds then
				shownSeconds = seconds
				show.clock.Text = if show.decided then "" else `0:{string.format("%02d", seconds)}`
				if seconds <= 5 and seconds > 0 and not show.decided then
					Kit.pop(show.clock, 1.2)
				end
			end
		end
	end)
end

return Podium
