--!native
--[[
	The bold line of a hole: how few strokes the game asks for as something to master.

	One stroke is only asked for when a person who has been shown the line has a real chance: aim, power and moment are a
	little off every time, but the shot may wait for whatever moment of the obstacles suits it best. The solver knows
	several ways to ace most holes; the fairest one wins, turned to the middle of what it forgives.
]]

local BallSim = shared("Physics/BallSim")
local Caddie = shared("Bot/Caddie")
local Dice = require(script.Parent.Dice)
local PhysicsConfig = shared("Physics/PhysicsConfig")
local Search = require(script.Parent.Search)

local RATE = PhysicsConfig.TICK_RATE

-- How far off somebody is who knows the line (one standard deviation): degrees, share of the power, seconds.
local AIM, FORCE, TIMING = 1, 0.04, 0.15
-- Below this chance nobody calls it a goal any more.
local FAIR = 0.25
-- Seconds from one tried moment to the next, and how many of the best ones are looked at closely.
local MOMENT, BEST_MOMENTS = 0.2, 3
-- Shots for a first look, for a comparison, and for the number that is written down.
local GLANCE, LOOK, COUNT = 16, 120, 600
-- Steps towards the middle of the line: { degrees, share of the power }.
local STEPS = { { 0.5, 0 }, { -0.5, 0 }, { 0, 0.02 }, { 0, -0.02 }, { 0.5, 0.02 }, { -0.5, -0.02 } }
local MOST_STEPS = 6
-- Lines this close together (degrees, power) have the same middle.
local SAME_HEADING, SAME_POWER = 1, 0.02
local LIMIT = 3 * PhysicsConfig.MAX_SHOT_TICKS

local Bold = {}

local function bell(random)
	return math.sqrt(-2 * math.log(math.max(random(), 1e-9))) * math.cos(2 * math.pi * random())
end

local function sinks(hole, heading, power, tick)
	local ball, last = table.clone(hole.tee), tick + LIMIT
	BallSim.strike(ball, Caddie.direction(math.rad(heading)), math.clamp(power, 0.01, 1))
	repeat
		BallSim.step(hole.world, ball, tick)
		tick += 1
	until ball.ready or ball.state == BallSim.HAZARD or ball.state == BallSim.SUNK or tick > last
	return ball.state == BallSim.SUNK
end

--[[
	The share of shots that drop when a person goes for a line { heading, power } at this moment. The same seed makes the
	same mistakes, so that two lines can be compared with few shots.
]]
function Bold.chance(hole, line, tick, shots, seed)
	local random, sunk = Dice.new(seed), 0
	for _ = 1, shots do
		local heading = line[1] + bell(random) * AIM
		local power = line[2] * (1 + bell(random) * FORCE)
		local at = tick + math.round(bell(random) * TIMING * RATE)
		sunk += if sinks(hole, heading, power, math.max(at, 0)) then 1 else 0
	end
	return sunk / shots
end

-- The moment at which a line works best, and its chance then.
local function bestMoment(hole, line)
	if not hole.moving then
		return 0, Bold.chance(hole, line, 0, LOOK, 1)
	end
	local moments = {}
	for tick = 0, Search.span(hole), math.round(MOMENT * RATE) do
		table.insert(moments, { tick = tick, chance = Bold.chance(hole, line, tick, GLANCE, 1) })
	end
	table.sort(moments, function(a, b)
		return if a.chance ~= b.chance then a.chance > b.chance else a.tick < b.tick
	end)
	local tick, chance = 0, -1
	for i = 1, math.min(BEST_MOMENTS, #moments) do
		local closer = Bold.chance(hole, line, moments[i].tick, LOOK, 2)
		if closer > chance then
			tick, chance = moments[i].tick, closer
		end
	end
	return tick, chance
end

-- Turns a line to where it forgives most. It must still drop when it is hit exactly.
local function centre(hole, line, tick, chance)
	for _ = 1, MOST_STEPS do
		local better = nil
		for _, step in STEPS do
			local tried = { (line[1] + step[1]) % 360, math.min(line[2] * (1 + step[2]), 1) }
			if sinks(hole, tried[1], tried[2], tick) then
				local worth = Bold.chance(hole, tried, tick, LOOK, 2)
				if worth > chance then
					better, chance = tried, worth
				end
			end
		end
		if not better then
			break
		end
		line = better
	end
	return line
end

local function isNew(lines, index)
	for i = 1, index - 1 do
		local turn = math.abs((lines[i][1] - lines[index][1] + 180) % 360 - 180)
		if turn <= SAME_HEADING and math.abs(lines[i][2] - lines[index][2]) <= SAME_POWER then
			return false
		end
	end
	return true
end

--[[
	`lines` are the known aces { heading in degrees, power }, none when the hole has no ace; `best` is the fewest strokes
	it takes. Returns { strokes, heading, power, chance }, without a line only { strokes }.
]]
function Bold.find(hole, lines, best)
	local fairest = nil
	for index, line in lines do
		if not isNew(lines, index) then
			continue
		end
		local tick, chance = bestMoment(hole, line)
		if chance > 0 then
			local middle = centre(hole, line, tick, chance)
			-- Rounded like in the file, so that the chance is the one of the line that people see.
			local heading, power = math.round(middle[1] * 10) / 10, math.round(middle[2] * 1000) / 1000
			local real = Bold.chance(hole, { heading, power }, tick, COUNT, 3)
			if not fairest or real > fairest.chance then
				fairest =
					{ strokes = 1, heading = heading, power = power, chance = math.round(real * 100) / 100 }
			end
		end
	end
	if fairest and fairest.chance >= FAIR then
		return fairest
	end
	return { strokes = math.max(best, 2) }
end

return Bold
