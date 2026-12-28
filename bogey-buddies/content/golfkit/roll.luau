--!strict
--[[
	Rolls balls over a finished hole for check.py, with the physics of the game.

		rosim content/golfkit/roll.luau <hole.json> <starts.json>

	starts.json is a list of {x, y, z, direction x, direction z, power}. Prints one JSON list per roll: the way of the
	centre of the ball as x, y, z, x, y, z ..., a point every tenth of a second. A roll ends when the ball rests, is
	holed or is lost.
]]

local Modules = host.compile(host.readFile("sim/lib/modules.luau"), "=modules")()
local load = Modules.mount("src/shared", "Shared")
local BallSim = load("Physics/BallSim")
local HoleData = load("Physics/HoleData")
local World = load("Physics/World")
local Vector3 = Modules.Vector3

local EVERY = 12 -- ticks between two points
local LONGEST = 120 * 12

local world = World.new(HoleData.parse(host.jsonDecode(host.readFile(host.args[1]))))
for _, start in host.jsonDecode(host.readFile(host.args[2])) do
	local ball = BallSim.newBall(Vector3.new(start[1], start[2] + 0.5, start[3]))
	BallSim.strike(ball, Vector3.new(start[4], 0, start[5]), start[6])
	local way = {}
	for tick = 1, LONGEST do
		BallSim.step(world, ball, tick)
		if tick % EVERY == 0 or ball.state ~= BallSim.MOVING then
			local pos = ball.pos
			table.insert(way, math.round(pos.X * 100) / 100)
			table.insert(way, math.round(pos.Y * 100) / 100)
			table.insert(way, math.round(pos.Z * 100) / 100)
		end
		if ball.state ~= BallSim.MOVING then
			break
		end
	end
	host.write(host.jsonEncode(way) .. "\n")
end
