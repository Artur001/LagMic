--!strict
--[[
	A ball to play with until the others are in. Whoever has finished the hole, or came too late for it, may putt it again and
	again, just for fun, until the hole ends for everybody. It lives on this device only: no message to the server, no
	strokes, coins or stamps, and nobody else sees it.

	Holes runs it (`Holes.practice`), and because aim, camera, effects and sounds follow `Holes.played()` they work as
	always. This file decides when there is one: it is offered a moment after the own ball is in, never starts by
	itself, and is gone as soon as the hole ends or the player looks elsewhere.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BallSim = require(ReplicatedStorage.Shared.Physics.BallSim)
local Camera = require(script.Parent.Camera)
local Config = require(ReplicatedStorage.Shared.Config)
local Frame = require(script.Parent.Parent.Frame)
local Holes = require(script.Parent.Holes)
local PhysicsConfig = require(ReplicatedStorage.Shared.Physics.PhysicsConfig)
local RollSound = require(script.Parent.Parent.Practice.RollSound)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)

local Practice = {
	active = false,
	offered = false, -- Practice.begin() works now, and a button says so
	changed = Signal.new(), -- one of the two is different
}

local PATIENCE = 2 -- seconds that belong to the own ball in the cup
local TOLD = 5 -- seconds in which somebody who came too late can read when they start
local AGAIN = 1.1 -- seconds between the drop and the next ball on the tee
local SLOWLY = 0.2

local DONE: { [string]: boolean } = { Holed = true, Limit = true, Waiting = true }

local freeSince = 0 -- when there was nothing left to do for the player
local sunkAt: number? = nil
local wait = 0

local function teeSpot(hole: Holes.Hole): Vector3
	return hole.data.tee + Vector3.new(0, PhysicsConfig.BALL_RADIUS + 0.01, 0)
end

-- How many people the hole still waits for, and one of them. It never waits for robots.
function Practice.waitingFor(): (number, State.Record?)
	local count, last = 0, nil :: State.Record?
	for _, record in State.records() do
		if
			record:GetAttribute("Status") == "Playing"
			and not record:GetAttribute("Bot")
			and record ~= State.me()
		then
			count, last = count + 1, record
		end
	end
	return count, last
end

local function possible(): boolean
	return not Practice.active
		and Holes.current ~= nil
		and State.get("Phase") == "Play"
		and DONE[State.mine("Status") or ""] == true
		and (Camera.mode == "Watch" or Camera.mode == "Free")
		and os.clock() - freeSince >= (if State.mine("Status") == "Waiting" then TOLD else PATIENCE)
		and Practice.waitingFor() > 0
end

local function offer(offered: boolean)
	if offered ~= Practice.offered then
		Practice.offered = offered
		Practice.changed:fire()
	end
end

function Practice.begin()
	local hole = Holes.current
	if not hole or not possible() then
		return
	end
	Holes.practise(teeSpot(hole), if State.mine("Help") == "big" then Config.BIG_HELP_PULL else 0)
	Practice.active, Practice.offered, sunkAt = true, false, nil
	Camera.home(true)
	Sounds.play("respawn")
	Practice.changed:fire()
end

function Practice.stop()
	if not Practice.active then
		return
	end
	Practice.active, sunkAt = false, nil
	Holes.practise(nil)
	RollSound.stop()
	if Camera.mode == "Play" then
		Camera.home()
	end
	Practice.changed:fire()
end

-- Back to where it was hit from, like the real one.
function Practice.putBack()
	local hole = Holes.practice
	local ball = if hole then hole.sim.sim.entries[Holes.PRACTICE].ball else nil
	if ball and ball.state ~= BallSim.SUNK then
		Holes.practise(ball.lastRest)
	end
end

local function update(dt: number)
	wait -= dt
	if wait <= 0 then
		wait = SLOWLY
		offer(possible())
	end
	local hole = Holes.practice
	if not hole then
		return
	end
	local track = hole.sim.tracks[Holes.PRACTICE]
	if track.ball then
		RollSound.update(track.ball, hole.origin + track.pos, dt)
	end
	if sunkAt and os.clock() - sunkAt >= AGAIN then
		sunkAt = nil
		Holes.practise(teeSpot(hole))
		Camera.home(true)
	end
end

function Practice.start()
	freeSince = os.clock()
	Holes.opened:connect(function()
		freeSince = os.clock()
	end)
	Holes.closed:connect(Practice.stop)
	State.watch("Phase", function(phase)
		if phase ~= "Play" then
			offer(false)
			Practice.stop()
		end
	end)
	State.racerChanged:connect(function(record: State.Record, attribute: string)
		if attribute == "Status" and record == State.me() then
			freeSince = os.clock()
			if record:GetAttribute("Status") == "Playing" then
				offer(false)
				Practice.stop() -- the real ball is always more important
			end
		end
	end)
	Camera.changed:connect(function(mode: Camera.Mode)
		if mode ~= "Play" then
			Practice.stop()
		end
	end)
	Holes.happened:connect(function(id: number, event: BallSim.Event)
		if id == Holes.PRACTICE and event.kind == "Sink" then
			sunkAt = os.clock()
			Sounds.play("clap_small", { volume = 0.35 })
		end
	end)
	Frame.on("Input", update) -- before the balls move, so that a ball that is put down is there in the same picture
end

return Practice
