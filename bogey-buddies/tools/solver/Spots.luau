--[[
	Every place where a ball has come to rest, and which shots lead from one to the other.

	A spot is one cell of a 1 stud grid. It keeps the first ball that stopped there; all shots from the spot are played
	from exactly that ball. When enough shots are known, countStrokes() works out backwards from the cup how many good
	shots every spot needs.
]]

local BallSim = shared("Physics/BallSim")
local Flight = require(script.Parent.Flight)

local Spots = {}

function Spots.new()
	return { list = {}, byCell = {} }
end

-- The spot of a ball at rest. `tick`: a moment at which it lies there. Second result: true when it is a new one.
function Spots.add(spots, ball, tick)
	local pos = ball.pos
	local cell = ((pos.X // 1 + 512) * 1024 + pos.Z // 1 + 512) * 1024 + pos.Y // 1 + 512
	local spot = spots.byCell[cell]
	if spot then
		spot.visits += 1
		return spot, false
	end
	spot = {
		ball = table.clone(ball),
		tick = tick,
		visits = 1,
		riding = ball.state == BallSim.MOVING, -- it lies on a moving obstacle
		exits = {}, -- { heading, power, to = spot, or nil for the cup }
		strokes = math.huge,
	}
	spots.byCell[cell] = spot
	table.insert(spots.list, spot)
	return spot, true
end

-- Remembers where a shot from a spot has led. Returns the spot where it came to rest, if it did.
function Spots.link(spots, from, flight)
	if flight.outcome == Flight.LOST then
		return nil, false
	end
	local to, isNew = nil, false
	if flight.outcome == Flight.RESTED then
		to, isNew = Spots.add(spots, flight.ball, flight.tick + flight.ticks)
	end
	if to ~= from then
		table.insert(from.exits, { heading = flight.heading, power = flight.power, to = to })
	end
	return to, isNew
end

-- Good shots needed from every spot to the cup, as far as the known shots tell.
function Spots.countStrokes(spots)
	local into = {} -- spot -> spots with a shot that leads there
	local wave = {}
	for _, spot in spots.list do
		spot.strokes = math.huge
	end
	for _, spot in spots.list do
		for _, exit in spot.exits do
			if not exit.to then
				if spot.strokes > 1 then
					spot.strokes = 1
					table.insert(wave, spot)
				end
			else
				local list = into[exit.to]
				if not list then
					list = {}
					into[exit.to] = list
				end
				table.insert(list, spot)
			end
		end
	end
	local strokes = 1
	while #wave > 0 do
		strokes += 1
		local nextWave = {}
		for _, spot in wave do
			for _, before in into[spot] or {} do
				if before.strokes > strokes then
					before.strokes = strokes
					table.insert(nextWave, before)
				end
			end
		end
		wave = nextWave
	end
end

return Spots
