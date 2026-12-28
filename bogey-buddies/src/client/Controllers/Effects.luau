--!strict
--[[
	Everything that happens to a ball gets its answer here: dust, sparks, splashes, rings, props that react, celebrations.
	Each client plays them from its own picture of the game (Holes.happened), nothing goes over the network.

		Effects.play("splash", position)                          -- a burst from Fx/Recipes, by name
		Effects.play("bounce", position, { normal = n, speed = 40, colour = c, scale = 1.6 })
		Effects.celebrate("hearts", cup)                          -- one of the celebrations of Shared/Catalog

	Rules: the ball, the lane and the aim line stay readable, the own ball counts more than the others', and players who
	want less motion get half of it without flashes, shaking and camera moves.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Art = require(script.Parent.Parent.Art)
local BallSim = require(Shared.Physics.BallSim)
local Bursts = require(script.Parent.Parent.Fx.Bursts)
local Camera = require(script.Parent.Camera)
local Celebrations = require(script.Parent.Parent.Fx.Celebrations)
local Device = require(script.Parent.Parent.Device)
local Colours = require(Shared.Colours)
local Figures = require(script.Parent.Parent.Fx.Figures)
local Frame = require(script.Parent.Parent.Frame)
local Glow = require(script.Parent.Parent.Fx.Glow)
local Grounds = require(script.Parent.Parent.Fx.Grounds)
local HoleData = require(Shared.Physics.HoleData)
local Holes = require(script.Parent.Holes)
local PhysicsConfig = require(Shared.Physics.PhysicsConfig)
local Pops = require(script.Parent.Parent.Fx.Pops)
local Quality = require(script.Parent.Parent.Quality)
local Recipes = require(script.Parent.Parent.Fx.Recipes)
local Rush = require(script.Parent.Parent.Fx.Rush)
local Settings = require(script.Parent.Settings)
local State = require(script.Parent.State)
local Surfaces = require(Shared.Physics.Surfaces)
local Theme = require(script.Parent.Parent.World.Theme)

export type Options = {
	normal: Vector3?, -- the way it goes, default up
	speed: number?, -- of the impact, studs per second: a harder one gives off more
	colour: Color3?,
	scale: number?,
	amount: number?, -- 0 to 1, instead of `speed`
}

local FAR = 170 -- studs: what happens to others further away than this is not drawn
local OTHERS = 0.55 -- share of the particles for balls of others
local BOUNCE_PAUSE = 0.06 -- a ball that rattles in a corner gives off one bounce per this many seconds
local PRACTICE_CHEER = 0.35 -- share of the confetti for a practice ball in the cup
local CHEER = 0.16 -- seconds between the drop and the celebration
local DUO_SECONDS = 3 -- two friends finish within this time
local ACE_SECONDS = 2.8
local ACE_TURN = 0.5 -- radians around the cup in this time
local ACE_ASKS = 3 -- ways the camera looks at in one frame, so that the picture never stops
-- Where the way can begin: how far around the cup from where the camera is now, and how many studs higher up. The smaller
-- changes come first.
local ACE_STARTS = {
	{ 0, 0 },
	{ 0.6, 0 },
	{ -0.6, 0 },
	{ 0, 4 },
	{ 1.2, 0 },
	{ -1.2, 0 },
	{ 0.6, 4 },
	{ -0.6, 4 },
	{ 1.2, 4 },
	{ -1.2, 4 },
	{ 2.2, 0 },
	{ -2.2, 0 },
	{ 3.1, 0 },
	{ 2.2, 4 },
	{ -2.2, 4 },
	{ 3.1, 4 },
}
local ALWAYS = { "putt", "bounce", "land", "kick", "sparks", "splash", "drop", "poof", "back", "confetti" }

-- What the engineer of a course may call things that throw a ball back.
local SPRINGY = { "bump", "tramp", "spring", "toadstool", "duck", "drum", "cushion", "button" }

local Effects = {}

-- What is remembered about each ball.
type Memory = { state: number, rolled: number, bouncedAt: number }
local memories: { [number]: Memory } = {}

-- Who finished just now, for the duo.
local finished: { { id: number, userId: number, at: number } } = {}
local friendship: { [string]: boolean } = {}

local waving = 0 -- seconds that the flag still cheers
local flagParts: { BasePart } = {}
local flagFrames: { CFrame } = {}

local dim: ColorCorrectionEffect? = nil
local dimAge = math.huge
local showing = false -- the camera belongs to a hole in one
local checked = 0

local WHITE = Color3.new(1, 1, 1)
local UP = Vector3.yAxis

-- For everybody ------------------------------------------------------------------------------------------------------------

function Effects.play(name: string, position: Vector3, options: Options?)
	local chosen: Options = options or {}
	local speed = chosen.speed
	local amount = chosen.amount or if speed then math.clamp(speed / 45, 0.35, 1) else 1
	Bursts.play(name, position, chosen.normal, chosen.colour, amount, chosen.scale)
end

-- Plays a celebration, `position` is the middle of the cup's rim. `scale` 1 is the size for the own ball.
function Effects.celebrate(id: string, position: Vector3, options: { scale: number?, ace: boolean? }?)
	local chosen = options or {} :: { scale: number?, ace: boolean? }
	local hole = Holes.current
	Celebrations.start(id, position, {
		size = chosen.scale or 1,
		share = if (chosen.scale or 1) < 1 then 0.7 else 1,
		ace = chosen.ace,
		accent = if hole then Color3.fromHex(hole.course.accent) else nil,
	})
end

-- Helpers -------------------------------------------------------------------------------------------------------------------

local function racerColour(id: number): Color3
	local record = if id == Holes.PRACTICE then State.me() else State.record(id)
	return if record then Colours.of(record:GetAttribute("Colour") :: any or 1) else WHITE
end

local function memoryOf(id: number): Memory
	local memory = memories[id]
	if not memory then
		memory = { state = BallSim.REST, rolled = 0, bouncedAt = 0 }
		memories[id] = memory
	end
	return memory
end

local function tooFar(place: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - place).Magnitude > FAR
end

local function springy(prop: string): boolean
	for _, word in SPRINGY do
		if string.find(prop, word, 1, true) then
			return true
		end
	end
	return false
end

local function isCannon(prop: string): boolean
	return string.find(prop, "cannon", 1, true) ~= nil
end

local function isPortal(prop: string): boolean
	return string.find(prop, "portal", 1, true) ~= nil or string.find(prop, "mirror", 1, true) ~= nil
end

-- The water that a ball fell into: its surface, at the ball. The ball itself is already below it.
local function waterLevel(hole: Holes.Hole, pos: Vector3): Vector3
	local height = -math.huge
	for _, zone in hole.world.zones do
		local top = zone.pos.Y + zone.hy
		local reach = math.max(zone.hx, zone.hz)
		local aside = Vector3.new(pos.X - zone.pos.X, 0, pos.Z - zone.pos.Z).Magnitude
		if
			zone.kind == HoleData.ZONE_WATER
			and aside < reach * 1.5
			and top > pos.Y - 1
			and top < pos.Y + 3
		then
			height = math.max(height, top)
		end
	end
	local terrain: any = hole.doc.terrain
	if height == -math.huge and terrain and terrain.water and terrain.water > pos.Y - 1 then
		height = terrain.water
	end
	return if height == -math.huge then pos else Vector3.new(pos.X, height + 0.06, pos.Z)
end

-- The way out of the portal at this place. An event only knows the way out of the other end.
local function portalFront(hole: Holes.Hole, pos: Vector3, normal: Vector3): Vector3
	local best, front = 4, normal
	for _, zone in hole.world.zones do
		if zone.kind == HoleData.ZONE_PORTAL or zone.kind == HoleData.ZONE_PORTAL_EXIT then
			local distance = (zone.pos - pos).Magnitude
			if distance < best then
				best, front = distance, zone.front
			end
		end
	end
	return front
end

-- A hole in one ------------------------------------------------------------------------------------------------------------

-- Time seems to stop: the camera glides around the cup and the world steps back a little behind the gold.
local function aceMoment(cup: Vector3, hole: Holes.Hole)
	if Bursts.calm or Device.vr then
		return
	end
	local start = workspace.CurrentCamera.CFrame
	local away = (start.Position - cup) * Vector3.new(1, 0, 1)
	local angle = if away.Magnitude > 0.5 then math.atan2(away.Z, away.X) else 0
	local function eyeAt(from: number, rise: number, turn: number, eased: number): Vector3
		local around = angle + from + turn * eased
		local far = 16 + 5 * eased
		return cup + Vector3.new(math.cos(around) * far, 6.5 + rise + 1.5 * eased, math.sin(around) * far)
	end
	-- A palm, a wall or the spectators may stand here, and nothing a little further round or higher up.
	local star = cup + Vector3.new(0, 0.4, 0)
	local crowdOn = Camera.crowdAround(star)
	local from, rise, turn = 0, 0, ACE_TURN
	local least, asked = math.huge, 0
	for _, begin in ACE_STARTS do
		local change = math.abs(begin[1]) + begin[2] / 4
		if change >= least then
			break
		end
		for _, way in { ACE_TURN, -ACE_TURN } do
			if asked == ACE_ASKS then
				asked = 0
				task.wait()
				if Holes.current ~= hole then
					return
				end
			end
			asked += 1
			local places = {}
			for step = 0, 2 do
				places[step + 1] = eyeAt(begin[1], begin[2], way, step / 2)
			end
			local cost = change + crowdOn(places)
			if cost < least then
				from, rise, turn, least = begin[1], begin[2], way, cost
			end
		end
	end
	showing = true
	Camera.show(function(t)
		local eased = 1 - (1 - math.min(t / ACE_SECONDS, 1)) ^ 2
		if t >= ACE_SECONDS - 0.02 then
			showing = false
		end
		return CFrame.lookAt(eyeAt(from, rise, turn, eased), cup + Vector3.new(0, 3 + 2.5 * eased, 0)),
			66 - 6 * eased
	end, ACE_SECONDS, star)

	local effect = dim or Instance.new("ColorCorrectionEffect")
	effect.Name = "Ace"
	-- The course's own correction sits in Lighting; there may be only one, so this one lives in the camera.
	effect.Parent = workspace.CurrentCamera
	dim, dimAge = effect, 0
end

local function endAce()
	if showing then
		showing = false
		Camera.endShow()
	end
	if dim then
		dim:Destroy()
		dim = nil
	end
	dimAge = math.huge
end

local function updateDim(dt: number)
	local effect = dim
	if not effect then
		return
	end
	dimAge += dt
	-- Half a second in, more than a second out: never a flash.
	local strength = math.clamp(dimAge / 0.5, 0, 1) * math.clamp((3.4 - dimAge) / 1.2, 0, 1)
	if dimAge >= 3.4 then
		effect:Destroy()
		dim = nil
	else
		effect.Brightness = -0.09 * strength
		effect.Saturation = 0.18 * strength
	end
end

-- Two friends ----------------------------------------------------------------------------------------------------------------

-- Asks Roblox once per pair. Waits.
local function areFriends(a: number, b: number): boolean
	local key = if a < b then `{a} {b}` else `{b} {a}`
	local known = friendship[key]
	if known == nil then
		local player = Players:GetPlayerByUserId(a)
		if not player then
			return false
		end
		local ok, answer = pcall(player.IsFriendsWithAsync, player, b)
		if not ok then
			return false -- maybe next time
		end
		known = answer
		friendship[key] = known
	end
	return known
end

local function noteFinish(id: number, cup: Vector3, hole: Holes.Hole)
	local record = State.record(id)
	local userId: any = if record then record:GetAttribute("UserId") else 0
	if not userId or userId == 0 then
		return
	end
	local now = os.clock()
	local recent = {}
	for _, one in finished do
		if now - one.at <= DUO_SECONDS and one.id ~= id then
			table.insert(recent, one)
		end
	end
	finished = table.clone(recent)
	table.insert(finished, { id = id, userId = userId, at = now })
	for _, one in recent do
		if areFriends(one.userId, userId) then
			finished = {} -- one duo for the two, not another one with the next friend
			task.wait(math.max(now + 0.7 - os.clock(), 0))
			if Holes.current == hole then
				Celebrations.duo(cup, racerColour(one.id), racerColour(id))
			end
			return
		end
	end
end

-- What happens to balls ---------------------------------------------------------------------------------------------------------

type Moment = {
	id: number,
	event: BallSim.Event,
	hole: Holes.Hole,
	at: Vector3, -- in the world
	own: boolean,
	share: number, -- of the particles
	accent: Color3,
}

local function ground(moment: Moment): Color3
	return Grounds.colour(moment.event.surface, moment.hole.doc.course)
end

local function shake(moment: Moment, strength: number)
	if moment.own then
		Camera.shake(strength)
	end
end

local function cannonAt(moment: Moment): Pops.Marker?
	local props: any = moment.hole.built.props
	return Pops.find(props, moment.at, 2.5, isCannon)
end

local ANSWERS: { [string]: (Moment) -> () } = {
	Bounce = function(moment)
		local event, memory = moment.event, memoryOf(moment.id)
		local now = os.clock()
		if event.speed < 5 or now - memory.bouncedAt < BOUNCE_PAUSE then
			return
		end
		memory.bouncedAt = now
		local share = math.clamp(event.speed / 40, 0.35, 1) * moment.share
		local size = if event.speed > 55 then 1.6 elseif event.speed < 14 then 0.6 else 1
		Bursts.play("bounce", moment.at, event.normal, ground(moment), share, size)
		if event.speed > 42 or Surfaces.get(event.surface).name == "Metal" then
			Bursts.play("sparks", moment.at, event.normal, nil, share, 1)
		end
		if event.speed > 50 then
			shake(moment, math.min((event.speed - 40) / 160, 0.3))
		end
	end,

	Land = function(moment)
		local event = moment.event
		local name = Surfaces.get(event.surface).name
		if event.speed < 7 then
			return
		end
		local floor = moment.at + event.normal * 0.07
		local share = math.clamp(event.speed / 35, 0.4, 1) * moment.share
		if name == "Sand" or name == "Mud" then
			local effect = if name == "Sand" then "roll_sand" else "roll_mud"
			Bursts.play(effect, floor, event.normal, ground(moment), 1, 1.6)
		end
		Bursts.play("land", floor, event.normal, ground(moment), share, if event.speed > 38 then 1.6 else 1)
		if event.speed > 40 then
			shake(moment, 0.16)
		end
	end,

	Kick = function(moment)
		local event = moment.event
		local props: any = moment.hole.built.props
		local prop = Pops.find(props, moment.at, 0.9, springy) or Pops.find(props, moment.at, 0.35)
		local colour = moment.accent
		if prop then
			colour = Pops.colour(prop) or colour
			Pops.play(prop, if Bursts.calm then 0.08 else 0.2)
		end
		Bursts.play("kick", moment.at, event.normal, colour, moment.share, 1)
		shake(moment, 0.14)
	end,

	Boost = function(moment)
		local track = moment.hole.sim.tracks[moment.id]
		local ball = if track then track.ball else nil
		local way = if ball and ball.vel.Magnitude > 1 then -ball.vel.Unit else moment.event.normal
		Bursts.play("boost", moment.at, way + moment.event.normal * 0.12, moment.accent, moment.share, 1)
	end,

	Portal = function(moment)
		local front = portalFront(moment.hole, moment.event.pos, moment.event.normal)
		local prop = Pops.find(moment.hole.built.props :: any, moment.at, 2, isPortal)
		local colour = (if prop then Pops.colour(prop) else nil) or Color3.fromHex("B071FF")
		if prop then
			Pops.play(prop, if Bursts.calm then 0.04 else 0.09)
		end
		Bursts.play("portal", moment.at + front * 0.3, front, colour, moment.share, 1)
		Glow.flash(moment.at + front, colour, 14, 1.6, 0.45)
	end,

	CannonLoad = function(moment)
		-- Of the fuses at this cannon the highest: a lower one may sit inside the barrel.
		local fuse: CFrame? = nil
		for _, marker in moment.hole.built.effects do
			local place = marker.cframe.Position
			if marker.effect == "cannon_fuse" and (place - moment.at).Magnitude < 5 then
				if not fuse or place.Y > fuse.Position.Y then
					fuse = marker.cframe
				end
			end
		end
		local place = if fuse then fuse.Position else moment.at + UP
		Bursts.play("fuse", place, if fuse then fuse.UpVector else UP, nil, moment.share, 1)
		local cannon = cannonAt(moment)
		if cannon then
			Pops.play(cannon, if Bursts.calm then 0.02 else 0.05)
		end
	end,

	CannonFire = function(moment)
		local front = moment.event.normal
		Bursts.play("cannon", moment.at + front * 0.6, front, nil, moment.share, 1)
		Glow.flash(moment.at + front * 2, Color3.fromHex("FFBE6E"), 20, 3, 0.35)
		local cannon = cannonAt(moment)
		if cannon then
			local back = -front * Vector3.new(1, 0, 1) * 0.7
			Pops.play(cannon, if Bursts.calm then 0.04 else 0.1, if Bursts.calm then nil else back)
		end
		shake(moment, 0.34)
	end,

	Splash = function(moment)
		local place = moment.hole.origin + waterLevel(moment.hole, moment.event.pos)
		local size = if moment.event.speed > 45 then 1.6 else 1
		if Surfaces.get(moment.event.surface).name == "Lava" then
			Bursts.play("lava", place, UP, nil, moment.share, size)
		else
			Bursts.play("splash", place, UP, Theme.waterColor(moment.hole.course), moment.share, size)
		end
		shake(moment, 0.1)
	end,

	Out = function(moment)
		Bursts.play("poof", moment.at, UP, racerColour(moment.id), moment.share, 1)
	end,

	Respawn = function(moment)
		local floor = moment.at - UP * (PhysicsConfig.BALL_RADIUS - 0.08)
		Bursts.play("back", floor, UP, racerColour(moment.id), moment.share, 1)
	end,

	LipOut = function(moment)
		local cup = moment.hole.origin + moment.hole.data.cupPos
		Bursts.play("lip", cup + moment.event.normal * 0.12, moment.event.normal, nil, moment.share, 1)
	end,

	BallHit = function(moment)
		if moment.event.speed >= 5 then
			local size = if moment.event.speed > 35 then 1.6 else 1
			Bursts.play("hit", moment.at, moment.event.normal, nil, moment.share, size)
			if moment.event.speed > 45 then
				shake(moment, 0.15)
			end
		end
	end,

	BubblePop = function(moment)
		Bursts.play("bubble_pop", moment.at, UP, nil, moment.share, 1)
	end,

	Sink = function(moment)
		local hole, id = moment.hole, moment.id
		local normal = moment.event.normal
		local cup = moment.at + normal * 0.1
		Bursts.play("drop", cup, normal, racerColour(id), moment.share, 1)
		Glow.flash(cup + normal * 1.5, Color3.fromHex("FFE9B0"), 16, 1.6, 0.6)
		waving = if Bursts.calm then 0 else 1.6
		if id == Holes.PRACTICE then
			Bursts.play("confetti", cup, normal, nil, PRACTICE_CHEER, 0.6) -- a wink, not the feast that everybody sees
			return
		end
		task.spawn(noteFinish, id, cup, hole)
		task.wait(CHEER)
		local record = State.record(id)
		if Holes.current ~= hole or not record then
			return
		end
		local ace = record:GetAttribute("Strokes") == 1
		Effects.celebrate(record:GetAttribute("Celebration") :: any or "confetti", cup, {
			scale = if moment.own then 1 else 0.6,
			ace = ace,
		})
		if ace and moment.own then
			aceMoment(cup, hole)
		end
	end,
}

local function answer(id: number, event: BallSim.Event, hole: Holes.Hole)
	local act = ANSWERS[event.kind]
	if not act then
		return
	end
	local own = id == hole.sim.me
	local at = hole.origin + event.pos
	if own or not tooFar(at) then
		act({
			id = id,
			event = event,
			hole = hole,
			at = at,
			own = own,
			share = if own then 1 else OTHERS,
			accent = Color3.fromHex(hole.course.accent),
		})
	end
end

-- `power` 0 to 1. The dust flies away from where the ball goes.
local function putt(hole: Holes.Hole, ball: BallSim.Ball, place: Vector3, power: number, share: number)
	local normal = ball.groundNormal
	local floor = hole.origin + place - normal * (PhysicsConfig.BALL_RADIUS - 0.08)
	local colour = Grounds.colour(ball.groundSurface, hole.doc.course)
	local size = if power > 0.6 then 1.6 elseif power < 0.12 then 0.6 else 1
	Bursts.play("putt", floor, normal, colour, (0.4 + 0.6 * power) * share, size)
	if power > 0.72 then
		Bursts.play("smash", floor + normal * 0.4, normal, nil, share, 1)
	end
end

local function struck(power: number, hole: Holes.Hole)
	local track = if hole.sim.me then hole.sim.tracks[hole.sim.me] else nil
	if track and track.ball then
		memoryOf(hole.sim.me :: number).state = BallSim.MOVING
		putt(hole, track.ball, track.pos, power, 1)
		if power > 0.8 then
			Camera.shake((power - 0.7) * 0.6)
		end
	end
end

-- Every frame ----------------------------------------------------------------------------------------------------------------

-- Dust of a rolling ball, and the putts of the others: nobody tells us about those, but we see their balls start.
local function follow(hole: Holes.Hole, id: number, track: any, dt: number)
	local ball: BallSim.Ball? = track.ball
	if not ball then
		return
	end
	local memory = memoryOf(id)
	local speed = ball.vel.Magnitude
	if ball.state ~= memory.state then
		if memory.state == BallSim.REST and ball.state == BallSim.MOVING and speed > 5 then
			local power = speed / PhysicsConfig.SHOT_MAX_SPEED
			if not tooFar(hole.origin + track.pos) then
				putt(hole, ball, track.pos, power, OTHERS)
			end
		end
		memory.state = ball.state
		memory.rolled = 0
	end
	if ball.state ~= BallSim.MOVING or ball.airTicks > 2 or speed < 2 then
		return
	end
	local roll = Grounds.roll(ball.groundSurface)
	if not roll or speed < roll.from then
		return
	end
	memory.rolled += speed * dt
	if memory.rolled >= roll.every * (4 - Quality.level) then
		memory.rolled = 0
		local place = hole.origin + track.pos
		if not tooFar(place) then
			local normal = ball.groundNormal
			Bursts.play(
				roll.effect,
				place - normal * (PhysicsConfig.BALL_RADIUS - 0.1),
				normal - ball.vel / speed * 0.5,
				Grounds.colour(ball.groundSurface, hole.doc.course),
				1,
				1
			)
		end
	end
end

-- The flag cheers with whoever sank a ball: it swings around its foot, on top of its usual waving.
local function wave(hole: Holes.Hole, dt: number)
	local flag = hole.built.flag
	if waving <= 0 or not flag then
		return
	end
	waving = math.max(waving - dt, 0)
	local swing = math.sin(waving * 13) * 0.2 * math.min(waving, 1)
	local base = flag.WorldPivot
	local turn = base * CFrame.Angles(swing * 0.5, 0, swing) * base:Inverse()
	table.clear(flagParts)
	table.clear(flagFrames)
	for _, part in flag:GetChildren() do
		if part:IsA("BasePart") then
			table.insert(flagParts, part)
			table.insert(flagFrames, turn * part.CFrame)
		end
	end
	workspace:BulkMoveTo(flagParts, flagFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function updateRush(hole: Holes.Hole?)
	local id = if hole and Camera.mode == "Play" then hole.sim.me else nil
	local track = if hole and id then hole.sim.tracks[id] else nil
	local ball = if track then track.ball else nil
	if hole and track and ball and ball.state == BallSim.MOVING and not Bursts.calm then
		Rush.update(hole.origin + track.pos, ball.vel, if Device.vr then 0 else Quality.level / 3)
	else
		Rush.update(nil, Vector3.zero, 0)
	end
end

local function update(dt: number)
	checked += dt
	if checked > 0.5 then
		checked = 0
		Bursts.calm = GuiService.ReducedMotionEnabled or Settings.get("reduceMotion") == true
	end
	local hole, practice = Holes.current, Holes.practice
	if hole then
		for id, track in hole.sim.tracks do
			follow(hole, id, track, dt)
		end
		wave(hole, dt)
	end
	if practice then
		follow(practice, Holes.PRACTICE, practice.sim.tracks[Holes.PRACTICE], dt)
	end
	updateRush(practice or hole)
	Bursts.update()
	Celebrations.update(dt)
	Figures.flush()
	Pops.update(dt)
	Glow.update(dt)
	updateDim(dt)
end

local function clear()
	Bursts.clear()
	Celebrations.clear()
	Pops.clear()
	endAce()
	table.clear(memories)
	table.clear(finished)
	waving = 0
end

-- A ball that ran out of time or strokes falls asleep where it lies.
local SLEEPY: { [any]: boolean } = { TimeUp = true, Limit = true, Cut = true }

local function statusChanged(record: State.Record, attribute: string)
	local hole = Holes.current
	local status = record:GetAttribute("Status")
	if attribute ~= "Status" or not hole or not SLEEPY[status] then
		return
	end
	local id = State.idOf(record)
	local track = hole.sim.tracks[id]
	if track and track.ball and not tooFar(hole.origin + track.pos) then
		Bursts.play("sleepy", hole.origin + track.pos, UP, racerColour(id), 1, 1)
	end
end

function Effects.start()
	-- Waits until the game has arrived: which pictures there are should be known before the first emitter.
	Art.get().changed:connect(function(pictures: number)
		if pictures > 0 then
			Bursts.changePictures()
			Rush.changePictures()
		end
	end)
	Bursts.add(Recipes)
	Figures.start()
	Holes.happened:connect(answer)
	Holes.shot:connect(struck)
	Holes.closed:connect(clear)
	State.racerChanged:connect(statusChanged)
	State.racerRemoved:connect(function(record: State.Record)
		memories[State.idOf(record)] = nil
	end)
	Frame.on("Balls", update)
	for _, name in ALWAYS do
		Bursts.prepare(name)
		task.wait()
	end
end

return Effects
