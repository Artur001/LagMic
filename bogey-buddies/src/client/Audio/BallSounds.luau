--!strict
--[[
	What balls sound like: hits, bounces, gadgets, water and the cup. Everything is heard at the moment it is seen. The
	own ball is always near and clear, the others are quieter and further away.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local BallSim = require(Shared.Physics.BallSim)
local Holes = require(script.Parent.Parent.Controllers.Holes)
local HoleSim = require(Shared.Netcode.HoleSim)
local Surfaces = require(Shared.Physics.Surfaces)
local Voices = require(script.Parent.Voices)

local BallSounds = {}

local OTHERS = 0.55 -- volume of the balls of other players
local OWN_NEAR = 40 -- the own ball may fly far ahead of the camera and is still clear

-- What a surface sounds like when a ball hits it: as a wall, and from above.
local HIT: { [string]: { string } } = {
	Turf = { "bounce_soft", "land_turf" },
	Wall = { "bounce_wood", "bounce_wood" },
	Wood = { "bounce_wood", "bounce_wood" },
	Stone = { "bounce_stone", "bounce_stone" },
	Metal = { "bounce_metal", "bounce_metal" },
	Sand = { "bounce_soft", "land_sand" },
	Rough = { "bounce_soft", "land_turf" },
	Mud = { "bounce_soft", "goo" },
	Ice = { "bounce_ice", "bounce_ice" },
	Bumper = { "bounce_wood", "bounce_wood" },
	Trampoline = { "bounce_soft", "bounce_soft" },
	Boost = { "bounce_metal", "bounce_metal" },
	Conveyor = { "bounce_metal", "land_turf" },
}
local HARD_HIT = 42 -- studs/s, as loud as it gets
local QUIET_HIT = 0.05 -- share of that volume that is not worth playing

local options: Voices.Options = {} -- used again for every sound of a ball

local function play(name: string, at: Vector3, own: boolean, volume: number?, pitch: number?)
	options.at = at
	options.volume = (volume or 1) * (if own then 1 else OTHERS)
	options.pitch = pitch or 1
	options.near = if own then OWN_NEAR else nil
	Voices.play(name, options)
end

-- A hit with a club. power 0 to 1.
local function putt(at: Vector3, own: boolean, power: number)
	local name = if power < 0.28 then "putt_soft" elseif power < 0.7 then "putt_mid" else "putt_hard"
	play(name, at, own, 0.6 + 0.4 * power, 0.97 + 0.08 * power)
end

local function hit(name: string, at: Vector3, own: boolean, speed: number)
	local strength = math.clamp(speed / HARD_HIT, 0, 1)
	local volume = strength ^ 0.75
	if volume > QUIET_HIT then
		play(name, at, own, volume, 0.95 + 0.1 * strength)
	end
end

type Handler = (event: BallSim.Event, at: Vector3, own: boolean, id: number) -> ()

local lastPortal: { [number]: number } = {} -- by ball: the tick it went into one

local function impact(event: BallSim.Event, at: Vector3, own: boolean)
	local names = HIT[Surfaces.get(event.surface).name] or HIT.Turf
	hit(names[if event.kind == "Land" then 2 else 1], at, own, event.speed)
end

local handlers: { [string]: Handler } = {
	Bounce = impact,
	Land = impact,
	Kick = function(event, at, own)
		play(if Surfaces.get(event.surface).name == "Trampoline" then "trampoline" else "boing", at, own)
	end,
	Boost = function(_, at, own)
		play("boost", at, own)
	end,
	Portal = function(event, at, own, id)
		-- Told twice: where the ball goes in, and at once where it comes out.
		if lastPortal[id] == event.tick then
			lastPortal[id] = nil
			task.delay(0.1, function()
				play("portal_out", at, own)
			end)
		else
			lastPortal[id] = event.tick
			play("portal_in", at, own)
		end
	end,
	CannonLoad = function(_, at, own)
		play("cannon_load", at, own)
		play("cannon_fuse", at, own)
	end,
	CannonFire = function(_, at, own)
		play("cannon_fire", at, own)
	end,
	Splash = function(event, at, own)
		if Surfaces.get(event.surface).name == "Lava" then
			play("sizzle", at, own)
		else
			play("splash", at, own, 0.6 + 0.4 * math.clamp(event.speed / HARD_HIT, 0, 1))
			if own then
				play("bubbles", at, own)
			end
		end
	end,
	Out = function(_, at, own)
		if own then
			play("fall_out", at, own)
		end
	end,
	Respawn = function(_, at, own)
		if own then
			play("respawn", at, own)
		end
	end,
	LipOut = function(_, at, own)
		play("lip_out", at, own)
	end,
	Sink = function(_, at, own)
		play("cup_drop", at, own)
		task.delay(0.16, function()
			play("cup_ding", at, own, if own then 0.8 else 0.5)
		end)
	end,
	BallHit = function(event, at, own)
		hit("ball_ball", at, own, event.speed * 1.2)
	end,
	BubblePop = function(_, at, own)
		play("bubble_pop", at, own)
		play("splash", at, own, 0.4, 1.2)
	end,
}

local function happened(id: number, event: BallSim.Event, hole: Holes.Hole?)
	local handler = handlers[event.kind]
	if handler and hole then
		handler(event, hole.origin + event.pos, id == hole.sim.me, id)
	end
end

-- Shots of the others are not events: they are found in the list of what was done to each ball.
local heardSeq: { [number]: number } = {} -- by ball: number of the last operation we know

local function newestSeq(entry: HoleSim.Entry): number
	local seq = entry.oldSeq
	for _, op in entry.ops do
		seq = math.max(seq, op.seq)
	end
	return seq
end

local function listenToOthers(hole: Holes.Hole)
	for id, track in hole.sim.tracks do
		local entry = hole.sim.sim.entries[id]
		if entry and id ~= hole.sim.me then
			local heard = heardSeq[id]
			if not heard then
				heardSeq[id] = newestSeq(entry)
				continue
			end
			for _, op in entry.ops do
				if op.seq > heard and op.tick < track.shown then
					heard = op.seq
					heardSeq[id] = heard
					if op.kind == "Shot" then
						putt(hole.origin + op.pos, false, op.power / 65535)
					end
				end
			end
		end
	end
end

function BallSounds.update()
	local hole = Holes.current
	if hole then
		listenToOthers(hole)
	end
end

function BallSounds.start()
	Holes.shot:connect(function(power: number, hole: Holes.Hole)
		local me = hole.sim.me
		local track = if me then hole.sim.tracks[me] else nil
		putt(hole.origin + (if track then track.pos else hole.data.tee), true, power)
	end)
	Holes.happened:connect(happened)
	Holes.closed:connect(function()
		table.clear(heardSeq)
		table.clear(lastPortal)
	end)
end

return BallSounds
