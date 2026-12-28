--!strict
--[[
	The sound of the practice ball rolling. The balls of the hole have theirs in Audio/Rolling, which only knows the balls
	that everybody has.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local BallSim = require(Shared.Physics.BallSim)
local Sounds = require(script.Parent.Parent.Controllers.Sounds)
local Surfaces = require(Shared.Physics.Surfaces)

local RollSound = {}

-- Everything else sounds like turf.
local LOOP_OF: { [string]: string } = {
	Wall = "roll_wood",
	Wood = "roll_wood",
	Stone = "roll_stone",
	Metal = "roll_metal",
	Boost = "roll_metal",
	Conveyor = "roll_metal",
	Ice = "roll_ice",
	Sand = "roll_sand",
	Rough = "roll_sand",
	Mud = "roll_sand",
}
local SLOW, FAST = 1.2, 55 -- studs/s: not heard any more, as loud as it gets
local AIR_TICKS = 5 -- small hops do not interrupt the sound
local SETTLE = 0.05 -- a seam between two floors is no reason to change the sound

local loop: any = nil
local name = ""
local strange = 0 -- seconds on another floor than the loop is for

function RollSound.stop()
	if loop then
		loop:stop()
	end
	loop, name, strange = nil, "", 0
end

-- Every frame, with the place of the ball in the world.
function RollSound.update(ball: BallSim.Ball, at: Vector3, dt: number)
	local rolls = ball.state == BallSim.MOVING and ball.airTicks <= AIR_TICKS
	local speed = if rolls then vector.magnitude(ball.vel) else 0
	if speed > SLOW then
		local wanted = LOOP_OF[Surfaces.get(ball.groundSurface).name] or "roll_turf"
		strange = if wanted == name then 0 else strange + dt
		if not loop or strange > SETTLE then
			RollSound.stop()
			name = wanted
			loop = Sounds.loop(name, { at = at, volume = 0, near = 40, fade = 0.1 } :: any)
		end
	end
	if loop then
		local strength = math.clamp((speed - SLOW) / FAST, 0, 1)
		loop:set(1.5 * strength ^ 0.7, 0.72 + 0.75 * strength)
		loop:move(at)
	end
end

return RollSound
