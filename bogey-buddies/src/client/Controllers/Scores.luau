--!strict
--[[
	The score card: everybody, hole by hole. Hold Tab, press View on a gamepad or tap the ranking; between
	two holes it comes by itself, and goes as soon as everybody has pressed the arrow. Rows slide when somebody overtakes.
	Below them one line says how close the nearest rival is, so that nobody has to work it out.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UI = script.Parent.Parent.UI
local Content = require(ReplicatedStorage.Shared.Content)
local Kit = require(UI.Kit)
local Marks = require(script.Parent.Helper.Marks)
local Racer = require(UI.Racer)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Settings = require(script.Parent.Settings)
local State = require(script.Parent.State)
local others = require(UI.Others)

local make = Kit.make

local Scores = {
	changed = Signal.new(), -- opened or closed
}

local ORDER = 20
local PADDING = 12
local HEADER = 40
local RIVAL = 25 -- height of the line about the rival
local RIVAL_TEXT, RIVAL_SMALL = 16, 13 -- its letters below the rows, and in the header
local DOUBLE_DROP = 7 -- how much lower the number of a golden hole stands, below its "x2"
local FINGER = 45 -- what can be tapped is at least this large (44, and one for rounding), however small the rest gets
local SMALLEST_ROW, LARGEST_ROW = 21, 47
local PLACE, TOTAL, TO_PAR, FRIEND = 26, 64, 46, 50
local LONGEST_WAIT = 2.2 -- seconds until the card comes after a hole
local CELL = 32 -- a hole's column is at least this wide
local FULL_WIDTH = 860

type Cell = {
	gui: Frame,
	label: TextLabel,
	mark: Frame, -- circle or square around the number
	line: UIStroke,
	icon: Kit.Icon,
}
type Row = {
	record: State.Record,
	left: Frame, -- place, name, total
	cells: Frame, -- the holes, in the part that scrolls sideways
	place: TextLabel,
	name: TextLabel,
	friend: Kit.Icon,
	ready: Frame, -- a tick on the picture: wants to go on
	mark: Frame?, -- plays with a lot of help, or without any
	total: TextLabel,
	toPar: TextLabel,
	add: Kit.Button?,
	holes: { Cell },
	line: number, -- where it is, 1 is the top
}

local screen: Kit.Screen? = nil
local sheet: Frame
local sheetScale: UIScale
local body: Frame
local board: Frame -- behind the names
local holesArea: ScrollingFrame
local title: TextLabel
local titleLimit: UITextSizeConstraint -- only for the line that takes the place of the title
local modeIcon: Kit.Icon
local close: Kit.Button
local goOn: Kit.Button -- in the place of the cross between two holes
local help: Kit.Button -- how much help the player wants, one tap for the next level
local outside: TextButton -- a tap beside the card closes it
local rivalLine: Frame
local rivalWords: TextLabel
local rivalFace: any
local rivalIcon: Kit.Icon
local rows: { [State.Record]: Row } = {}
local heads: { TextLabel } = {}
local headMark: Frame
local double: Frame -- the column of a hole that counts double
local doubleSign: TextLabel

local shown, held = false, false
local stale = false
local leave: (() -> ())? = nil
local rowHeight, cellWidth, nameWidth = 30, 40, 140
local builtFor = "" -- what the columns were made for
local touch: () -> ()

-- Holes ------------------------------------------------------------------------

-- The holes of this match. A long match goes on with the next course, as on the server.
local function holeIds(): { string }
	local id = State.get("Course")
	local count = State.get("HoleCount") or 9
	if not id then
		return {}
	end
	local ids = table.clone(Content.course(id).holes)
	if count > #ids then
		local courses = Content.courses()
		for index, course in courses do
			if course.id == id then
				local following = courses[index % #courses + 1].holes
				table.move(following, 1, #following, #ids + 1, ids)
				break
			end
		end
	end
	return ids
end

local pars: { [string]: number } = {}
local function parOf(id: string?): number?
	if not id then
		return nil
	elseif not pars[id] then
		pars[id] = Content.hole(id).par
	end
	return pars[id]
end

-- Building -----------------------------------------------------------------------

local function newCell(parent: Instance): Cell
	local label = Kit.text("strong", "", { TextSize = 15, Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	local line = make("UIStroke", { Thickness = 2, BorderStrokePosition = Enum.BorderStrokePosition.Inner })
	local mark = make("Frame", {
		Name = "Mark",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
	}, { make("UICorner"), line })
	local icon = Kit.icon("clock", { size = 14, colour = Kit.theme.muted }, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Visible = false,
	})
	local gui = make("Frame", { BackgroundTransparency = 1, Parent = parent }, { mark, label, icon.gui })
	return { gui = gui, label = label, mark = mark, line = line, icon = icon }
end

local function newRow(record: State.Record): Row
	local mine = Racer.isMe(record)
	local left = make("Frame", {
		Name = "Row",
		BackgroundColor3 = if mine then Kit.theme.accent.light else Kit.theme.shade,
		ZIndex = 1,
		Parent = board,
	}, { make("UICorner", { CornerRadius = UDim.new(0, 8) }) })
	if mine then
		Kit.follow(left, function(accent)
			left.BackgroundColor3 = accent.light:Lerp(accent.base, 0.35)
		end)
	end
	local place = Kit.text("title", "", { TextSize = 16, Size = UDim2.new(0, PLACE, 1, 0), Parent = left })
	local avatar = Kit.avatar(Racer.who(record), 20, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, PLACE + 2, 0.5, 0),
		Parent = left,
	})
	avatar.gui.Name = "Face"
	local ready = make("Frame", {
		Name = "Ready",
		BackgroundColor3 = Kit.theme.good,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, PLACE + 20, 0.5, 7),
		Size = UDim2.fromOffset(15, 15),
		ZIndex = 4,
		Visible = false,
		Parent = left,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		make("UIStroke", { Color = Kit.theme.white, Thickness = 1.5 }),
		Kit.icon("check", { size = 11, colour = Kit.theme.white, cut = Kit.theme.good }, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
		}).gui,
	})
	local friend = Kit.icon("friends", { size = 15, colour = Kit.theme.good }, {
		Name = "FriendMark",
		AnchorPoint = Vector2.new(0, 0.5),
		Visible = false,
		Parent = left,
	})
	local name = Kit.text("strong", Racer.name(record), {
		AutoLocalize = false,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(PLACE + 29, 0),
		Size = UDim2.new(0, nameWidth - 32, 1, 0),
		Parent = left,
	})
	local total = Kit.text("title", "", {
		TextSize = 17,
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.new(0, TOTAL, 1, 0),
		Parent = left,
	})
	local toPar = Kit.text("strong", "", {
		TextSize = 15,
		TextColor3 = Kit.theme.muted,
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.new(0, TO_PAR, 1, 0),
		Parent = left,
	})
	local cells = make("Frame", { Name = "Cells", BackgroundTransparency = 1, Parent = holesArea })
	return {
		record = record,
		left = left,
		cells = cells,
		place = place,
		name = name,
		friend = friend,
		ready = ready,
		mark = nil,
		total = total,
		toPar = toPar,
		add = nil,
		holes = {},
		line = 0,
	}
end

local function removeRow(row: Row)
	rows[row.record] = nil
	if help.gui.Parent == row.left then
		help.gui.Parent = nil
	end
	row.left:Destroy()
	row.cells:Destroy()
end

local function betweenHoles(): boolean
	return State.get("Phase") == "HoleResult"
end

-- Enough seen. The next hole begins at once when everybody thinks so.
local function wantsToGoOn()
	if shown and betweenHoles() and not State.mine("GoesOn") then
		Kit.sound("ui_click")
		State.act("GoOn")
	end
end

local function build(): Kit.Screen
	local new = Kit.screen("Scores", ORDER)
	-- Everything lies on a sheet that is made smaller when many rows do not fit on a small phone.
	sheetScale = make("UIScale", {})
	sheet = make("Frame", { Name = "Sheet", BackgroundTransparency = 1, Parent = new.root }, { sheetScale })
	new.root:GetPropertyChangedSignal("AbsoluteSize"):Connect(touch)
	outside = make("TextButton", {
		Name = "Outside",
		Size = UDim2.fromScale(1, 1),
		Selectable = false,
		Activated = function()
			Scores.hide()
		end,
		Parent = sheet,
	})
	local panel = Kit.panel({
		padding = PADDING,
		props = {
			Name = "ScoreCard",
			AnchorPoint = Vector2.new(0.5, 0),
			ZIndex = 2,
			Parent = sheet,
		},
	})
	body = panel.body
	modeIcon = Kit.icon("classic", { size = 22 }, { Position = UDim2.fromOffset(6, 8), Parent = body })
	title = Kit.text("title", "", {
		TextSize = 18,
		Position = UDim2.fromOffset(36, 0),
		Size = UDim2.fromOffset(150, HEADER - 2),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = body,
	})
	titleLimit = make("UITextSizeConstraint", { Parent = title })
	board = make("Frame", {
		Name = "Board",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, HEADER),
		Size = UDim2.new(1, 0, 1, -HEADER),
		Parent = body,
	})
	holesArea = make("ScrollingFrame", {
		Name = "Holes",
		ScrollingDirection = Enum.ScrollingDirection.X,
		HorizontalScrollBarInset = Enum.ScrollBarInset.None,
		ScrollBarThickness = 4,
		ZIndex = 2,
		Parent = body,
	})
	headMark = make("Frame", { Name = "Now", Size = UDim2.fromOffset(26, 26), Parent = holesArea }, {
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
	})
	Kit.follow(headMark, function(accent)
		headMark.BackgroundColor3 = accent.base
	end)
	double = make("Frame", {
		Name = "Golden",
		BackgroundColor3 = Kit.theme.gold,
		BackgroundTransparency = 0.45,
		ZIndex = 0,
		Visible = false,
		Parent = holesArea,
	}, { make("UICorner", { CornerRadius = UDim.new(0, 8) }) })
	doubleSign = Kit.double(12, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 3,
		Visible = false,
		Parent = holesArea,
	})
	rivalFace = Kit.avatar(nil, 20, { LayoutOrder = 1 })
	rivalIcon = Kit.icon("arrow_up", { size = 15, colour = Kit.theme.muted }, { LayoutOrder = 2 })
	rivalWords = Kit.text("strong", "", { Name = "Words", TextSize = RIVAL_TEXT, LayoutOrder = 3 })
	rivalLine = make("Frame", {
		Name = "Rival",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 4),
		Size = UDim2.new(1, 0, 0, RIVAL),
		Visible = false,
		Parent = body,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 7),
		}),
		rivalFace.gui,
		rivalIcon.gui,
		rivalWords,
	})
	close = Kit.button({
		icon = "cross",
		round = true,
		sound = "ui_close",
		onClick = function()
			Scores.hide()
		end,
		props = {
			Name = "Close",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 4, 0, -5),
			ZIndex = 3,
			Parent = body,
		},
	})
	goOn = Kit.button({
		icon = "arrow_right",
		kind = "good",
		round = true,
		sound = "",
		onClick = wantsToGoOn,
		props = {
			Name = "GoOn",
			AnchorPoint = close.gui.AnchorPoint,
			Position = close.gui.Position,
			ZIndex = 3,
			Parent = body,
		},
	})
	Kit.hint(goOn.gui, Enum.KeyCode.ButtonA, "Space", UDim2.new(0.5, 0, 0, -4)) -- at the top, below are the rows
	help = Kit.button({
		onClick = function()
			local helper = others("Helper")
			if helper then
				helper.nextHelp()
			end
		end,
		props = { Name = "HelpLevel", Size = UDim2.fromOffset(FINGER, FINGER), ZIndex = 3 },
	})
	Kit.tooltip(help.gui, "How much help you get")
	screen = new
	return new
