--!strict
--[[
	The holes on this client: loads the one that is played, builds what it looks like, runs the ball
	simulation, and prepares the next hole in the background so that nobody ever sees a loading screen.

	Whoever has finished can get a practice ball (Controllers/Practice.luau): `Holes.practice` is the same hole with a
	simulation of its own, in which that ball is alone. Nothing about it leaves this device.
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
	arrived: number?, -- how much of what it needs is there, from 0 to 1, since somebody fetches it
	isComplete: boolean, -- nothing more will come
}

local Holes = {
	opened = Signal.new(), -- (hole): can be played, the scenery may still be growing
	shot = Signal.new(), -- (power, hole): the own ball was hit just now
	closed = Signal.new(), -- (hole)
	rebuilt = Signal.new(), -- (hole): the same hole goes on, but everything in hole.built is new
	happened = Signal.new(), -- (ball id, event, hole): bounces, splashes, the cup ... when they are seen
	current = nil :: Hole?,
	practice = nil :: Hole?,
	PRACTICE = -1, -- the id of the practice ball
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

local function build(doc: Content.Hole, slot: number, budget: number?): HoleBuilder.BuiltHole
	return HoleBuilder.build(doc, CFrame.new(Content.origin(slot)), Art.get(true), {
		course = Content.course(doc.course),
		weak = Quality.level == 1,
		budgetMs = budget,
	})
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
		built = build(doc, slot, budget),
		arrived = nil,
		isComplete = false,
	}
end

-- Moves what turns and swings on a hole that is being played.
local function moveAlong(hole: Hole, built: HoleBuilder.BuiltHole)
	built:update(Holes.clock(hole) / PhysicsConfig.TICK_RATE)
end

-- Builds a hole a second time, in the same place, with what the library has now. That may be while it is played; ball, camera
-- and aim do not notice.
local function buildAgain(loaded: Prepared)
	local first = loaded.built
	local function isPlayed(): Hole?
		local hole = Holes.current
		return if hole and hole.built == first then hole else nil
	end
	local second = first:again(function(coming)
		local hole = isPlayed()
		if hole then
			moveAlong(hole, coming)
		end
	end)
	if not second then
		return -- the others have gone on
	end
	loaded.built = second
	local hole = isPlayed()
	if hole then
		hole.built = second
		if Holes.practice then
			Holes.practice.built = second
		end
		moveAlong(hole, second)
		Holes.rebuilt:fire(hole)
	end
	first:destroy(true)
end

-- Fetches what a hole needs, and returns when it is there. Roblox does not hand out everything (see Preload), and nobody can
-- play on ground that is not there: then the hole is built again, without the missing things. Two at once would build it
-- twice, so whoever asks for a hole that is being fetched already waits with the first one.
local function fetch(loaded: Prepared, progress: ((share: number) -> ())?)
	local isFirst = loaded.arrived == nil
	loaded.arrived = loaded.arrived or 0
	if not loaded.built:wait() then
		return
	end
	if not isFirst then
		while not loaded.isComplete and not loaded.built:isGone() do
			if progress then
				progress(loaded.arrived or 0)
			end
			task.wait()
		end
		return
	end
	local function report(share: number)
		loaded.arrived = share
		if progress then
			progress(share)
		end
	end
	report(0)
	local function isPlayed(): boolean
		local hole = Holes.current
		return hole ~= nil and hole.built == loaded.built
	end
	Preload.hole(Art.get(true), {
		course = loaded.doc.course,
		model = function()
			return loaded.built.model
		end,
		isSeen = isPlayed,
		renew = function(isBroken: boolean)
			if isPlayed() then
				if State.get("Phase") == "Podium" then
					return -- nobody sees this hole again, and the light belongs to the clubhouse
				end
				Theme.apply(Content.course(loaded.doc.course), true) -- perhaps the sky is among them
			end
			if isBroken then
				buildAgain(loaded)
			end
		end,
	}, report)
	loaded.isComplete = true
end

-- The first holes that the next match may have, as far as anybody can know at the podium.
local function firstHoles(): { string }
	local ids = {}
	for _, name in { "NextCourse", "Card1Course", "Card2Course", "Card3Course" } do
		local course = State.get(name)
		local id = if type(course) == "string" and course ~= "" then Content.course(course).holes[1] else nil
		if id and not table.find(ids, id) then
			table.insert(ids, id)
		end
	end
	return ids
end

-- At the podium there is time to ask for what Roblox did not hand out so far, and for what comes next: the vote is decided
-- two seconds before the first hole opens, and that is not enough on a slow connection.
local function useBreak()
	while Curtain.isDown() do
		task.wait(0.5) -- first comes what a newcomer is about to see
	end
	local library = Art.get(true)
	task.spawn(Preload.again, library)
	Preload.ahead(library, firstHoles())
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
	local isPodium = State.get("Phase") == "Podium"
	if Curtain.isDown() and not isPodium then -- there the clubhouse lifts it
		Curtain.wait(function(progress)
			fetch(loaded, progress)
		end)
		if State.get("Phase") ~= "Podium" then
			Curtain.lift()
		end
		if State.get("HoleSerial") ~= serial then
			loaded.built:destroy() -- the others have gone on, and the next hole is on its way already
			return
		end
	elseif not ready and not isPodium then
		task.spawn(fetch, loaded, nil)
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
	Holes.current, Holes.practice = hole, nil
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
		task.spawn(fetch, coming, nil) -- an answer that never comes must not hold up the holes after this one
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

-- The hole with the ball the player has right now, the real one or the one for practice: `sim.me` is its id.
function Holes.played(): Hole?
	return Holes.practice or Holes.current
end

-- Puts a practice ball down, in the space of the hole. `pull`: how far the cup helps. Without a place it is gone.
function Holes.practise(place: Vector3?, pull: number?)
	local hole = Holes.current
	if not place or not hole then
		Holes.practice = nil
		return
	end
	local old = Holes.practice
	if old then
		-- One tick ago, so that the next picture already shows it there.
		local clock = old.sim.sim.clock - 1
		HoleSim.push(old.sim.sim, Holes.PRACTICE, HoleSim.op("Place", clock, { pos = place }))
		return
	end
	local sim = SimClient.new(hole.world, hole.serial, Holes.PRACTICE, false)
	sim.time = Holes.clock(hole)
	sim.sim.clock = math.floor(sim.time)
	sim.ready = true
	HoleSim.add(sim.sim, Holes.PRACTICE, place).ball.cupPull = pull or 0
	sim.tracks[Holes.PRACTICE] = {
		id = Holes.PRACTICE,
		lag = 0,
		offset = Vector3.zero,
		shown = sim.time,
		pos = place,
		ball = nil,
		aim = nil,
		aimTime = 0,
	}
	local new = table.clone(hole)
	new.sim = sim
	Holes.practice = new
end

-- Whether the player's ball may be hit right now.
function Holes.canShoot(): boolean
	local hole = Holes.played()
	return hole ~= nil
		and State.get("Phase") == "Play"
		and (Holes.practice ~= nil or State.mine("Status") == "Playing")
		and SimClient.canShoot(hole.sim)
end

-- Hits the player's ball. `direction` is level, `power` goes from 0 to 1. Returns false when that is not possible now.
function Holes.shoot(direction: Vector3, power: number): boolean
	local hole = Holes.played()
	if not hole or not Holes.canShoot() then
		return false
	end
	local message = SimClient.shoot(hole.sim, direction, power)
	if not message then
		return false
	end
	if hole == Holes.current then
		Remotes.Shot:FireServer(message)
	end
	aiming = false
	Holes.shot:fire(power, hole)
	return true
end

-- Shows the others where the player aims. Call it as often as you like; power 0 ends it.
function Holes.aim(direction: Vector3, power: number)
	local hole = Holes.current
	local time = os.clock()
	if Holes.practice then
		power = 0 -- nobody else sees this ball
	end
	if not hole or (power <= 0 and not aiming) or (power > 0 and time - lastAim < AIM_INTERVAL) then
		return
	end
	lastAim, aiming = time, power > 0
	local strength = if power > 0 then math.clamp(math.round(power * 255), 1, 255) else 0
	Remotes.Snapshot:FireServer(Codec.aim(hole.serial, HoleSim.packYaw(direction), strength))
end

function Holes.start()
	Theme.configure(Art.get(true), Quality.level == 1)
	Quality.changed:connect(function(level: number)
		Theme.configure(Art.get(true), level == 1)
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
		local practice = Holes.practice
		if practice and not SimClient.update(practice.sim, Holes.clock(hole), dt) then
			-- It slept for a while: the ball lies where it was hit from.
			local entry = practice.sim.sim.entries[Holes.PRACTICE]
			Holes.practice = nil
			Holes.practise(entry.ball.lastRest, entry.ball.cupPull)
		end
	end)
	local ball, on = 0, nil :: Hole?
	local function pass(event)
		Holes.happened:fire(ball, event, on)
	end
	Frame.on("World", function()
		local hole = Holes.current
		if hole then
			local practice = Holes.practice
			local close = ballAtCup(hole) or (practice ~= nil and ballAtCup(practice))
			hole.built:setFlagLift(if close then 1 else 0)
			moveAlong(hole, hole.built)
			for id in hole.sim.tracks do
				ball, on = id, hole
				SimClient.drain(hole.sim, id, pass)
			end
			if practice then
				ball, on = Holes.PRACTICE, practice
				SimClient.drain(practice.sim, Holes.PRACTICE, pass)
			end
		end
	end)

	State.watch("HoleSerial", function(serial)
		if serial then
			open(serial)
		end
	end)
	State.watch("Phase", function(phase)
		if phase == "Podium" then
			useBreak()
		end
	end)
	while true do
		task.wait(1)
		lookAhead()
	end
end

return Holes
