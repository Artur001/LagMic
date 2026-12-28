--!strict
--[[
	The clubhouse between two matches: builds the scenery ahead of time, shows the winners, then lets everybody walk around.
	Avatars, the board and the toys in it are in src/client/Avatars. The server decides who stands where (Services/Gallery).
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Client = script.Parent.Parent
local Art = require(Client.Art)
local Avatars = require(Client.Avatars)
local Board = require(Client.Avatars.Club.Board)
local Camera = require(script.Parent.Camera)
local Content = require(ReplicatedStorage.Shared.Content)
local Curtain = require(Client.Curtain)
local Device = require(Client.Device)
local Evening = require(Client.Avatars.Club.Evening)
local Figurines = require(Client.Avatars.Club.Figurines)
local Frame = require(Client.Frame)
local HoleBuilder = require(Client.World.HoleBuilder)
local Holes = require(script.Parent.Holes)
local Kit = require(Client.UI.Kit)
local Others = require(Client.UI.Others)
local Preload = require(Client.Preload)
local Quality = require(Client.Quality)
local Signal = require(ReplicatedStorage.Shared.Signal)
local State = require(script.Parent.State)
local Theme = require(Client.World.Theme)
local Toys = require(Client.Avatars.Club.Toys)
local Values = require(Client.World.Values)

local Clubhouse = {
	course = Evening, -- its music, sounds and air, like a course
	built = nil :: HoleBuilder.BuiltHole?, -- the scenery, maybe before it is shown
	open = false,
	opened = Signal.new(), -- (built)
	rebuilt = Signal.new(), -- (built): the same clubhouse goes on, but its scenery is new
	closed = Signal.new(), -- ()
}

-- Milliseconds per frame for building: while people play, between holes, and when everybody is looking at it.
local BUDGET_AHEAD, BUDGET_PAUSE, BUDGET_NOW = 2, 6, 12
local ORIGIN = CFrame.new(Content.CLUBHOUSE_ORIGIN)

-- The picture of the winners.
local SHOW, SHORTEST = 7.5, 5 -- seconds; with less time than that left there is no show
local ARRIVE = 2.6
local FAR, HIGH, ASIDE = 36, 14, math.rad(38) -- where the camera comes from
local NEAR, EYE, FOV = 24, 7, 45
local LOOK = 1.2 -- height of what it looks at: the lower half of the screen is for the cards
-- The three winners with their hats: how much has to be in the picture, and how high the middle of it is.
local WIDTH, HEIGHT, MIDDLE = 16.5, 9.4, 3
local ASIDE_TIME = 0.8 -- seconds until they stand where a phone has room for them
local DRIFT = math.rad(4)
local HANDS_OFF = 1.5 -- nobody ends the show by accident before that
local CHEER_AT, APPLAUSE_AT = 0.9, 1.3

local doc: Content.Hole? = nil
local places: { CFrame } = {} -- the steps of the podium
local figurines: Figurines.Figurines? = nil
local toys: Toys.Toys? = nil
local extras: Folder? = nil -- everything here that is not scenery
local stopFrame: (() -> ())? = nil
local clock, showTime = 0, math.huge
-- The part of the screen that the cards leave free, from 0 to 1, and since when.
type Room = { left: number, top: number, right: number, bottom: number }
local room: Room? = nil
local roomSince = 0

local function build(file: Content.Hole, budget: number?): HoleBuilder.BuiltHole
	return HoleBuilder.build(file, ORIGIN, Art.get(true), {
		course = Evening,
		weak = Quality.level == 1,
		budgetMs = budget,
	})
end

-- Builds the scenery a second time, in the same place, with what the library has now. That may be while people are here.
-- Returns what stands there afterwards.
local function buildAgain(first: HoleBuilder.BuiltHole): HoleBuilder.BuiltHole
	local second = first:again(function(coming)
		if Clubhouse.open then
			coming:update(clock)
		end
	end)
	if not second then
		return first -- the next course has begun
	end
	Clubhouse.built = second
	if Clubhouse.open then
		second:update(clock)
		toys = Toys.new(second)
		Clubhouse.rebuilt:fire(second)
	end
	first:destroy(true)
	return second
end

-- Fetches what it needs. When some meshes cannot be had it is built again without them (see Controllers/Holes).
local function fetch(first: HoleBuilder.BuiltHole, progress: ((share: number) -> ())?)
	if not first:wait() then
		return
	end
	if progress then
		progress(0)
	end
	local standing = first
	local function isOpen(): boolean
		return Clubhouse.open and Clubhouse.built == standing
	end
	Preload.hole(Art.get(true), {
		course = "clubhouse",
		model = function()
			return standing.model
		end,
		isSeen = isOpen,
		renew = function(isBroken: boolean)
			if isOpen() then
				Theme.apply(Evening, true) -- perhaps the sky is among them
			end
			if isBroken then
				standing = buildAgain(standing)
			end
		end,
	}, progress)
end

local function prepare(budget: number)
	local built, file = Clubhouse.built, doc
	if built then
		built.options.budgetMs = budget
	elseif file then
		local new = build(file, budget)
		Clubhouse.built = new
		if not Curtain.isDown() then
			task.spawn(fetch, new, nil)
		end
	end
end

-- The show ----------------------------------------------------------------------------------------------------------------

-- On a phone the cards cover most of the screen, and nobody can walk behind them: there the show goes on until the player
-- presses "Walk around".
local function isSmall(): boolean
	return Kit.display.isCompact() and not Device.vr
end

--[[
	The winners in the free part of the screen: the picture gets as wide as they need, and turns until they stand there. The
	camera stays where it is; further back there would be things in front of it.
]]
local function asideShot(eye: Vector3, centre: Vector3, free: Room): (CFrame, number)
	local size = Camera.size()
	local shape = size.X / size.Y
	local middle = centre + Vector3.new(0, MIDDLE, 0)
	local away = (middle - eye).Magnitude
	local tall = math.max(HEIGHT / (free.bottom - free.top), WIDTH / (free.right - free.left) / shape)
		/ (2 * away)
	local plain = CFrame.lookAt(eye, middle)
	local right = (free.left + free.right - 1) * tall * shape * away
	local up = (1 - free.top - free.bottom) * tall * away
	local at = middle - plain.RightVector * right - plain.UpVector * up
	return CFrame.lookAt(eye, at), math.deg(2 * math.atan(tall))
end

-- A gentle arc down to the podium; with less motion the picture stands still.
local function winnersShot(time: number): (CFrame?, number?)
	showTime = time
	local first = places[1]
	local centre = (first.Position + places[2].Position + places[3].Position) / 3
	local front = (first.LookVector * Vector3.new(1, 0, 1)).Unit
	local calm = Kit.calm()
	local along = if calm then 1 else math.clamp(time / ARRIVE, 0, 1)
	local rest = (1 - along) ^ 3
	local angle = if calm
		then 0
		else ASIDE * rest - DRIFT * math.sin(math.max(time - 1, 0) * 0.35) * (1 - rest)
	local away = NEAR + (FAR - NEAR) * rest
	local eye = centre
		+ CFrame.fromOrientation(0, angle, 0):VectorToWorldSpace(front) * away
		+ Vector3.new(0, EYE + (HIGH - EYE) * rest, 0)
	local shot = CFrame.lookAt(eye, centre + Vector3.new(0, 2.5 + (LOOK - 2.5) * (1 - rest), 0))
	local fov = FOV
	if room then
		local part = if calm then 1 else math.clamp((time - roomSince) / ASIDE_TIME, 0, 1)
		part *= part * (3 - 2 * part)
		local aside, wide = asideShot(eye, centre, room)
		shot, fov = shot:Lerp(aside, part), FOV + (wide - FOV) * part
	end
	return shot, fov
end

local function celebrate(folder: Folder)
	local light = Instance.new("Part")
	light.Name = "Spotlight"
	light.Anchored = true
	light.CanCollide = false
	light.CanTouch = false
	light.CanQuery = false
	light.Transparency = 1
	light.Size = Vector3.one * 0.2
	local first = places[1].Position + Vector3.new(0, 2, 0)
	light.CFrame = CFrame.lookAt((places[1] * CFrame.new(0, 15, -9)).Position, first)
	local lamp = Instance.new("SpotLight")
	lamp.Color = Color3.fromHex("FFE2A8")
	lamp.Brightness = 3
	lamp.Range = 34
	lamp.Angle = 42
	lamp.Parent = light
	light.Parent = folder

	task.wait(CHEER_AT)
	local step = State.mine("Podium") or 0
	if not Clubhouse.open or folder ~= extras then
		return
	elseif step > 0 then
		Avatars.cheer(step)
	end
	local effects: any = Others("Effects")
	local burst: ((string, Vector3) -> ())? = if effects then effects.celebrate else nil
	for _, record in State.records() do
		local place = places[record:GetAttribute("Podium") :: number? or 0]
		if place and burst then
			burst(record:GetAttribute("Celebration") :: string? or "confetti", place.Position)
			task.wait(0.35)
		end
	end
	task.wait(APPLAUSE_AT - CHEER_AT)
	Avatars.applaud()
end

-- The cards of the podium screen are coming in and leave only this part of the screen free: the winners move there.
function Clubhouse.makeRoom(free: Room)
	if not room then
		roomSince = showTime
	end
	room = free
end

--[[
	Ends the picture of the winners, so that the player can walk. Happens by itself after a while, or as soon as the player
	uses the controls for walking.
]]
function Clubhouse.walk()
	if Camera.mode == "Show" then
		Camera.endShow()
	end
end

local WALKING_KEYS: { [Enum.KeyCode]: boolean } = {}
for _, key in
	{
		Enum.KeyCode.W,
		Enum.KeyCode.A,
		Enum.KeyCode.S,
		Enum.KeyCode.D,
		Enum.KeyCode.Up,
		Enum.KeyCode.Down,
		Enum.KeyCode.Left,
		Enum.KeyCode.Right,
		Enum.KeyCode.Space,
	}
do
	WALKING_KEYS[key] = true
end

local function wantsToWalk(input: InputObject, processed: boolean)
	if not Clubhouse.open or processed or showTime < HANDS_OFF or GuiService.SelectedObject then
		return
	end
	local stick = input.KeyCode == Enum.KeyCode.Thumbstick1 and input.Position.Magnitude > 0.4
	local finger = input.UserInputType == Enum.UserInputType.Touch and not isSmall()
	if stick or finger or WALKING_KEYS[input.KeyCode] then
		Clubhouse.walk()
	end
end

-- Open and closed ---------------------------------------------------------------------------------------------------------

local function update(dt: number)
	clock += dt
	local built = Clubhouse.built
	if built then
		built:update(clock)
	end
	if toys then
		toys:step(if Camera.mode == "Avatar" then Avatars.root(Players.LocalPlayer) else nil, dt, Kit.calm())
	end
	if figurines then
		figurines:step(clock, Kit.calm())
	end
end

local function open()
	local file = doc
	if Clubhouse.open or not file then
		return
	end
	prepare(BUDGET_NOW)
	if Curtain.isDown() then
		Curtain.wait(function(progress)
			fetch(Clubhouse.built :: HoleBuilder.BuiltHole, progress)
		end)
		if State.get("Phase") ~= "Podium" then
			return -- the next course has begun, its first hole lifts the curtain
		end
		Curtain.lift()
	end
	local built = Clubhouse.built :: HoleBuilder.BuiltHole
	Clubhouse.open = true
	-- The cards of the podium may have asked for their room before the clubhouse was ready.
	clock, showTime, roomSince = 0, 0, 0
	Theme.apply(Evening, true)
	local folder = Instance.new("Folder")
	folder.Name = "ClubhouseExtras"
	folder.Parent = workspace
	extras = folder
	figurines = Figurines.new(places, folder)
	toys = Toys.new(built)
	stopFrame = Frame.on("World", update)
	if (State.timeLeft() or SHOW) >= SHORTEST then
		Camera.show(winnersShot, if isSmall() then math.huge else SHOW)
	end
	Clubhouse.opened:fire(built)
	task.spawn(celebrate, folder)
	Board.new(ORIGIN * Values.frame(file.spots.board), folder)
end

local function close()
	if not Clubhouse.open then
		return
	end
	Clubhouse.open, room = false, nil
	if stopFrame then
		stopFrame()
		stopFrame = nil
	end
	Clubhouse.walk() -- in case the show is still on
	if Holes.current then
		Theme.apply(Holes.current.course, true)
	end
	Clubhouse.closed:fire()
	if figurines then
		figurines:destroy()
	end
	if extras then
		extras:Destroy()
	end
	if Clubhouse.built then
		Clubhouse.built:destroy() -- a phone needs the memory for the holes
	end
	figurines, toys, extras, Clubhouse.built = nil, nil, nil, nil
end

-- The last hole is on: time to prepare the clubhouse, once that hole itself stands.
local function lookAhead()
	local hole = Holes.current
	local phase = State.get("Phase")
	if
		hole
		and hole.built.done
		and (phase == "Play" or phase == "HoleResult")
		and State.get("HoleNumber") == State.get("HoleCount")
	then
		prepare(if phase == "Play" then BUDGET_AHEAD else BUDGET_PAUSE)
	end
end

function Clubhouse.start()
	local found, file = pcall(Content.hole, "clubhouse")
	if found and file.spots then
		doc = file
		for step, row in file.spots.podium do
			places[step] = ORIGIN * Values.frame(row)
		end
	end
	Avatars.start()
	UserInputService.InputBegan:Connect(wantsToWalk)
	UserInputService.InputChanged:Connect(wantsToWalk)
	-- Somebody who joins now gets the last hole first, and with it the light of its course.
	Holes.opened:connect(function()
		if Clubhouse.open and State.get("Phase") == "Podium" then
			Theme.apply(Evening, true)
		end
	end)
	State.watch("Phase", function(phase)
		if phase == "Podium" then
			while not Holes.current do
				task.wait() -- the camera needs a hole to go back to
			end
			if State.get("Phase") == "Podium" then
				open()
			end
		else
			close()
		end
	end)
	while true do
		task.wait(1)
		lookAhead()
	end
end

return Clubhouse
