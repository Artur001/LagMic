--!strict
--[[
	In the clubhouse everybody wears a sign above their head: the name, and the title for what they did in this match
	(Shared/Titles). It takes the place of Roblox's own name, so that the two never lie on top of each other.

	While the camera shows the winners only they wear one: whoever stands in front of the podium must not hide their faces.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent
local Camera = require(Client.Controllers.Camera)
local Colours = require(ReplicatedStorage.Shared.Colours)
local Kit = require(Client.UI.Kit)
local State = require(Client.Controllers.State)
local Titles = require(ReplicatedStorage.Shared.Titles)

type Sign = {
	humanoid: Humanoid,
	before: Enum.HumanoidDisplayDistanceType,
	gui: BillboardGui,
	paper: Frame, -- behind the title
	icon: Kit.Icon,
	label: TextLabel,
	title: string,
}

local Signs = {}

local LOOK_EVERY = 0.25 -- seconds
local WIDTH, HEIGHT = 230, 46 -- units, more than any sign needs
local ABOVE = 1.1 -- studs between the head and the sign, for hair and hats
local FAR = 90 -- studs
local NAME, TITLE = 13, 14 -- letters
local LONGEST = 16 -- characters of a name

local signs: { [Player]: Sign } = {}
local looked = -math.huge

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
	local gui = Kit.make("BillboardGui", {
		Name = "Sign",
		Adornee = head,
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = FAR,
		Size = UDim2.fromOffset(WIDTH * factor, HEIGHT * factor),
		SizeOffset = Vector2.new(0, 0.5), -- stands on its place
		StudsOffsetWorldSpace = Vector3.new(0, head.Size.Y / 2 + ABOVE, 0),
	}, {
		Kit.make("Frame", {
			Name = "Rows",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.fromOffset(WIDTH, HEIGHT),
		}, {
			Kit.make("UIScale", { Scale = factor }),
			Kit.make("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, 2),
			}),
			title,
			name,
		}),
	})
	gui.Parent = head
	local sign = {
		humanoid = humanoid,
		before = humanoid.DisplayDistanceType,
		gui = gui,
		paper = title,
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

local function look()
	local winnersOnly = Camera.mode == "Show"
	for player in signs do
		if player.Parent ~= Players then
			remove(player)
		end
	end
	for _, record in State.records() do
		local userId = record:GetAttribute("UserId") :: number? or 0
		local player = if userId ~= 0 then Players:GetPlayerByUserId(userId) else nil
		local character = if player then player.Character else nil
		local head = if character then character:FindFirstChild("Head") else nil
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if player and humanoid and head and head:IsA("BasePart") then
			local sign = signs[player]
			if sign and sign.gui.Adornee ~= head then
				remove(player) -- a new avatar
				sign = nil
			end
			if not sign then
				sign = new(record, humanoid, head)
				signs[player] = sign
			end
			local title = record:GetAttribute("Title") :: string? or ""
			if sign.title ~= title then
				write(sign, title)
			end
			local shown = not winnersOnly or (record:GetAttribute("Podium") :: number? or 0) > 0
			if sign.gui.Enabled ~= shown then
				sign.gui.Enabled = shown
			end
		end
	end
end

-- Call it every frame while everybody is in the clubhouse.
function Signs.step(now: number)
	if now - looked >= LOOK_EVERY then
		looked = now
		look()
	end
end

function Signs.clear()
	looked = -math.huge
	for player in signs do
		remove(player)
	end
end

return Signs
