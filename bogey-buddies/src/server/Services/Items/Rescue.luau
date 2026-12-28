--!strict
--[[
	Where a bubble carries a ball that was about to be lost. The physics only lets it bounce straight on, so that a ball
	beside the lane would be lost a moment later. Here it first goes straight up, and once it is higher than the rails it
	flies over to the nearest safe place of the way to the cup.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Balls = require(script.Parent.Parent.Balls)
local BallSim = require(Shared.Physics.BallSim)
local HoleSim = require(Shared.Netcode.HoleSim)
local PhysicsConfig = require(Shared.Physics.PhysicsConfig)
local Racers = require(script.Parent.Parent.Racers)
local Spots = require(script.Parent.Spots)

type Point = { number }

local RATE = PhysicsConfig.TICK_RATE
local FLAT = Vector3.new(1, 0, 1)
-- Studs above the landing place: where it turns towards the lane, and how high it goes.
local TURN, TOP = 2.2, 5
-- Trying out a place takes a little time, so only the closest ones.
local TRIES = 8
local SAFE_TICKS = 250

local Rescue = {}

local flights: { [Racers.Racer]: Vector3 } = {} -- where they will land

local function landing(hole: Balls.Hole, path: { Point }, pos: Vector3): Vector3?
	local points: { Vector3 } = {}
	for index, point in path do
		points[index] = Vector3.new(point[1], point[2], point[3])
	end
	table.sort(points, function(a: Vector3, b: Vector3)
		return (a - pos).Magnitude < (b - pos).Magnitude
	end)
	for index = 1, math.min(#points, TRIES) do
		local floor = Spots.floorAt(hole.world, points[index])
		if floor then
			return floor
		end
	end
	return nil
end

local function push(racer: Racers.Racer, change: Vector3)
	Balls.act(racer, "Push", { yaw = HoleSim.packYaw(change), power = change.Magnitude })
end

function Rescue.start(racer: Racers.Racer, ball: BallSim.Ball, path: { Point })
	local hole = Balls.hole
	local target = if hole and ball.state == BallSim.MOVING then landing(hole, path, ball.pos) else nil
	if not hole or not target then
		return
	end
	flights[racer] = target
	local up = math.max(ball.vel.Y, 0)
	local needed = math.sqrt(2 * hole.world.gravity * math.max(target.Y + TOP - ball.pos.Y, 1))
	Balls.act(racer, "Set", { field = "immune", value = SAFE_TICKS })
	if needed > up then
		Balls.act(racer, "Hop", { power = needed - up })
	end
	push(racer, -ball.vel * FLAT)
end

-- Call it after every step of the simulation.
function Rescue.step()
	local hole = Balls.hole
	for racer, target in flights do
		local ball = Balls.of(racer)
		if not hole or not ball or ball.state ~= BallSim.MOVING then
			flights[racer] = nil
		elseif ball.pos.Y >= target.Y + TURN or ball.vel.Y < 0 then
			flights[racer] = nil
			local gravity, up = hole.world.gravity, ball.vel.Y
			local drop = math.max(ball.pos.Y - ball.radius - target.Y, 0)
			local seconds = (up + math.sqrt(up * up + 2 * gravity * drop)) / gravity
			-- Protected until it has landed, but not on its way after that.
			Balls.act(racer, "Set", { field = "immune", value = math.ceil(seconds * RATE) })
			push(racer, (target - ball.pos) * FLAT / math.max(seconds, 0.2) - ball.vel * FLAT)
		end
	end
end

function Rescue.clear()
	table.clear(flights)
end

return Rescue
