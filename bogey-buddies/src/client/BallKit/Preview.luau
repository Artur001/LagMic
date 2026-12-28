--!strict
--[[
	Turning models for the shop: a ball, a hat on the player's own ball, or a trail and a celebration as a moving drawing.

	Dozens of them may be in a list, so one loop serves them all, those that nobody can see stand still, and a turning
	model costs nothing but a new camera angle.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Colours = require(ReplicatedStorage.Shared.Colours)
local Figures = require(script.Parent.Figures)
local Frame = require(script.Parent.Parent.Frame)
local Sketch = require(script.Parent.Sketch)

type Show = {
	stage: Frame,
	time: number,
	visible: boolean,
	nextLook: number, -- when to find out again whether somebody can see it
	drawn: boolean, -- at least once
	viewport: ViewportFrame?,
	camera: Camera?,
	middle: Vector3,
	distance: number,
	ball: Figures.Figure?,
	hat: Figures.Figure?,
	hatPlace: CFrame,
	rolls: boolean,
	sketch: Sketch.Sketch?,
}

local FOV = 30
local ZOOM = 2 * math.tan(math.rad(FOV / 2)) -- studs that fit into the picture per stud of distance
local TURN = 0.9 -- radians per second
local RAISED = 0.32 -- how far above we look from
local LIGHT = Vector3.new(0.55, -1, -0.75) -- seen from the camera: from behind the left shoulder
local TILT = CFrame.Angles(0.25, 0, -0.3) -- a ball that stands straight looks like a globe
local ROLL_ANGLE = 0.35 -- a rolling ball is seen a little from the front
local LOOK_EVERY = 0.2
local FELT = Color3.fromRGB(70, 146, 82)

local Preview = {}

local shows: { [Show]: boolean } = {}
local running = false
local parts: { BasePart }, frames: { CFrame } = {}, {}

-- Whether any part of it is on the screen: all frames around it are visible, and no scrolling list hides it.
local function canBeSeen(gui: GuiObject): boolean
	local place, size = gui.AbsolutePosition, gui.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		return false
	end
	local above: Instance? = gui
	while above do
		if above:IsA("GuiObject") then
			if not above.Visible then
				return false
			elseif above:IsA("ScrollingFrame") or above.ClipsDescendants then
				local from, to = above.AbsolutePosition, above.AbsolutePosition + above.AbsoluteSize
				if
					place.X > to.X
					or place.Y > to.Y
					or place.X + size.X < from.X
					or place.Y + size.Y < from.Y
				then
					return false
				end
			end
		elseif above:IsA("LayerCollector") then
			return above.Enabled
		end
		above = above.Parent
	end
	return false
end

local function lookFrom(angle: number): CFrame
	return CFrame.Angles(0, angle, 0) * CFrame.Angles(-RAISED, 0, 0)
end

local function placeFigure(figure: Figures.Figure, base: CFrame, time: number)
	local count = Figures.place(figure, base, time, parts, frames, 0)
	for index = 1, count do
		parts[index].CFrame = frames[index]
	end
end

local function draw(show: Show)
	show.drawn = true
	local time = show.time
	local viewport, camera = show.viewport, show.camera
	if viewport and camera then
		local look = lookFrom(if show.rolls then ROLL_ANGLE else time * TURN)
		camera.CFrame = look + show.middle + look.LookVector * -show.distance
		viewport.LightDirection = look:VectorToWorldSpace(LIGHT)
		if show.rolls and show.ball then
			placeFigure(show.ball, CFrame.Angles(0, 0, -time * 7) * TILT, 0)
		elseif show.hat and #show.hat.movers > 0 then
			placeFigure(show.hat, show.hatPlace, time)
		end
	end
	if show.sketch then
		Sketch.draw(show.sketch, time)
	end
end

local function update(dt: number)
	local now = os.clock()
	for show in shows do
		if now >= show.nextLook then
			show.nextLook = now + LOOK_EVERY
			show.visible = canBeSeen(show.stage)
		end
		if show.visible then
			local still = (show.stage.Parent :: Instance):GetAttribute("Still") == true
			if not still then
				show.time += dt
			end
			if not (still and show.drawn) then
				draw(show)
			end
		end
	end
end

local function addViewport(show: Show)
	local viewport = Instance.new("ViewportFrame")
	viewport.BackgroundTransparency = 1
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.ZIndex = 2
	viewport.Ambient = Color3.fromRGB(150, 146, 168)
	viewport.LightColor = Color3.fromRGB(255, 244, 222)
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Parent = show.stage
	show.viewport, show.camera = viewport, camera
end

local function ballOf(skin: string, tint: Color3, parent: Instance): Figures.Figure
	local entry = Catalog.get("Skin", skin) or Catalog.list("Skin")[1]
	return Figures.new(`ball_{entry.id}`, if entry.tint then tint else nil, parent)
end

-- kind and id as in the catalog; skin and colour are what the player's own ball looks like.
function Preview.new(kind: string, id: string, skin: string, colour: number): GuiObject
	local root = Instance.new("Frame")
	root.Name = `Preview_{id}`
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	if kind == "Trail" or kind == "Celebration" then
		-- Many of them are white: they are shown where they will be seen, on felt.
		root.BackgroundTransparency = 0
		root.BackgroundColor3 = FELT
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 9)
		corner.Parent = root
	end
	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.AnchorPoint = Vector2.new(0.5, 0.5)
	stage.Position = UDim2.fromScale(0.5, 0.5)
	stage.Size = UDim2.fromScale(1, 1)
	stage.BackgroundTransparency = 1
	stage.Parent = root
	local square = Instance.new("UIAspectRatioConstraint")
	square.Parent = stage

	local show: Show = {
		stage = stage,
		time = 0,
		visible = false,
		nextLook = 0,
		drawn = false,
		viewport = nil,
		camera = nil,
		middle = Vector3.zero,
		distance = 1.3 / ZOOM,
		ball = nil,
		hat = nil,
		hatPlace = CFrame.new(0, 0.5, 0),
		rolls = false,
		sketch = nil,
	}
	local tint = Colours.of(colour)
	local entry = Catalog.get(kind, id)
	if kind == "Celebration" then
		show.sketch = if entry then Sketch.celebration(entry, tint, stage) else nil
	else
		addViewport(show)
		local viewport = show.viewport :: ViewportFrame
		local ball = ballOf(if kind == "Skin" then id else skin, tint, viewport)
		show.ball = ball
		placeFigure(ball, TILT, 0)
		if kind == "Hat" and entry then
			local hat = Figures.new(`hat_{id}`, nil, viewport)
			show.hat = hat
			placeFigure(hat, show.hatPlace, 0)
			-- Hat and ball fill the picture together.
			local top = Figures.top(hat)
			show.middle = Vector3.new(0, top / 2, 0)
			show.distance = (1.25 + top) / ZOOM
		elseif kind == "Trail" and entry then
			show.rolls = true
			show.distance = 1 / Sketch.STUD / ZOOM
			-- The ball stands to the right, where the drawing has room for it.
			local aside = (Vector2.new(0.5, 0.5) - Sketch.BALL) / Sketch.STUD
			show.middle = lookFrom(ROLL_ANGLE):VectorToWorldSpace(Vector3.new(aside.X, -aside.Y, 0))
			show.sketch = Sketch.trail(entry, tint, stage)
		end
	end

	shows[show] = true
	root.Destroying:Once(function()
		shows[show] = nil
	end)
	if not running then
		running = true
		Frame.on("Overlay", update)
	end
	return root
end

return Preview
