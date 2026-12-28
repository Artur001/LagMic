--!strict
--[[
	The first thing anybody sees: the name of the game, and a ball that rolls to the cup while everything arrives. It is drawn
	without a single picture, because pictures would have to be downloaded first.
	It goes up when the game says so (src/client/Curtain.luau sets the attribute "Share" to 1), or by itself after a while:
	whatever may be broken, nobody gets stuck here.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local NAME = "Bogey Buddies" -- the same as in src/shared/Config.luau, which has not arrived yet
local SHORTEST = 0.9 -- seconds: a screen that only flashes up is worse than none
local LONGEST = 14 -- seconds after everything has arrived
local ARRIVED = 0.3 -- how much of the way is done when the place has arrived; the rest is up to the game
local USUAL = 4 -- seconds this usually takes
local ROLL, DROP, LIFT = 0.35, 0.22, 0.5 -- the end: into the cup, and up it goes
local WIDTH, HEIGHT = 900, 500 -- the size in which it is drawn
local LANE, LANE_HEIGHT, BALL = 470, 54, 38

local hex = Color3.fromHex
local PAPER, WOOD, INK = hex("FFF8E9"), hex("8E5730"), hex("3B2C3F")
local FELT, FELT_DARK, LANE_FELT = hex("3FB06B"), hex("1F7F56"), hex("2A9159")
local RED, GOLD = hex("E8364F"), hex("FFC83D")
local COLOURS =
	{ RED, hex("F58A3C"), GOLD, hex("7CC242"), hex("3E9DE0"), hex("FF7B52"), hex("9A62DE"), hex("22B0A2") }
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")

local calm = GuiService.ReducedMotionEnabled

local function make(class: string, properties: { [string]: any }, children: { Instance }?): any
	local object = Instance.new(class)
	for name, value in properties do
		if name ~= "Parent" then
			(object :: any)[name] = value
		end
	end
	for _, child in children or {} do
		child.Parent = object
	end
	object.Parent = properties.Parent
	return object
end

local function circle(
	name: string,
	colour: Color3,
	size: number,
	x: number,
	y: number,
	layer: number,
	parent: Instance
): Frame
	return make("Frame", {
		Name = name,
		BackgroundColor3 = colour,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, x, 0.5, y),
		Size = UDim2.fromOffset(size, size),
		ZIndex = layer,
		Parent = parent,
	}, { make("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
end

-- A row of stitches along the whole width of the parent.
local function stitches(count: number, y: UDim, parent: Instance): Frame
	local seam = make("Frame", {
		Name = "Seam",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, y.Scale, y.Offset),
		Size = UDim2.new(1, 0, 0, 4),
		Parent = parent,
	})
	for index = 1, count do
		make("Frame", {
			Name = "Stitch",
			BackgroundColor3 = PAPER,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			Position = UDim2.fromScale((index - 0.78) / count, 0),
			Size = UDim2.fromScale(0.56 / count, 1),
			Parent = seam,
		}, { make("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	end
	return seam
end

-- Something that hops: it moves up and down around `y`.
type Hopper = { object: GuiObject, y: number }

local eyes: { GuiObject } = {} -- they look at the rolling ball

-- The ball with a face that stands for the first O.
local function face(parent: Instance): Frame
	local ball = circle("Ball", PAPER, 92, 0, 4, 3, parent)
	circle("Side", WOOD, 100, 0, 11, 1, parent)
	for _, x in { -17, 17 } do
		local eye = circle("Eye", INK, 14, x, -2, 4, ball)
		eye.Size = UDim2.fromOffset(13, 19)
		circle("Light", PAPER, 5, 2, -4, 5, eye)
		circle("Cheek", hex("FFB3A7"), 13, x * 1.75, 13, 4, ball)
		table.insert(eyes, eye)
	end
	local mouth = circle("Mouth", INK, 16, 0, 15, 4, ball)
	mouth.Size = UDim2.fromOffset(17, 9)
	circle("Tongue", RED, 7, 0, 2, 5, mouth)
	return ball
end

local function letter(text: string, colour: Color3, turn: number, order: number, parent: Instance): { Hopper }
	local isBall = text == "O"
	local holder = make("Frame", {
		Name = text,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(if isBall then 100 else 0, 130),
		AutomaticSize = if isBall then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		LayoutOrder = order,
		Parent = parent,
	})
	if isBall then
		local inner = make("Frame", {
			Name = "Letter",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Rotation = turn,
			Parent = holder,
		})
		face(inner)
		return { { object = inner, y = 0 } }
	end
	local function copy(name: string, ink: Color3, edge: Color3, y: number, layer: number): Hopper
		local label = make("TextLabel", {
			Name = name,
			BackgroundTransparency = 1,
			FontFace = FONT,
			Text = text,
			TextSize = 128,
			TextColor3 = ink,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			Rotation = turn,
			ZIndex = layer,
			Parent = holder,
		}, {
			make("UIStroke", { Color = edge, Thickness = 5, LineJoinMode = Enum.LineJoinMode.Round }),
		})
		return { object = label, y = y }
	end
	return { copy("Side", WOOD, WOOD, 8, 1), copy("Front", colour, PAPER, 0, 3) }
end

local gui: ScreenGui = make("ScreenGui", {
	Name = "Loading",
	DisplayOrder = 1000,
	ScreenInsets = Enum.ScreenInsets.None,
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
gui:SetAttribute("Share", 0)
local sheet: Frame = make("Frame", {
	Name = "Sheet",
	Active = true, -- nothing behind it reacts
	BackgroundColor3 = PAPER,
	BorderSizePixel = 0,
	Size = UDim2.fromScale(1, 1),
	Parent = gui,
}, {
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(FELT, FELT_DARK) }),
})
local seams = { stitches(40, UDim.new(0, 16), sheet), stitches(40, UDim.new(1, -16), sheet) }
local scale: UIScale = make("UIScale", {})
local stage: Frame = make("Frame", {
	Name = "Stage",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(WIDTH, HEIGHT),
	Parent = sheet,
}, { scale })

local letters: { { Hopper } } = {}
for row, word in string.split(NAME, " ") do
	local line = make("Frame", {
		Name = word,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, (row - 1) * 140),
		Size = UDim2.new(1, 0, 0, 130),
		Parent = stage,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 10),
		}),
	})
	for index, text in string.split(string.upper(word), "") do
		local count = #letters
		table.insert(letters, letter(text, COLOURS[count % #COLOURS + 1], (count * 5) % 9 - 4, index, line))
	end
end

local lane: Frame = make("Frame", {
	Name = "Lane",
	BackgroundColor3 = LANE_FELT,
	BorderSizePixel = 0,
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 355),
	Size = UDim2.fromOffset(LANE, LANE_HEIGHT),
	Parent = stage,
}, {
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
	make("UIStroke", { Color = PAPER, Thickness = 6 }),
})
stitches(14, UDim.new(0.5, 0), lane)
local cup = circle("Cup", INK, 40, LANE / 2 - 40, 5, 2, lane)
cup.Size = UDim2.fromOffset(46, 26)
local pole = make("Frame", {
	Name = "Pole",
	BackgroundColor3 = PAPER,
	BorderSizePixel = 0,
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(1, -40, 0.5, 6),
	Size = UDim2.fromOffset(5, 92),
	ZIndex = 5,
	Parent = lane,
})
make("Frame", {
	Name = "Flag",
	BackgroundColor3 = RED,
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(4, 2),
	Size = UDim2.fromOffset(44, 28),
	ZIndex = 5,
	Parent = pole,
}, { make("UICorner", { CornerRadius = UDim.new(0, 5) }) })
local shadow = circle("Shadow", FELT_DARK, BALL, 0, 0, 3, lane)
shadow.Size = UDim2.fromOffset(BALL, BALL * 0.55)
local ball = circle("Rolling", PAPER, BALL, 0, 0, 4, lane)
for _, dimple in { { -8, -7, 7 }, { 7, -9, 7 }, { 10, 5, 7 }, { -3, 9, 7 }, { 0, -1, 9 } } do
	local isMark = dimple[3] == 9
	circle("Dimple", if isMark then RED else hex("DCD3C4"), dimple[3], dimple[1], dimple[2], 5, ball)
end
local ballScale: UIScale = make("UIScale", { Parent = ball })

local function fit()
	local size = gui.AbsoluteSize
	if size.X > 0 then
		local fitting = math.clamp(math.min(size.X / (WIDTH + 90), size.Y / (HEIGHT + 60)), 0.3, 4)
		scale.Scale = fitting
		for _, seam in seams do
			seam.Size = UDim2.new(1, 0, 0, math.max(math.round(5 * fitting), 2))
		end
	end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

local function rollTo(share: number)
	local from, to = -LANE / 2 + 36, LANE / 2 - 40
	local x = from + (to - from) * share
	ball.Position = UDim2.new(0.5, x, 0.5, -4)
	ball.Rotation = math.deg((x - from) / (BALL / 2))
	shadow.Position = UDim2.new(0.5, x + 3, 0.5, 11)
end
rollTo(0)

local began = os.clock()
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
fit()
ReplicatedFirst:RemoveDefaultLoadingScreen()

local loadedAt: number? = nil
task.spawn(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	loadedAt = os.clock()
end)

local shown = 0
local wave = RunService.RenderStepped:Connect(function(dt)
	local time = os.clock() - began
	local arrived = 1 - math.exp(-time / USUAL)
	local wanted = if loadedAt
		then ARRIVED + (1 - ARRIVED) * (gui:GetAttribute("Share") :: number? or 0)
		else ARRIVED * arrived
	-- Never quite there before it is true, and always moving a little.
	shown = math.max(
		shown,
		shown + (math.min(wanted, 0.94) - shown) * math.min(4 * dt, 1),
		0.5 * arrived * ARRIVED
	)
	rollTo(shown)
	for index, hoppers in letters do
		-- They hop in one after the other, then bob like balls on water.
		local age = math.max(time - 0.04 * index, 0)
		local hop = if calm then 0 else math.exp(-6 * age) * math.cos(14 * age) * 60
		local bob = if calm then 0 else math.sin(3 * time - 0.55 * index) * 4
		for _, hopper in hoppers do
			hopper.object.Position = UDim2.fromOffset(0, hopper.y + bob - hop)
		end
	end
	local blinks = time % 2.7 > 2.58
	for side, eye in eyes do
		eye.Position = UDim2.new(0.5, (if side % 2 == 1 then -17 else 17) + 7 * shown - 2, 0.5, 1)
		eye.Size = UDim2.fromOffset(13, if blinks then 3 else 19)
	end
end)

while true do
	RunService.RenderStepped:Wait()
	local now = os.clock()
	local ready = (gui:GetAttribute("Share") :: number? or 0) >= 1 and now - began >= SHORTEST
	if ready or (loadedAt and now - loadedAt > LONGEST) then
		break
	end
end

-- Into the cup, and up goes the curtain.
wave:Disconnect()
local start = os.clock()
while os.clock() - start < ROLL do
	local part = (os.clock() - start) / ROLL
	rollTo(shown + (1 - shown) * part * part)
	RunService.RenderStepped:Wait()
end
rollTo(1)
shadow.Visible = false
local drop = TweenInfo.new(DROP, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
TweenService:Create(ball, drop, { Position = UDim2.new(0.5, LANE / 2 - 40, 0.5, 8) }):Play()
TweenService:Create(ballScale, drop, { Scale = 0.1 }):Play()
task.wait(DROP)
ball.Visible = false
gui:SetAttribute("Lifting", true)
sheet.Active = false
local lift = TweenService:Create(
	sheet,
	TweenInfo.new(LIFT, Enum.EasingStyle.Quart, Enum.EasingDirection.In),
	{ Position = UDim2.fromScale(0, -1.05) }
)
lift:Play()
task.wait(LIFT + 0.05)
gui:Destroy()
