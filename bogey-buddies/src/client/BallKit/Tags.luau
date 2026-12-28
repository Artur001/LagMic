--!strict
--[[
	The name above a ball: a small pill in the racer's colour, with a heart for friends and a robot for practice
	opponents. A tag steps back when it would be in the way: near the cup, in the middle of the picture while the player
	aims, and while its ball lies in the same place as the ball everything is about, as they all do at the tee.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(script.Parent.Parent.Art)
local ArtLibrary = require(script.Parent.Parent.World.ArtLibrary)
local Colours = require(ReplicatedStorage.Shared.Colours)
local Screen = require(script.Parent.Parent.UI.Kit.Screen)
local others = require(script.Parent.Parent.UI.Others)

export type Tag = {
	gui: BillboardGui,
	pill: Frame,
	edge: UIStroke,
	label: TextLabel,
	userId: number, -- 0: nobody who could be a friend
	heart: Frame?, -- shown for friends
	drawn: { GuiObject }, -- everything of the sign that fades
	alpha: number, -- shown now, 0 to 1
	written: number,
	halfWidth: number, -- pixels
	height: number,
}

local INK = Color3.fromHex("2B2540")
local FONT = Font.fromEnum(Enum.Font.FredokaOne)
local HEIGHT, TEXT = 20, 13
local SIGN = 9 -- how much wider half the pill is with a sign
local LONGEST = 16 -- characters
local STEPS = 10 -- so many shades between hidden and shown
local NEAR, FAR = 34, 120 -- studs: full size of the crowd in the distance is only noise

local Tags = {}

local function box(
	parent: Instance,
	x: number,
	y: number,
	width: number,
	height: number,
	round: number
): Frame
	local frame = Instance.new("Frame")
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = INK
	frame.Position = UDim2.fromOffset(x, y)
	frame.Size = UDim2.fromOffset(width, height)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, round)
	corner.Parent = frame
	frame.Parent = parent
	return frame
end

-- A small picture before the name: our own icon if there is one, otherwise put together from a few boxes.
local function addSign(tag: Tag, icon: ArtLibrary.Icon?, build: (Frame) -> { GuiObject }): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Sign"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(14, 14)
	holder.LayoutOrder = -1
	if icon then
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.Image = icon.image
		image.ImageRectOffset = icon.offset
		image.ImageRectSize = icon.size
		image.ImageColor3 = INK
		image.Parent = holder
		table.insert(tag.drawn, image)
	else
		for _, piece in build(holder) do
			table.insert(tag.drawn, piece)
		end
	end
	holder.Parent = tag.pill
	tag.halfWidth += SIGN
	tag.written = -1
	return holder
end

local function robot(holder: Frame): { GuiObject }
	local head = box(holder, 1, 4, 12, 9, 3)
	local antenna = box(holder, 6, 0, 2, 5, 1)
	local left, right = box(holder, 4, 7, 2, 3, 1), box(holder, 8, 7, 2, 3, 1)
	left.BackgroundColor3 = Color3.new(1, 1, 1)
	right.BackgroundColor3 = Color3.new(1, 1, 1)
	left.ZIndex, right.ZIndex = 2, 2
	return { head, antenna, left, right }
end

local function heart(holder: Frame): { GuiObject }
	local red = Color3.fromHex("D92B4B")
	local parts = { box(holder, 1, 2, 7, 7, 4), box(holder, 6, 2, 7, 7, 4), box(holder, 3, 4, 8, 8, 2) }
	parts[3].Rotation = 45
	for _, part in parts do
		part.BackgroundColor3 = red
	end
	return parts :: { any }
end

-- People become friends while they play, so this is asked again and again. It costs one look into a table.
local function showFriend(tag: Tag)
	local social = if tag.userId > 0 then others("Social") else nil
	local isFriend = social ~= nil and social.isFriend(tag.userId) == true
	local old = tag.heart
	if isFriend and not old then
		tag.heart = addSign(tag, nil, heart)
	elseif old and not isFriend then
		for index = #tag.drawn, 1, -1 do
			if tag.drawn[index]:IsDescendantOf(old) then
				table.remove(tag.drawn, index)
			end
		end
		old:Destroy()
		tag.heart = nil
		tag.halfWidth -= SIGN
	end
end

local function shorten(name: string): string
	local length = utf8.len(name)
	if not length or length <= LONGEST then
		return name
	end
	return string.sub(name, 1, (utf8.offset(name, LONGEST) :: number) - 1) .. "…"
end

function Tags.new(racer: Configuration, carrier: BasePart): Tag
	local record: any = racer
	local factor = math.max(Screen.factor, 1) -- as large as the rest of the interface
	local gui = Instance.new("BillboardGui")
	gui.Name = "NameTag"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.ClipsDescendants = false
	gui.Size = UDim2.fromOffset(200 * factor, (HEIGHT + 4) * factor)
	gui.SizeOffset = Vector2.new(0, 0.5)
	gui.Adornee = carrier

	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.AnchorPoint = Vector2.new(0.5, 0.5)
	pill.Position = UDim2.fromScale(0.5, 0.5)
	pill.Size = UDim2.fromOffset(0, HEIGHT)
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.BackgroundColor3 = Colours.of(record:GetAttribute("Colour") or 1)
	pill.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = pill
	local scale = Instance.new("UIScale")
	scale.Scale = factor
	scale.Parent = pill
	local edge = Instance.new("UIStroke")
	edge.Color = INK
	edge.Thickness = 1.5
	edge.Parent = pill
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = pill
	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.VerticalAlignment = Enum.VerticalAlignment.Center
	row.SortOrder = Enum.SortOrder.LayoutOrder
	row.Padding = UDim.new(0, 4)
	row.Parent = pill

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.FontFace = FONT
	label.TextSize = TEXT
	label.TextColor3 = INK
	label.AutoLocalize = false
	label.Text = shorten(record:GetAttribute("DisplayName") or "")
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromScale(0, 1)
	label.Parent = pill
	pill.Parent = gui
	gui.Parent = carrier

	local tag: Tag = {
		gui = gui,
		pill = pill,
		edge = edge,
		label = label,
		userId = if record:GetAttribute("Bot") then 0 else record:GetAttribute("UserId") or 0,
		heart = nil,
		drawn = {},
		alpha = 0,
		written = -1,
		halfWidth = (12 + (utf8.len(label.Text) or 8) * 3.6) * factor,
		height = HEIGHT * factor,
	}
	if record:GetAttribute("Bot") then
		addSign(tag, Art.get():icon("bot"), robot)
	end
	return tag
end

function Tags.colour(tag: Tag, number: number)
	tag.pill.BackgroundColor3 = Colours.of(number)
end

function Tags.lift(tag: Tag, height: number)
	tag.gui.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
end

-- What the view of this frame looks like, for all tags.
export type Eye = {
	frame: CFrame,
	screen: Vector2, -- pixels
	focal: number, -- pixels per stud at a distance of one stud
	aiming: boolean,
	cup: Vector3?, -- where the hole is, top of the flag not included
}

local function toScreen(eye: Eye, point: Vector3): (number, number, number)
	local seen = eye.frame:PointToObjectSpace(point)
	local depth = -seen.Z
	local factor = eye.focal / math.max(depth, 0.1)
	return seen.X * factor, -seen.Y * factor, depth
end

local function write(tag: Tag, step: number)
	tag.written = step
	local clear = 1 - step / STEPS
	tag.gui.Enabled = step > 0
	tag.pill.BackgroundTransparency = clear
	tag.edge.Transparency = clear
	tag.label.TextTransparency = clear
	for _, part in tag.drawn do
		if part:IsA("ImageLabel") then
			part.ImageTransparency = clear
		else
			part.BackgroundTransparency = clear
		end
	end
end

-- Fades the tag of a ball whose tag hangs at `top`. `hidden`: the ball cannot be seen anyway, or lies among others.
function Tags.update(tag: Tag, eye: Eye, top: Vector3, hidden: boolean, dt: number)
	showFriend(tag)
	local wanted = 0
	if not hidden then
		local x, y, depth = toScreen(eye, top)
		wanted = if depth < 1 then 0 else 1 - 0.55 * math.clamp((depth - NEAR) / (FAR - NEAR), 0, 1)
		if wanted > 0 and eye.aiming then
			-- The way the ball will roll runs through the middle of the picture.
			local near = math.min(eye.screen.X, eye.screen.Y) * 0.32
			local off = math.sqrt(x * x + y * y) / near
			wanted *= math.clamp(off * 1.4 - 0.4, 0.12, 1)
		end
		local cup = eye.cup
		if wanted > 0 and cup then
			local cupX, cupY, cupDepth = toScreen(eye, cup)
			if cupDepth > 1 then
				local reach = 1.6 * eye.focal / cupDepth + 6
				if
					math.abs(x - cupX) < tag.halfWidth + reach
					and math.abs(y - tag.height / 2 - cupY) < tag.height / 2 + reach
				then
					wanted = math.min(wanted, 0.15)
				end
			end
		end
	end
	if tag.alpha ~= wanted then
		local change = dt * 5
		tag.alpha += math.clamp(wanted - tag.alpha, -change, change)
	end
	local step = math.floor(tag.alpha * STEPS + 0.5)
	if step ~= tag.written then
		write(tag, step)
	end
end

function Tags.destroy(tag: Tag)
	tag.gui:Destroy()
end

return Tags
