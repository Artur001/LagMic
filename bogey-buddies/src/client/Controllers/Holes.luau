--!strict
--[[
	The holes on this client: loads the one that is played, builds what it looks like, runs the ball
	simulation, and prepares the next hole in the background so that nobody ever sees a loading screen.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ArtLibrary = require(script.Parent.Parent.World.ArtLibrary)
local Content = require(Shared.Content)
local Frame = require(script.Parent.Parent.Frame)
local HoleBuilder = require(script.Parent.Parent.World.HoleBuilder)
local HoleData = require(Shared.Physics.HoleData)
local PhysicsConfig = require(Shared.Physics.PhysicsConfig)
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
	closed = Signal.new(), -- (hole)
	happened = Signal.new(), -- (ball id, event, hole): bounces, splashes, the cup ... when they are seen
	current = nil :: Hole?,
}

-- Milliseconds per frame spent on building. The first hole has nothing to hide behind.
local BUDGET_NOW, BUDGET_AHEAD = 12, 2

local prepared: Prepared? = nil
local lastRequest = 0

function Holes.clock(hole: Hole): number
	return math.max((State.now() - hole.epoch) * PhysicsConfig.TICK_RATE, 0)
end

local function prepare(id: string, slot: number, budget: number): Prepared
	local doc = Content.hole(id)
	local data = HoleData.parse(doc)
	return {
		id = id,
		slot = slot,
		doc = doc,
		data = data,
		world = World.new(data),
		built = HoleBuilder.build(
			doc,
			CFrame.new(Content.origin(slot)),
			ArtLibrary.get(),
			{ budgetMs = budget }
		),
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
	loaded.built:setBudget(BUDGET_NOW)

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
	State.act("Ready", serial)
	Holes.opened:fire(hole)
end

-- Builds the next hole while this one is played.
local function lookAhead()
	local hole = Holes.current
	local id = State.get("NextHoleId")
	if hole and not prepared and type(id) == "string" and id ~= "" and hole.built.finished then
		prepared = prepare(id, 1 - State.get("Slot"), BUDGET_AHEAD)
	end
end

function Holes.start()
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
		if hole and not SimClient.update(hole.sim, Holes.clock(hole), dt) then
			-- The device slept for a while: ask where everything is now.
			local time = os.clock()
			if time - lastRequest > 1 then
				lastRequest = time
				State.act("Ready", hole.serial)
			end
		end
	end)
	Frame.on("World", function()
		local hole = Holes.current
		if hole then
			hole.built:update(Holes.clock(hole) / PhysicsConfig.TICK_RATE)
			for id in hole.sim.tracks do
				SimClient.drain(hole.sim, id, function(event)
					Holes.happened:fire(id, event, hole)
				end)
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
