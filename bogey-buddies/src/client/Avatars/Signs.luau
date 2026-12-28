--!strict
--[[
	In the clubhouse everybody wears a sign above their head: the name, and the title for what they did in this match
	(Shared/Titles). It takes the place of Roblox's own name, so that the two never lie on top of each other.

	While the camera shows the winners only they wear one: whoever stands in front of the podium must not hide their faces.
	There is not much room below the words that say who won, so it is one line. On a phone the three stand close together,
	and they show their signs in turn, above all heads. Later, when everybody walks around, whoever is far away wears only the
	picture of the title beside the name: many long signs would cover each other.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent
local Camera = require(Client.Controllers.Camera)
local Colours = require(ReplicatedStorage.Shared.Colours)
local Device = require(Client.Device)
local Kit = require(Client.UI.Kit)
local State = require(Client.Controllers.State)
local Titles = require(ReplicatedStorage.Shared.Titles)

type Style =
	"Stack" -- the title above the name
	| "Line" -- side by side
	| "Turn" -- side by side, above all heads

type Sign = {
	humanoid: Humanoid,
	before: Enum.HumanoidDisplayDistanceType,
	gui: BillboardGui,
	rows: Frame, -- title and name
	layout: UIListLayout,
	paper: Frame, -- behind the title
	head: BasePart,
	style: Style,
	words: boolean, -- not only the picture of the title
	icon: Kit.Icon,
	label: TextLabel,
	title: string,
}

local Signs = {}

local LOOK_EVERY = 0.25 -- seconds
local WIDTH, HEIGHT = 320, 46 -- units, more than any sign needs
local TURN = 2.4 -- seconds for each of the winners on a phone
local SIDE = 18 -- units from the middle of the head to the outer end of the sign, on a phone
local ABOVE = 1.1 -- studs between the head and the sign, for hair and hats
local CLOSE = 0.3 -- the same for the winners
local FAR = 90 -- studs
local NEAR, NEAR_WIDE = 20, 34 -- studs from the camera within which the words are shown, on small and on wide screens
local NAME, TITLE = 13, 14 -- letters
local LONGEST = 16 -- characters of a name

local signs: { [Player]: Sign } = {}
local looked = -math.huge
local since = 0 -- when the turns began
local onTurn = 0 -- step of the podium

local function shorten(name: string): string
	local length = utf8.len(name)
	if not length or length <= LONGEST then
		return name
	end
	return string.sub(name, 1, (utf8.offset(name, LONGEST) :: number) - 1) .. "…"
end

local function pill(name: string, order: number, height: number, colour: Color3): Frame
	return Kit.make("Frame", {
		Name = name,
		LayoutOrder = order,
		BackgroundColor3 = colour,
		Size = UDim2.fromOffset(0, height),
		AutomaticSize = Enum.AutomaticSize.X,
	}, {
		Kit.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Kit.make("UIStroke", { Color = Kit.theme.ink, Thickness = 1.5 }),
		Kit.make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 9) }),
		Kit.make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 4),
		}),
	})
end

local function new(record: State.Record, humanoid: Humanoid, head: BasePart): Sign
	local factor = Kit.display.factor
	local title = pill("Title", 1, 22, Kit.theme.gold)
	local icon = Kit.icon(
		"star",
		{ size = 16, colour = Kit.theme.ink, plain = true },
		{ LayoutOrder = 1, Parent = title }
	)
	local label = Kit.text(
		"strong",
		"",
		{ TextSize = TITLE, TextColor3 = Kit.theme.ink, LayoutOrder = 2, Parent = title }
	)
	title.Visible = false
	local colour = Colours.of(record:GetAttribute("Colour") :: number? or 1)
	local name = pill("Name", 2, 19, colour)
	Kit.text("strong", shorten(record:GetAttribute("DisplayName") :: string? or ""), {
		AutoLocalize = false,
		TextSize = NAME,
		TextColor3 = Kit.theme.on(colour),
		Parent = name,
	})
	local layout = Kit.make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Padding = UDim.new(0, 2),
	})
	local rows = Kit.make("Frame", {
		Name = "Rows",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
	}, { Kit.make("UIScale", { Scale = factor }), layout, title, name })
	local gui = Kit.make("BillboardGui", {
		Name = "Sign",
		Adornee = head,
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = FAR,
		Size = UDim2.fromOffset(WIDTH * factor, HEIGHT * factor),
		SizeOffset = Vector2.new(0, 0.5), -- stands on its place
		StudsOffsetWorldSpace = Vector3.new(0, head.Size.Y / 2 + ABOVE, 0),
	}, { rows })
	gui.Parent = head
	local sign = {
		humanoid = humanoid,
		before = humanoid.DisplayDistanceType,
		gui = gui,
		rows = rows,
		layout = layout,
		paper = title,
		head = head,
		style = "Stack" :: Style,
		words = true,
		icon = icon,
		label = label,
		title = "",
	}
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	return sign
end

