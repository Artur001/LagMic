--!nonstrict
--[[
	Finds shots for the film: plays a hole without the game around it, at the moment of the clock at which the shot will be hit.
	Holes still change now and then, so a scene only says roughly how a shot goes and what has to become of it.
]]

local function load(path: string): any
	return assert(host.compile(host.readFile(path), `={path}`))()
end

local Modules = load("sim/lib/modules.luau")
local shared = Modules.mount("src/shared", "Shared")
local BallSim = shared("Physics/BallSim")
local HoleData = shared("Physics/HoleData")
local PhysicsConfig = shared("Physics/PhysicsConfig")
local World = shared("Physics/World")
local Vector3 = load("sim/lib/vector3.luau")

local RATE = PhysicsConfig.TICK_RATE
local LONGEST = 14 * RATE
-- What is tried around a line that does not work any more: degrees and shares of the power.
local TURNS = { 0, 0.3, -0.3, 0.7, -0.7, 1.2, -1.2, 2, -2, 3, -3 }
local FORCES = { 0, 0.008, -0.008, 0.02, -0.02, 0.035, -0.035, 0.05, -0.05 }

local Flight = {}
Flight.__index = Flight

function Flight.new(holeId: string): any
	local data = HoleData.parse(host.jsonDecode(host.readFile(`assets/holes/{holeId}.json`)))
	return setmetatable({ data = data, world = World.new(data) }, Flight)
end

function Flight.direction(heading: number): any
	local angle = math.rad(heading)
	return Vector3.new(math.sin(angle), 0, -math.cos(angle))
end

-- One shot from `from` (default: the tee). Returns how it ends ("sunk", "lost", "rests"), after how many seconds, and what happened.
function Flight:play(heading: number, power: number, tick: number, from: any?): (string, number, { any }, any)
	local ball = BallSim.newBall(from or self.data.tee + Vector3.new(0, PhysicsConfig.BALL_RADIUS, 0))
	local all, events = {}, {}
	BallSim.strike(ball, Flight.direction(heading), power)
	for step = 1, LONGEST do
		BallSim.step(self.world, ball, tick + step - 1, events)
		for _, event in events do
			table.insert(all, { at = step / RATE, kind = event.kind, pos = ball.pos })
		end
		table.clear(events)
		if ball.state == BallSim.SUNK then
			return "sunk", step / RATE, all, ball
		elseif ball.state == BallSim.HAZARD then
			return "lost", step / RATE, all, ball
		elseif ball.ready then
			return "rests", step / RATE, all, ball
		end
	end
	return "rests", LONGEST / RATE, all, ball
end

-- The shot nearest to this one that ends as wanted, if it is hit at `tick`: heading, power, seconds, events; or nil.
-- `wanted` is "sunk", "lost", "rests" or a function that gets what play() returns.
function Flight:find(
	heading: number,
	power: number,
	tick: number,
	wanted: any,
	from: any?
): (number?, number?, number?, { any }?)
	for _, force in FORCES do
		for _, turn in TURNS do
			local tried = math.clamp(power * (1 + force), 0.02, 1)
			local ending, seconds, events, ball = self:play(heading + turn, tried, tick, from)
			local fits = if type(wanted) == "function"
				then wanted(ending, seconds, events, ball)
				else ending == wanted
			if fits then
				return heading + turn, tried, seconds, events
			end
		end
	end
	return nil
end

return Flight
