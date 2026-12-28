--!strict
--[[
	The chalk board in the clubhouse: how the last match ended, with everybody's title, and who won most often: tonight on
	this server, and this week in the whole world. The world list leaves out private rooms and matches with a lot of help,
	so in a private room there is only the evening. The board stays there while everybody walks around, for all who want to
	look twice.
]]

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.Content)
local Kit = require(script.Parent.Parent.Parent.UI.Kit)
local Racer = require(script.Parent.Parent.Parent.UI.Racer)
local State = require(script.Parent.Parent.Parent.Controllers.State)
local Titles = require(ReplicatedStorage.Shared.Titles)

local make = Kit.make

local Board = {}

local WIDTH, HEIGHT = 12, 7 -- studs
local DENSITY = 50 -- pixels per stud
local CHALK, PALE, SLATE = Color3.fromHex("FFF8E9"), Color3.fromHex("BFD8CC"), Color3.fromHex("3B7263")
local GOLD = Color3.fromHex("FFD66B")
local ROWS, BEST = 12, 6
local SHARED_BEST = 3 -- names per list when there are two of them
local TOP = 82 -- where the first line begins
local LEFT_WIDTH = 338
local LOW, HIGH = 20, 50 -- rows of the last match, for twelve people and for a few
local TWO_LINES = 42 -- a row as high as this has room for the words of the title

-- With much larger letters there is only room for the picture of a title.
local function largeLetters(): boolean
	local size = GuiService.PreferredTextSize
	return size == Enum.PreferredTextSize.Larger or size == Enum.PreferredTextSize.Largest
end

local function text(
	words: string,
	size: number,
	colour: Color3,
	props: Kit.Props,
	children: { any }?
): TextLabel
	local all: Kit.Props = {
		TextSize = size,
		TextColor3 = colour,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}
	for name, value in props do
		all[name] = value
	end
	local label = Kit.text("title", words, all)
	for _, child in children or {} do
		child.Parent = label
	end
	return label
end

