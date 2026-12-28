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
local Evening = require(Client.Avatars.Club.Evening)
local Figurines = require(Client.Avatars.Club.Figurines)
local Frame = require(Client.Frame)
local HoleBuilder = require(Client.World.HoleBuilder)
local Holes = require(script.Parent.Holes)
local Kit = require(Client.UI.Kit)
local Others = require(Client.UI.Others)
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
local LOOK, LOOK_PHONE = 1.2, -1.2 -- height of what it looks at: the lower half of the screen is for the cards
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

local function prepare(budget: number)
	local built = Clubhouse.built
	if built then
		built.options.budgetMs = budget
	elseif doc then
		Clubhouse.built = HoleBuilder.build(doc, ORIGIN, Art.get(), {
			course = Evening,
			weak = Quality.level == 1,
			budgetMs = budget,
		})
	end
end

-- The show ----------------------------------------------------------------------------------------------------------------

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
	local low = if Kit.display.isCompact() then LOOK_PHONE else LOOK
	return CFrame.lookAt(eye, centre + Vector3.new(0, 2.5 + (low - 2.5) * (1 - rest), 0)), FOV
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
	if stick or WALKING_KEYS[input.KeyCode] or input.UserInputType == Enum.UserInputType.Touch then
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
	local built = Clubhouse.built :: HoleBuilder.BuiltHole
	Clubhouse.open = true
	clock, showTime = 0, 0
	Theme.apply(Evening, true)
	local folder = Instance.new("Folder")
	folder.Name = "ClubhouseExtras"
	folder.Parent = workspace
	extras = folder
	figurines = Figurines.new(places, folder)
	toys = Toys.new(built)
	stopFrame = Frame.on("World", update)
	if (State.timeLeft() or SHOW) >= SHORTEST then
		Camera.show(winnersShot, SHOW)
	end
	Clubhouse.opened:fire(built)
	task.spawn(celebrate, folder)
	Board.new(ORIGIN * Values.frame(file.spots.board), folder)
end

local function close()
	if not Clubhouse.open then
		return
	end
	Clubhouse.open = false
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
