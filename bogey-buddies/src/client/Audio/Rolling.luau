--!strict
--[[
	The sound of rolling: the own ball and the nearest others each have a loop that follows their speed and the floor
	below them. In the air it is silent.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local BallSim = require(Shared.Physics.BallSim)
local Holes = require(script.Parent.Parent.Controllers.Holes)
local Loops = require(script.Parent.Loops)
local Surfaces = require(Shared.Physics.Surfaces)

-- One seat for the own ball, the others for whoever rolls nearest.
type Seat = {
	ball: number?,
	loop: Loops.Loop?,
	name: string,
	strange: number, -- seconds on another floor than the loop is for
}

local Rolling = {
	seats = 4, -- with fewer on weak devices
}

local LOOP_OF: { [string]: string } = {
	Turf = "roll_turf",
	Trampoline = "roll_turf",
	Wall = "roll_wood",
	Wood = "roll_wood",
	Bumper = "roll_wood",
	Stone = "roll_stone",
	Metal = "roll_metal",
	Boost = "roll_metal",
	Conveyor = "roll_metal",
	Ice = "roll_ice",
	Sand = "roll_sand",
	Rough = "roll_sand",
	Mud = "roll_sand",
	OutOfBounds = "roll_sand",
}
local SLOW, FAST = 1.2, 55 -- studs/s: not heard any more, as loud as it gets
local AIR_TICKS = 5 -- small hops do not interrupt the sound
local OWN, OTHER = 1.5, 0.65 -- the loops are made quiet
local RANGE = 90 -- studs from the camera
local SETTLE = 0.05 -- a seam between two floors is no reason to change the sound

local seats: { Seat } = {}
local nearest: { number } = {} -- balls to be heard, by seat, 0 = nobody
local distances: { number } = {}

for index = 1, 4 do
	seats[index] = { ball = nil, loop = nil, name = "", strange = 0 }
end

local function rollingSpeed(ball: BallSim.Ball?): number
	if not ball or ball.state ~= BallSim.MOVING or ball.airTicks > AIR_TICKS then
		return 0
	end
	return vector.magnitude(ball.vel)
end

-- Who gets a seat: the own ball always sits in the first one.
local function choose(hole: Holes.Hole)
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position - hole.origin else Vector3.zero
	for index = 1, Rolling.seats do
		nearest[index], distances[index] = 0, RANGE
	end
	for id, track in hole.sim.tracks do
		local ball = track.ball
		if id == hole.sim.me then
			nearest[1] = id
		elseif ball and ball.state == BallSim.MOVING then
			local distance = vector.magnitude(track.pos - eye)
			for index = 2, Rolling.seats do
				if distance < distances[index] then
					table.insert(nearest, index, id)
					table.insert(distances, index, distance)
					nearest[Rolling.seats + 1], distances[Rolling.seats + 1] = nil, nil
					break
				end
			end
		end
	end
end

local function empty(seat: Seat)
	if seat.loop then
		seat.loop:stop()
	end
	seat.loop, seat.ball, seat.name, seat.strange = nil, nil, "", 0
end

local function follow(seat: Seat, hole: Holes.Hole, own: boolean, dt: number)
	local track = if seat.ball then hole.sim.tracks[seat.ball] else nil
	if not track then
		empty(seat)
		return
	end
	local speed = rollingSpeed(track.ball)
	local at = hole.origin + track.pos
	if speed > SLOW and track.ball then
		local name = LOOP_OF[Surfaces.get(track.ball.groundSurface).name] or "roll_turf"
		seat.strange = if name == seat.name then 0 else seat.strange + dt
		if not seat.loop or seat.strange > SETTLE then
			if seat.loop then
				seat.loop:stop()
			end
			seat.name, seat.strange = name, 0
			seat.loop = Loops.start(name, { at = at, volume = 0, near = if own then 40 else 12, fade = 0.1 })
		end
	end
	local loop = seat.loop
	if loop then
		local strength = math.clamp((speed - SLOW) / FAST, 0, 1)
		loop:set((if own then OWN else OTHER) * strength ^ 0.7, 0.72 + 0.75 * strength)
		loop:move(at)
	end
end

function Rolling.clear()
	for _, seat in seats do
		empty(seat)
	end
end

function Rolling.update(dt: number)
	local hole = Holes.current
	if not hole then
		return
	end
	choose(hole)
	for index = 2, #seats do
		local seat = seats[index]
		if seat.ball and (index > Rolling.seats or not table.find(nearest, seat.ball, 2)) then
			empty(seat)
		end
	end
	if nearest[1] ~= 0 and seats[1].ball ~= nearest[1] then
		empty(seats[1])
		seats[1].ball = nearest[1]
	end
	for index = 2, Rolling.seats do
		local id = nearest[index]
		if id ~= 0 then
			local seated, vacant: Seat? = false, nil
			for number = 2, Rolling.seats do
				local seat = seats[number]
				seated = seated or seat.ball == id
				vacant = vacant or (if seat.ball == nil then seat else nil)
			end
			if not seated and vacant then
				vacant.ball = id
			end
		end
	end
	for index = 1, Rolling.seats do
		follow(seats[index], hole, index == 1, dt)
	end
end

return Rolling
