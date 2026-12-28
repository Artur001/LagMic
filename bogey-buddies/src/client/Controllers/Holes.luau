--!strict
--[[
	The holes on this client: loads the one that is played, builds what it looks like, runs the ball
	simulation, and prepares the next hole in the background so that nobody ever sees a loading screen.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Art = require(script.Parent.Parent.Art)
local BallSim = require(Shared.Physics.BallSim)
local Codec = require(Shared.Netcode.Codec)
local Content = require(Shared.Content)
local Curtain = require(script.Parent.Parent.Curtain)
local Frame = require(script.Parent.Parent.Frame)
local HoleBuilder = require(script.Parent.Parent.World.HoleBuilder)
local HoleData = require(Shared.Physics.HoleData)
local HoleSim = require(Shared.Netcode.HoleSim)
local PhysicsConfig = require(Shared.Physics.PhysicsConfig)
local Preload = require(script.Parent.Parent.Preload)
local Quality = require(script.Parent.Parent.Quality)
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Signal)
local SimClient = require(Shared.Netcode.SimClient)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Parent.World.Theme)
local World = require(Shared.Physics.World)

export type Hole = {
	id: string,
	serial: number,
	epoch: number, -- server time at tick 0
	doc: Content.Hole,
	course: Content.Course,
	data: HoleData.HoleData,
	world: World.World,
	origin: Vector3, -- hole space to world space is a plain shift
	sim: SimClient.Client,
	built: HoleBuilder.BuiltHole,
}

-- A hole that is loaded but not played yet.
type Prepared = {
	id: string,
	slot: number,
	doc: Content.Hole,
	data: HoleData.HoleData,
	world: World.World,
	built: HoleBuilder.BuiltHole,
}

local Holes = {
	opened = Signal.new(), -- (hole): can be played, the scenery may still be growing
	shot = Signal.new(), -- (power, hole): the own ball was hit just now
	closed = Signal.new(), -- (hole)
	happened = Signal.new(), -- (ball id, event, hole): bounces, splashes, the cup ... when they are seen
	current = nil :: Hole?,
}

-- Milliseconds per frame spent on building: when everybody is waiting for it, between holes, while somebody plays.
local BUDGET_NOW, BUDGET_PAUSE, BUDGET_AHEAD = 12, 6, 2
-- Other players see where somebody aims, a few times per second.
local AIM_INTERVAL = 0.125
-- The flag is lifted when a ball is this close to the cup.
local FLAG_SHY = 6

local prepared: Prepared? = nil
local lastRequest = 0
local lastAim, aiming = 0, false

function Holes.clock(hole: Hole): number
	return math.max((State.now() - hole.epoch) * PhysicsConfig.TICK_RATE, 0)
end

local function prepare(id: string, slot: number, budget: number): Prepared
	local doc = Content.hole(id)
	local data = HoleData.parse(doc)
	local options: HoleBuilder.Options = {
		course = Content.course(doc.course),
		weak = Quality.level == 1,
		budgetMs = budget,
	}
	return {
		id = id,
		slot = slot,
		doc = doc,
		data = data,
		world = World.new(data),
		built = HoleBuilder.build(doc, CFrame.new(Content.origin(slot)), Art.get(), options),
	}
end

local function open(serial: number)
	local old = Holes.current
	if old and old.serial == serial then
		return
	end
	local id, slot = State.get("HoleId"), State.get("Slot")
	local ready = prepared
	prepared = nil
	if ready and (ready.id ~= id or ready.slot ~= slot) then
		ready.built:destroy()
		ready = nil
	end
	local loaded = ready or prepare(id, slot, BUDGET_NOW)
	loaded.built.options.budgetMs = BUDGET_NOW
	if Curtain.isDown() and State.get("Phase") ~= "Podium" then -- there the clubhouse lifts it
		Curtain.wait(loaded.built, loaded.doc.course)
		if State.get("Phase") ~= "Podium" then
			Curtain.lift()
		end
		if State.get("HoleSerial") ~= serial then
			loaded.built:destroy() -- the others have gone on, and the next hole is on its way already
			return
		end
	end

	local course = Content.course(loaded.doc.course)
	local hole: Hole = {
		id = id,
		serial = serial,
		epoch = State.get("HoleEpoch"),
		doc = loaded.doc,
		course = course,
		data = loaded.data,
		world = loaded.world,
		origin = Content.origin(slot),
		sim = SimClient.new(loaded.world, serial, State.myId(), State.get("Collisions") == true),
		built = loaded.built,
	}
	Holes.current = hole
	if old then
		Holes.closed:fire(old)
		old.built:destroy()
	end
	if not old or old.doc.course ~= hole.doc.course then
		Theme.apply(course, old == nil)
	end
	lastRequest = os.clock()
	State.act("Ready", serial)
	Holes.opened:fire(hole)
