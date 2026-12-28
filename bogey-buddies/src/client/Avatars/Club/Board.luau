--!strict
--[[
	The chalk board in the clubhouse: how the last match ended, and who won most often this week. It stays there while
	everybody walks around, for all who want to look twice.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.Content)
local Kit = require(script.Parent.Parent.Parent.UI.Kit)
local Racer = require(script.Parent.Parent.Parent.UI.Racer)
local State = require(script.Parent.Parent.Parent.Controllers.State)

local make = Kit.make

local Board = {}

local WIDTH, HEIGHT = 12, 7 -- studs
local DENSITY = 50 -- pixels per stud
local CHALK, PALE, SLATE = Color3.fromHex("FFF8E9"), Color3.fromHex("BFD8CC"), Color3.fromHex("3B7263")
local GOLD = Color3.fromHex("FFD66B")
local ROWS, BEST = 12, 6
local TOP = 82 -- where the first line begins
local LEFT_WIDTH = 338

local function text(words: string, size: number, colour: Color3, props: Kit.Props): TextLabel
	local all: Kit.Props = {
		TextSize = size,
		TextColor3 = colour,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}
	for name, value in props do
		all[name] = value
	end
	return Kit.text("title", words, all)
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
	mine: boolean
)
	local row = make("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		Position = at,
		Size = UDim2.fromOffset(width, height),
		Parent = parent,
	})
	local size = math.min(height - 2, 28)
	local colour = if mine then GOLD else CHALK
	text(tostring(place), size, if place <= 3 then GOLD else PALE, {
		Size = UDim2.new(0, 34, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = row,
	})
	text(name, size, colour, {
		AutoLocalize = false,
		Position = UDim2.fromOffset(42, 0),
		Size = UDim2.new(1, -42 - 72, 1, 0),
		Parent = row,
	})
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
	local height = math.clamp((HEIGHT * DENSITY - TOP - 14) / math.max(#records, 1), 20, 34)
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
				Racer.isMe(record)
			)
		end
	end
end

local function bestOfWeek(sheet: Instance)
	local x = LEFT_WIDTH + 34
	local width = WIDTH * DENSITY - x - 18
	text("Wins this week", 26, GOLD, {
		Position = UDim2.fromOffset(x + 6, 28),
		Size = UDim2.fromOffset(width, 34),
		Parent = sheet,
	})
	local note = text("Win a match and your name stands here!", 22, PALE, {
		Position = UDim2.fromOffset(x + 6, TOP + 4),
		Size = UDim2.fromOffset(width - 6, 90),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Visible = false,
		Parent = sheet,
	})
	local ok, answer = State.request("Board", "WinsWeek")
	if not sheet:IsDescendantOf(workspace) then
		return -- the next match has begun meanwhile
	end
	local rows = if ok and type(answer) == "table" then answer.rows or {} else {}
	note.Visible = #rows == 0
	local me = game:GetService("Players").LocalPlayer.UserId
	for index = 1, math.min(#rows, BEST) do
		local row = rows[index]
		line(
			sheet,
			UDim2.fromOffset(x, TOP + (index - 1) * 36),
			width,
			36,
			row.place,
			row.name,
			tostring(row.value),
			row.userId == me
		)
	end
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
	slate.Parent = parent
	lastMatch(sheet)
	task.spawn(bestOfWeek, sheet)
end

return Board