local function remove(player: Player)
	local sign = signs[player]
	if sign then
		signs[player] = nil
		sign.gui:Destroy()
		if sign.humanoid.Parent then
			sign.humanoid.DisplayDistanceType = sign.before
		end
	end
end

local function write(sign: Sign, value: string)
	sign.title = value
	local title = Titles.read(value)
	sign.paper.Visible = title ~= nil
	if title then
		-- Without the number, that one is on the own card: up here a short word is read from further away.
		sign.icon.set(title.icon)
		sign.label.Text = title.text
	end
end

-- `step`: of the podium. `lift`: studs from this head up to the highest one.
local function arrange(sign: Sign, style: Style, step: number, lift: number)
	if style == "Turn" then
		-- They hop for joy, all at different times.
		sign.gui.StudsOffsetWorldSpace = Vector3.new(0, lift + sign.head.Size.Y / 2 + CLOSE, 0)
	end
	if sign.style == style then
		return
	end
	sign.style = style
	-- The outer two reach inwards, so that nothing gets below the cards and buttons at the side.
	local side = if style ~= "Turn" or step == 1 then 0 elseif step == 2 then 1 else -1
	sign.gui.SizeOffset = Vector2.new(side * (0.5 - SIDE / WIDTH), 0.5)
	sign.layout.FillDirection = if style == "Stack"
		then Enum.FillDirection.Vertical
		else Enum.FillDirection.Horizontal
	sign.layout.HorizontalAlignment = if side == 0
		then Enum.HorizontalAlignment.Center
		elseif side > 0 then Enum.HorizontalAlignment.Left
		else Enum.HorizontalAlignment.Right
	if style ~= "Turn" then
		local above = if style == "Line" then CLOSE else ABOVE
		sign.gui.StudsOffsetWorldSpace = Vector3.new(0, sign.head.Size.Y / 2 + above, 0)
	end
end

local function headOf(record: State.Record): (Player?, BasePart?, Humanoid?)
	local userId = record:GetAttribute("UserId") :: number? or 0
	local player = if userId ~= 0 then Players:GetPlayerByUserId(userId) else nil
	local character = if player then player.Character else nil
	if not character then
		return nil, nil, nil
	end
	local head = character:FindFirstChild("Head")
	return player,
		if head and head:IsA("BasePart") then head else nil,
		character:FindFirstChildOfClass("Humanoid")
end

local function stepOf(record: State.Record): number
	return record:GetAttribute("Podium") :: number? or 0
end

-- How somebody wears the sign while everybody walks around. Two studs of difference, so that it does not flicker.
local function wantsWords(sign: Sign): boolean
	local near = if Kit.display.isCompact() or Device.screen == "TV" then NEAR else NEAR_WIDE
	local far = (sign.head.Position - workspace.CurrentCamera.CFrame.Position).Magnitude
	return far < near + (if sign.words then 2 else 0)
end

local function look(now: number)
	local winnersOnly = Camera.mode == "Show"
	local inTurn = winnersOnly and Kit.display.isCompact() and not Device.vr
	for player in signs do
		if player.Parent ~= Players then
			remove(player)
		end
	end
	local records = State.records()
	local highest = -math.huge
	local steps: { number } = {}
	for _, record in records do
		local _, head = headOf(record)
		if head and stepOf(record) > 0 then
			highest = math.max(highest, head.Position.Y)
			table.insert(steps, stepOf(record))
		end
	end
	table.sort(steps)
	local turn = if inTurn and #steps > 0 then steps[(now - since) // TURN % #steps + 1] else 0
	for _, record in records do
		local player, head, humanoid = headOf(record)
		if player and humanoid and head then
			if signs[player] and signs[player].head ~= head then
				remove(player) -- a new avatar
			end
			local sign = signs[player] or new(record, humanoid, head)
			signs[player] = sign
			local title = record:GetAttribute("Title") :: string? or ""
			if sign.title ~= title then
				write(sign, title)
			end
			local step = stepOf(record)
			local words = winnersOnly or wantsWords(sign)
			if sign.words ~= words then
				sign.words = words
				sign.label.Visible = words
			end
			local style: Style = if winnersOnly and step > 0
				then (if inTurn then "Turn" else "Line")
				elseif words then "Stack"
				else "Line"
			arrange(sign, style, step, highest - head.Position.Y)
			local shown = not winnersOnly or (step > 0 and (not inTurn or step == turn))
			if sign.gui.Enabled ~= shown then
				sign.gui.Enabled = shown
			end
			if shown and inTurn and onTurn ~= turn then
				Kit.pop(sign.paper, 1.2)
			end
		end
	end
	onTurn = turn
end

-- Call it every frame while everybody is in the clubhouse.
function Signs.step(now: number)
	if now - looked >= LOOK_EVERY then
		if looked < 0 then
			since = now
		end
		looked = now
		look(now)
	end
end

function Signs.clear()
	looked = -math.huge
	for player in signs do
		remove(player)
	end
end

return Signs