-- One line: place, name, result.
local function line(
	parent: Instance,
	at: UDim2,
	width: number,
	height: number,
	place: number,
	name: string,
	result: string,
	mine: boolean,
	title: Titles.Title?
)
	local row = make("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		Position = at,
		Size = UDim2.fromOffset(width, height),
		Parent = parent,
	})
	local words = title ~= nil and height >= TWO_LINES and not largeLetters()
	local size = math.min(height - 2, 28)
	local side = if #result < 3 then 34 else 72 -- for the result
	local colour = if mine then GOLD else CHALK
	text(tostring(place), size, if place <= 3 then GOLD else PALE, {
		Size = UDim2.new(0, 34, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = row,
	})
	text(name, size, colour, {
		AutoLocalize = false,
		Position = UDim2.fromOffset(42, 0),
		Size = if words
			then UDim2.new(1, -42 - side, 0, 29)
			else UDim2.new(1, -42 - side - (if title then 30 else 0), 1, 0),
		Parent = row,
	})
	if title then
		local picture = if words then 16 else math.min(height - 3, 22)
		Kit.icon(title.icon, { size = picture, colour = PALE, plain = true }, {
			Name = "TitleIcon",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = if words then UDim2.fromOffset(42, 37) else UDim2.new(1, -side - 26, 0.5, 0),
			Parent = row,
		})
		if words then
			text(title.text, 16, PALE, {
				Position = UDim2.fromOffset(63, 28),
				Size = UDim2.new(1, -63, 0, 18),
				Parent = row,
			})
		end
	end
	text(result, size, colour, {
		Position = UDim2.new(1, -70, 0, 0),
		Size = UDim2.new(0, 70, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = row,
	})
end

local function lastMatch(sheet: Instance)
	local course = State.get("Course")
	local known, doc = pcall(Content.course, course)
	text(if known then doc.name else "Last match", 32, GOLD, {
		Position = UDim2.fromOffset(24, 24),
		Size = UDim2.fromOffset(LEFT_WIDTH, 40),
		Parent = sheet,
	})
	local mode = Racer.mode()
	local records = Racer.sorted()
	local height = math.clamp((HEIGHT * DENSITY - TOP - 14) / math.max(#records, 1), LOW, HIGH)
	for index, record in records do
		local place = record:GetAttribute("Place") :: number? or 0
		if index <= ROWS and place > 0 then
			line(
				sheet,
				UDim2.fromOffset(16, TOP + (index - 1) * height),
				LEFT_WIDTH,
				height,
				place,
				Racer.name(record),
				Racer.standing(record, mode),
				Racer.isMe(record),
				(Titles.read(record:GetAttribute("Title")))
			)
		end
	end
end

type Winner = { userId: number, name: string, wins: number }

-- What Services/Rewards/Tonight wrote.
local function tonight(): { Winner }
	local ok, list = pcall(HttpService.JSONDecode, HttpService, State.get("Tonight") or "[]")
	return if ok and type(list) == "table" then list else {}
end

-- One list of winners under its heading. Whoever has the same number of wins shares the place.
local function winners(sheet: Instance, heading: string, list: { Winner }, most: number, top: number)
	local x = LEFT_WIDTH + 34
	local width = WIDTH * DENSITY - x - 18
	local height = if most > SHARED_BEST then 36 else 31
	text(heading, 26, GOLD, {
		Position = UDim2.fromOffset(x + 6, top),
		Size = UDim2.fromOffset(width, 30),
		TextScaled = true, -- a heading is never cut off
		Parent = sheet,
	}, { make("UITextSizeConstraint", { MaxTextSize = 26 }) })
	local place = 1
	for index = 1, math.min(#list, most) do
		local winner = list[index]
		place = if index > 1 and winner.wins == list[index - 1].wins then place else index
		line(
			sheet,
			UDim2.fromOffset(x, top + (if most > SHARED_BEST then TOP - 28 else 36) + (index - 1) * height),
			width,
			height,
			place,
			winner.name,
			tostring(winner.wins),
			winner.userId == Players.LocalPlayer.UserId
		)
	end
end

local function note(sheet: Instance, words: string)
	local x = LEFT_WIDTH + 34
	text(words, 22, PALE, {
		Name = "Note",
		Position = UDim2.fromOffset(x + 6, TOP + 4),
		Size = UDim2.fromOffset(WIDTH * DENSITY - x - 24, 120),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = sheet,
	})
end

-- `week`: of the whole world, nil while it is on its way.
local function bestPlayers(sheet: Instance, week: { Winner }?)
	local evening = tonight()
	if (State.get("HostId") or 0) ~= 0 then
		winners(sheet, "Tonight", evening, BEST, 28)
		if #evening == 0 then
			note(sheet, "Every win against other people is written down here.")
		end
	elseif #evening > 0 and week and #week > 0 then
		winners(sheet, "Tonight", evening, SHARED_BEST, 24)
		winners(sheet, "Wins this week", week, SHARED_BEST, 178)
	elseif #evening > 0 then
		winners(sheet, "Tonight", evening, BEST, 28)
	else
		winners(sheet, "Wins this week", week or {}, BEST, 28)
		if week and #week == 0 then
			note(sheet, "The list of this week is still empty.")
		end
	end
end

local function askForWeek(): { Winner }
	local ok, answer = State.request("Board", "WinsWeek")
	local list: { Winner } = {}
	for index, row in if ok and type(answer) == "table" then answer.rows or {} else {} do
		list[index] = { userId = row.userId, name = row.name, wins = row.value }
	end
	return list
end

-- `frame`: middle of the board, its front looks at the people.
function Board.new(frame: CFrame, parent: Instance)
	local slate = Instance.new("Part")
	slate.Name = "Board"
	slate.Anchored = true
	slate.CanCollide = false
	slate.CanTouch = false
	slate.CanQuery = false
	slate.Material = Enum.Material.SmoothPlastic
	slate.Color = SLATE
	slate.Size = Vector3.new(WIDTH, HEIGHT, 0.2)
	slate.CFrame = frame
	local gui = make("SurfaceGui", {
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = DENSITY,
		LightInfluence = 0.25,
		MaxDistance = 160,
		Parent = slate,
	})
	local sheet = make("Frame", {
		Name = "Sheet",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = gui,
	})
	make("Frame", {
		Name = "Divider",
		BackgroundColor3 = PALE,
		BackgroundTransparency = 0.5,
		Position = UDim2.fromOffset(LEFT_WIDTH + 24, 30),
		Size = UDim2.new(0, 3, 1, -60),
		Parent = sheet,
	})
	local left = make(
		"Frame",
		{ Name = "LastMatch", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = sheet }
	)
	local right = make(
		"Frame",
		{ Name = "Winners", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = sheet }
	)
	slate.Parent = parent

	local week: { Winner }? = nil
	local stale = false
	local function draw()
		stale = false
		left:ClearAllChildren()
		right:ClearAllChildren()
		lastMatch(left)
		bestPlayers(right, week)
	end
	-- The titles and the winner of this match can arrive a moment later.
	local function touch()
		if not stale then
			stale = true
			task.defer(draw)
		end
	end
	local titled = State.racerChanged:connect(function(record: State.Record, attribute: string)
		if attribute == "Title" and record:GetAttribute("Title") ~= "" then
			touch()
		end
	end)
	local match: any = ReplicatedStorage:FindFirstChild("Match")
	local won = match:GetAttributeChangedSignal("Tonight"):Connect(touch)
	slate.Destroying:Once(function()
		titled.disconnect()
		won:Disconnect()
	end)
	draw()
	if (State.get("HostId") or 0) == 0 then
		task.spawn(function()
			week = askForWeek()
			if slate:IsDescendantOf(workspace) then
				touch()
			end
		end)
	end
end

return Board