end

-- Builds the next hole while this one is played, and fetches what it needs.
local function lookAhead()
	local hole = Holes.current
	local id = State.get("NextHoleId")
	if hole and not prepared and type(id) == "string" and id ~= "" and id ~= hole.id and hole.built.done then
		local budget = if State.get("Phase") == "Play" then BUDGET_AHEAD else BUDGET_PAUSE
		local coming = prepare(id, 1 - State.get("Slot"), budget)
		prepared = coming
		if coming.built:wait() then
			Preload.hole(coming.built.model, coming.doc.course, Art.get())
		end
	end
end

-- The flag makes room for a ball that comes close to the cup.
local function ballAtCup(hole: Hole): boolean
	for _, track in hole.sim.tracks do
		local ball = track.ball
		if ball and ball.state ~= BallSim.SUNK and (track.pos - hole.data.cupPos).Magnitude < FLAG_SHY then
			return true
		end
	end
	return false
end

-- Whether the own ball may be hit right now.
function Holes.canShoot(): boolean
	local hole = Holes.current
	return hole ~= nil
		and State.get("Phase") == "Play"
		and State.mine("Status") == "Playing"
		and SimClient.canShoot(hole.sim)
end

-- Hits the own ball. `direction` is level, `power` goes from 0 to 1. Returns false when that is not possible now.
function Holes.shoot(direction: Vector3, power: number): boolean
	local hole = Holes.current
	if not hole or not Holes.canShoot() then
		return false
	end
	local message = SimClient.shoot(hole.sim, direction, power)
	if not message then
		return false
	end
	Remotes.Shot:FireServer(message)
	aiming = false
	Holes.shot:fire(power, hole)
	return true
end

-- Shows the others where the player aims. Call it as often as you like; power 0 ends it.
function Holes.aim(direction: Vector3, power: number)
	local hole = Holes.current
	local time = os.clock()
	if not hole or (power <= 0 and not aiming) or (power > 0 and time - lastAim < AIM_INTERVAL) then
		return
	end
	lastAim, aiming = time, power > 0
	local strength = if power > 0 then math.clamp(math.round(power * 255), 1, 255) else 0
	Remotes.Snapshot:FireServer(Codec.aim(hole.serial, HoleSim.packYaw(direction), strength))
end

function Holes.start()
	Theme.configure(Art.get(), Quality.level == 1)
	Quality.changed:connect(function(level: number)
		Theme.configure(Art.get(), level == 1)
		if Holes.current then
			Holes.current.built.options.weak = level == 1
		end
	end)

	Remotes.Ball.OnClientEvent:Connect(function(data: buffer)
		if Holes.current then
			SimClient.receive(Holes.current.sim, data)
		end
	end)
	Remotes.Snapshot.OnClientEvent:Connect(function(data: buffer)
		if Holes.current then
			SimClient.receive(Holes.current.sim, data)
		end
	end)

	Frame.on("Simulate", function(dt)
		local hole = Holes.current
		if not hole then
			return
		end
		if not hole.sim.me then
			hole.sim.me = State.myId() -- our record may arrive after the hole
		end
		if not SimClient.update(hole.sim, Holes.clock(hole), dt) then
			-- The device slept for a while, or the answer to the first question got lost: ask where everything is now.
			local time = os.clock()
			if time - lastRequest > 1 then
				lastRequest = time
				State.act("Ready", hole.serial)
			end
		end
	end)
	local ball = 0
	local function pass(event)
		Holes.happened:fire(ball, event, Holes.current)
	end
	Frame.on("World", function()
		local hole = Holes.current
		if hole then
			hole.built:setFlagLift(if ballAtCup(hole) then 1 else 0)
			hole.built:update(Holes.clock(hole) / PhysicsConfig.TICK_RATE)
			for id in hole.sim.tracks do
				ball = id
				SimClient.drain(hole.sim, id, pass)
			end
		end
	end)

	State.watch("HoleSerial", function(serial)
		if serial then
			open(serial)
		end
	end)
	while true do
		task.wait(1)
		lookAhead()
	end
end

return Holes
