--[[
	A hole file, loaded and ready to be played by the solver.
]]

local BallSim = shared("Physics/BallSim")
local Caddie = shared("Bot/Caddie")
local FineGrid = require(script.Parent.FineGrid)
local HoleData = shared("Physics/HoleData")
local PhysicsConfig = shared("Physics/PhysicsConfig")
local World = shared("Physics/World")

-- Simulated players whose balls lie this close together (studs) share what they have worked out.
local SPOT = 1

local Hole = {}

-- `file` is the table a hole file holds. What an earlier run wrote into it must not influence this one.
function Hole.new(file)
	local clean = table.clone(file)
	clean.solver = nil
	local data = HoleData.parse(clean)
	local world = World.new(data)
	local caddie = Caddie.new(world, clean, SPOT)
	FineGrid.add(world)
	FineGrid.add(caddie.still)
	return {
		file = clean,
		id = file.id or "hole",
		name = file.name or "",
		par = file.par,
		data = data,
		world = world,
		still = caddie.still, -- the same hole without its moving obstacles
		caddie = caddie,
		route = caddie.route,
		tee = BallSim.newBall(data.tee + Vector3.new(0, PhysicsConfig.BALL_RADIUS, 0)),
		moving = #world.movers > 0,
		look = Caddie.heading(Vector3.zero, data.teeLook),
	}
end

return Hole