end

local function freeSpace(): Vector2
	local size = (screen :: Kit.Screen).root.AbsoluteSize / Kit.display.factor
	return if size.X < 1 then Kit.display.size else size -- not on the screen yet
end

-- The button for a new friend fills its row, and a little more when only that is missing for a finger.
local function addSize(): UDim2
	local finger = FINGER / sheetScale.Scale
	return UDim2.fromOffset(
		math.max(FRIEND - 6, math.min(FRIEND - 3, finger)),
		math.max(rowHeight - 2, math.min(rowHeight + 1, finger))
	)
end

-- Sizes for this number of people and holes on this screen.
local function layout(count: number, people: number, foot: number)
	local panel = body.Parent :: Frame
	local free = freeSpace()
	local size = math.clamp(
		(free.Y - Kit.display.top - 16) / (HEADER + people * SMALLEST_ROW + foot + 2 * PADDING),
		0.5,
		1
	)
	sheetScale.Scale = size
	sheet.Size = UDim2.fromScale(1 / size, 1 / size)
	local width = math.min(free.X / size - 20, FULL_WIDTH)
	local top = Kit.display.top / size
	close.gui.Size = UDim2.fromOffset(FINGER / size, FINGER / size)
	goOn.gui.Size = close.gui.Size
	local height = (free.Y - 16) / size - top
	rowHeight = math.clamp(
		math.floor((height - HEADER - foot - 2 * PADDING) / math.max(people, 1)),
		SMALLEST_ROW,
		LARGEST_ROW
	)
	nameWidth = math.clamp(width * 0.19, 110, 190)
	local timed = Racer.mode().scoring == "Time"
	local canAdd = rowHeight >= 30
	local right = TOTAL + (if timed then 0 else TO_PAR) + (if canAdd then FRIEND else 0)
	local inner = width - 2 * PADDING
	local area = inner - PLACE - nameWidth - right - 4
	cellWidth = math.max(area / math.max(count, 1), if timed then 44 else CELL)
	panel.Size = UDim2.fromOffset(width, HEADER + people * rowHeight + foot + 2 * PADDING)
	panel.Position = UDim2.new(0.5, 0, 0, top + math.max((height - panel.Size.Y.Offset) * 0.3, 0))
	title.Size = UDim2.fromOffset(PLACE + nameWidth - 36, HEADER - 2)
	holesArea.Position = UDim2.fromOffset(PLACE + nameWidth, 0)
	holesArea.Size = UDim2.new(0, area, 1, 4 - foot)
	holesArea.CanvasSize = UDim2.fromOffset(cellWidth * count, 0)
	-- In Party the last hole counts double: gold from top to bottom, before anybody has played it.
	local golden = Rules.golden(Racer.mode(), count, count)
	double.Visible, doubleSign.Visible = golden, golden
	double.Position = UDim2.fromOffset((count - 1) * cellWidth + 1, 0)
	double.Size = UDim2.fromOffset(cellWidth - 2, HEADER + people * rowHeight - 2)
	doubleSign.Position = UDim2.fromOffset((count - 0.5) * cellWidth, 7)
	for index = 1, math.max(count, #heads) do
		local head = heads[index]
		if not head then
			head = Kit.text("title", tostring(index), { TextSize = 15, ZIndex = 2, Parent = holesArea })
			head.AutomaticSize = Enum.AutomaticSize.None
			heads[index] = head
		end
		head.Visible = index <= count
		head.Position =
			UDim2.fromOffset((index - 1) * cellWidth, if golden and index == count then DOUBLE_DROP else 0)
		head.Size = UDim2.fromOffset(cellWidth, HEADER - 4)
	end
	for _, row in rows do
		row.line = 0 -- place it again, without sliding
		row.name.Size = UDim2.new(0, nameWidth - 32, 1, 0)
		row.total.Position = UDim2.new(1, -right + TOTAL, 0, 0)
		row.toPar.Position = UDim2.new(1, -right + TOTAL + TO_PAR, 0, 0)
		row.toPar.Visible = not timed
		row.friend.gui.Position = UDim2.new(0, PLACE + nameWidth - 20, 0.5, 0)
		if row.add then
			row.add.gui.Visible = canAdd
			row.add.gui.Size = addSize()
		end
		for index, cell in row.holes do
			cell.gui.Position = UDim2.fromOffset((index - 1) * cellWidth, 0)
			cell.gui.Size = UDim2.new(0, cellWidth, 1, 0)
			cell.gui.Visible = index <= count
		end
	end
end

-- Showing ------------------------------------------------------------------------

local ROUND, SQUARE = UDim.new(0.5, 0), UDim.new(0, 5)

local function fillCell(
	cell: Cell,
	score: Rules.HoleScore?,
	par: number?,
	isNow: boolean,
	strokes: number,
	golden: boolean
)
	local mode = Racer.mode()
	cell.icon.gui.Visible = false
	cell.mark.Visible = false
	cell.label.TextColor3 = Kit.theme.ink
	if not score then
		cell.label.Text = if isNow and strokes > 0 then tostring(strokes) else "·"
		cell.label.TextColor3 = Kit.theme.muted
		return
	end
	-- A cell says what was really played; only the total knows that it counts double.
	local value = Rules.format(mode, if golden then score.score / 2 else score.score)
	if score.outcome ~= "Holed" then
		-- Not finished: a clock when the time ran out or somebody came later, a skip sign when it was left out, or the limit in a square.
		cell.label.Text = if score.outcome == "Limit" then value else ""
		if score.outcome == "Limit" then
			cell.mark.Visible = mode.scoring == "Strokes"
			cell.line.Color = Kit.theme.bronze;
			(cell.mark:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = SQUARE
		else
			cell.icon.set(if score.outcome == "Skipped" or score.outcome == "Cut" then "skip" else "clock")
			cell.icon.gui.Visible = true
		end
		return
	end
	cell.label.Text = value
	if par and mode.scoring == "Strokes" then
		local difference = score.strokes - par
		cell.mark.Visible = difference ~= 0
		cell.line.Color = if score.strokes == 1
			then Kit.theme.gold
			elseif difference < 0 then Kit.theme.good
			else Kit.theme.bronze
		cell.line.Thickness = if score.strokes == 1 or math.abs(difference) >= 2 then 3 else 2
		(cell.mark:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = if difference < 0
			then ROUND
			else SQUARE
	end
end

local function fillRow(row: Row, count: number, ids: { string }, now: number)
	local record = row.record
	local place = record:GetAttribute("Place") :: number? or 0
	local mode = Racer.mode()
	row.place.Text = if place > 0 then tostring(place) else "–"
	row.name.Text = Racer.name(record)
	row.total.Text = if place > 0
		then Rules.format(mode, record:GetAttribute("Total") :: number? or 0)
		else "–"
	row.toPar.Text = Racer.standing(record, mode)
	local player, social = Racer.player(record), others("Social")
	local friendship: boolean? = if player and social then social.isFriend(player.UserId) else nil
	local isFriend = friendship == true
	row.friend.gui.Visible = isFriend
	row.ready.Visible = betweenHoles() and record:GetAttribute("GoesOn") == true
	local mark = if Racer.isMe(record) then nil else Marks.of(record)
	if row.mark and (mark == nil or row.mark:GetAttribute("Help") ~= mark) then
		row.mark:Destroy()
		row.mark = nil
	end
	if mark and not row.mark then
		local new = Marks.new(mark, 16)
		new:SetAttribute("Help", mark)
		new.AnchorPoint = Vector2.new(1, 0.5)
		new.Parent = row.left
		row.mark = new
	end
	if row.mark then
		row.mark.Position = UDim2.new(0, PLACE + nameWidth - (if isFriend then 24 else 4), 0.5, 0)
	end
	row.name.Size = UDim2.new(0, nameWidth - (if isFriend then 52 else 32) - (if mark then 26 else 0), 1, 0)

	local wantsButton = player ~= nil
		and player.UserId > 0
		and friendship == false
		and not Racer.isMe(record)
		and rowHeight >= 30
	if wantsButton and not row.add then
		row.add = Kit.button({
			icon = "add_friend",
			onClick = function()
				social.addFriend(player)
			end,
			props = {
				Name = "AddFriend",
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -3, 0.5, 0),
				Size = addSize(),
				ZIndex = 2,
				Parent = row.left,
			},
		})
	elseif row.add and not wantsButton then
		row.add.gui:Destroy()
		row.add = nil
	end

	local scores = Rules.unpackCard(record:GetAttribute("Card") :: string? or "")
	for index = 1, count do
		local cell = row.holes[index]
		if not cell then
			cell = newCell(row.cells)
			cell.gui.Position = UDim2.fromOffset((index - 1) * cellWidth, 0)
			cell.gui.Size = UDim2.new(0, cellWidth, 1, 0)
			row.holes[index] = cell
		end
		local width = math.min(rowHeight - 3, 26)
		cell.mark.Size = UDim2.fromOffset(width, width)
		local playing = index == now and record:GetAttribute("Status") == "Playing"
		fillCell(
			cell,
			scores[index],
			if index <= now then parOf(ids[index]) else nil,
			playing,
			record:GetAttribute("Strokes") :: number? or 0,
			Rules.golden(mode, index, count)
		)
	end
end

-- How many holes are on somebody's card.
local function holesOn(record: State.Record): number
	local count = 0
	for _ in Rules.unpackCard(record:GetAttribute("Card") :: string? or "") do
		count += 1
	end
	return count
end

--[[
	Whoever is nearest to the own result, people before practice opponents, and how it stands: words, record, and 1 when
	they are ahead, -1 when they are behind, 0 when it is even. nil when there is nobody to compare with.
]]
local function rival(): (string?, State.Record?, number)
	local me = State.me()
	local place = me and me:GetAttribute("Place") :: number? or 0
	if not me or place == 0 or State.get("Phase") == "Podium" then
		return nil, nil, 0
	end
	local mine = me:GetAttribute("Total") :: number? or 0
	local holes = holesOn(me)
	local best: State.Record? = nil
	local nearest, gap = math.huge, 0
	for _, record in State.records() do
		local theirs = record:GetAttribute("Place") :: number? or 0
		local difference = mine - (record:GetAttribute("Total") :: number? or 0)
		-- Guests who missed most of the holes stand behind others with more strokes: no honest number for that. And while
		-- a hole is played, whoever is in has one more hole on the card than whoever still plays.
		local fair = theirs > 0
			and math.sign(difference) == math.sign(place - theirs)
			and holesOn(record) == holes
		if record ~= me and fair then
			local far = math.abs(difference) + (if record:GetAttribute("Bot") then 1000000 else 0)
			-- Equally far: whoever is ahead, there is something to win.
			if far < nearest or (far == nearest and difference > gap) then
				best, nearest, gap = record, far, difference
			end
		end
	end
	if not best then
		return nil, nil, 0
	end
	local name = Racer.name(best)
	if gap == 0 then
		return `You are level with {name}`, best, 0
	end
	local amount = tostring(math.abs(gap))
	if Racer.mode().scoring == "Time" then
		local tenths = math.abs(gap)
		amount = if tenths >= 1000
			then string.format("%d:%02d minutes", tenths // 600, tenths % 600 // 10)
			elseif tenths >= 100 then `{tenths // 10} seconds`
			else string.format("%.1f seconds", tenths / 10)
	end
	return if gap > 0 then `You are {amount} behind {name}` else `{name} is {amount} behind you`,
		best,
		math.sign(gap)
end

local RIVAL_ICONS = { [-1] = "arrow_down", [0] = "minus", [1] = "arrow_up" }

-- `below`: under the rows. With many people on a small screen there is no room, then it takes the place of the mode's name.
local function fillRival(words: string?, record: State.Record?, side: number, below: boolean)
	rivalLine.Visible = words ~= nil and below
	local inHeader = words ~= nil and not below
	modeIcon.gui.Visible = not inHeader
	title.TextWrapped, title.TextScaled = inHeader, inHeader -- smaller rather than cut off
	titleLimit.MaxTextSize = if inHeader then RIVAL_SMALL else 100
	title.TextSize = if inHeader then RIVAL_SMALL else 18
	title.Position = UDim2.fromOffset(if inHeader then 4 else 36, 0)
	title.Size = UDim2.fromOffset(PLACE + nameWidth - (if inHeader then 6 else 36), HEADER - 2)
	if inHeader then
		title.Text = words :: string
	elseif words and record then
		rivalWords.Text = words
		rivalFace.set(Racer.who(record))
		rivalIcon.set(RIVAL_ICONS[side])
	end
end

-- Whether another line fits without making everything smaller.
local function hasRoom(people: number): boolean
	return freeSpace().Y - Kit.display.top - 16 >= HEADER + people * SMALLEST_ROW + RIVAL + 2 * PADDING
end

-- Stands in the own row; when the rows are too low for a finger, beside the button that closes the card.
local function placeHelp(row: Row)
	local level = Settings.get("help")
	local gui = help.gui
	if gui:GetAttribute("Help") ~= level then
		gui:SetAttribute("Help", level)
		local old = gui:FindFirstChild("HelpMark", true)
		if old then
			old:Destroy()
		end
		local new = Marks.new(level, 24)
		new.AnchorPoint = Vector2.new(0.5, 0.5)
		new.Position = UDim2.new(0.5, 0, 0.5, -2)
		new.ZIndex = 5
		new.Parent = gui
	end
	local finger = FINGER / sheetScale.Scale
	if rowHeight - 2 >= finger then
		gui.AnchorPoint = Vector2.new(1, 0.5)
		gui.Position = UDim2.new(1, -3, 0.5, 0)
		gui.Parent = row.left
	else
		gui.AnchorPoint = Vector2.new(1, 0)
		gui.Position = UDim2.new(1, -finger - 6, 0, HEADER - 5 - finger) -- sticks out at the top, not over the totals
		gui.Parent = body
	end
	gui.Size = UDim2.fromOffset(finger, finger)
end

local function refresh()
	local count, now = State.get("HoleCount") or 9, State.get("HoleNumber") or 1
	local ids = holeIds()
	local list = Racer.sorted()
	local known: { [State.Record]: boolean } = {}
	for _, record in list do
		known[record] = true
	end
	for record, row in rows do
		if not known[record] then
			removeRow(row)
		end
	end
	for _, record in list do
		rows[record] = rows[record] or newRow(record)
	end
	local words, nearest, side = rival()
	local foot = if words and hasRoom(#list) then RIVAL else 0
	local wanted = `{count} {#list} {State.get("Mode")} {freeSpace()} {Kit.display.top} {foot}`
	if wanted ~= builtFor then
		builtFor = wanted
		layout(count, #list, foot)
	end

	local mode = Racer.mode()
	modeIcon.set(mode.icon)
	title.Text = mode.name
	fillRival(words, nearest, side, foot > 0)
	goOn.gui.Visible = betweenHoles() and not State.mine("GoesOn")
	local below = if double.Visible and now == count then DOUBLE_DROP else 0
	headMark.Position =
		UDim2.fromOffset((now - 1) * cellWidth + (cellWidth - 26) / 2, (HEADER - 4 - 26) / 2 + below)
	for index, head in heads do
		head.TextColor3 = if index == now
			then Kit.theme.accent.on
			elseif index == count and double.Visible then Kit.theme.ink
			else Kit.theme.muted
	end
	-- The hole that is played stays in the picture when there are more than fit.
	local middle = (now - 0.5) * cellWidth * Kit.display.factor * sheetScale.Scale
		- holesArea.AbsoluteWindowSize.X / 2
	holesArea.CanvasPosition = Vector2.new(math.max(middle, 0), 0)

	for line, record in list do
		local row = rows[record]
		fillRow(row, count, ids, now)
		if Racer.isMe(record) then
			placeHelp(row)
		end
		local y = (line - 1) * rowHeight
		local left = { Position = UDim2.fromOffset(0, y) }
		local cells = { Position = UDim2.fromOffset(0, HEADER + y) }
		row.left.Size = UDim2.new(1, 0, 0, rowHeight - 2)
		row.cells.Size = UDim2.fromOffset(cellWidth * count, rowHeight - 2)
		if row.line == 0 then
			row.left.Position, row.cells.Position = left.Position, cells.Position
		elseif row.line ~= line then
			-- Whoever overtakes passes above the others.
			row.left.ZIndex = if line < row.line then 3 else 1
			Kit.spring(row.left, left, 0.5)
			Kit.spring(row.cells, cells, 0.5)
		end
		row.line = line
	end
end

-- Several changes in one moment are drawn once.
function touch()
	if not stale then
		stale = true
		task.delay(0.1, function()
			stale = false
			if shown then
				refresh()
			end
		end)
	end
end

function Scores.show()
	if shown or not State.get("HoleNumber") then
		return
	end
	shown = true
	local target = screen or build()
	target.gui.Enabled = true
	refresh()
	-- Between two holes it goes away by itself, and with Tab when the key is let go.
	local stays = not held and not betweenHoles()
	close.gui.Visible = stays
	outside.Visible = stays
	Kit.appear(body.Parent :: Frame, 0.3)
	Kit.sound("scorecard")
	Scores.changed:fire()
end

function Scores.hide()
	if not shown then
		return
	end
	shown = false
	(screen :: Kit.Screen).gui.Enabled = false
	if leave then
		leave()
		leave = nil
	end
	Scores.changed:fire()
end

function Scores.toggle()
	if shown then
		Scores.hide()
	else
		Scores.show()
		if shown then
			leave = Kit.focus.enter(body, Scores.hide, close.gui)
		end
	end
end

function Scores.isShown(): boolean
	return shown
end

function Scores.start()
	State.racerAdded:connect(touch)
	State.racerRemoved:connect(touch)
	State.racerChanged:connect(touch)
	Kit.display.changed:connect(touch)
	local social = others("Social")
	if social then
		social.changed:connect(touch)
	end
	State.watch("HoleNumber", touch)
	Settings.watch("help", touch)
	State.watch("Phase", function(phase)
		if phase == "HoleResult" then
			-- First the own result, then everybody's.
			local hud = others("Hud")
			local waited = task.wait(0.5)
			while hud and hud.announcing() and waited < LONGEST_WAIT do
				waited += task.wait(0.1)
			end
			-- After the last hole the podium shows the results.
			if State.get("Phase") == "HoleResult" and State.get("NextHoleId") ~= "" then
				Scores.show()
			end
		elseif not held then
			Scores.hide()
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.Tab and not UserInputService:GetFocusedTextBox() then
			held = true
			Scores.show()
		elseif input.KeyCode == Enum.KeyCode.ButtonSelect and not processed then
			Scores.toggle()
		elseif
			not processed and (input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA)
		then
			wantsToGoOn()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Tab and held then
			held = false
			if State.get("Phase") ~= "HoleResult" then
				Scores.hide()
			end
		end
	end)
end

return Scores
