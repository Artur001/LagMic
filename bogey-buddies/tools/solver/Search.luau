--!native
--[[
	Finds the fewest strokes a hole can be finished in, and how exactly the best shot has to be hit.

	From the tee it tries shots in all directions and with many powers, turns the closest ones until they drop, and
	measures how much room for error the ones that drop leave. Without an ace it goes on from the most promising places
	where balls came to rest, stroke by stroke. All shots of a solution are really played one after the other, moving
	obstacles included, so what it reports can be repeated in the game.
]]

local BallSim = shared("Physics/BallSim")
local Caddie = shared("Bot/Caddie")
local Flight = require(script.Parent.Flight)
local PhysicsConfig = shared("Physics/PhysicsConfig")
local Route = shared("Bot/Route")
local Sight = shared("Bot/Sight")
local Spots = require(script.Parent.Spots)

local RATE = PhysicsConfig.TICK_RATE
local GOLDEN = 0.6180339887

--[[
	How thorough the search is. `tee` is the sweep from the tee, `later` the one from each of the `beam` best places
	further on; `closest` is how many near misses are improved after a sweep, with up to `tries` shots each. `putts` is
	the number of places a straight putt is tried from, `moments` how often a shot is timed against the obstacles,
	`lines` how many ways to drop the ball are measured.
]]
local PLANS = {
	full = {
		tee = { headings = 144, powers = { 1, 0.8, 0.62, 0.47, 0.34, 0.22, 0.12 }, closest = 18, tries = 24 },
		later = { headings = 32, powers = { 1, 0.6, 0.32 }, closest = 40, tries = 16 },
		beam = 30,
		putts = 200,
		moments = 32,
		lines = 8,
	},
	quick = {
		tee = { headings = 72, powers = { 1, 0.7, 0.47, 0.3, 0.16 }, closest = 8, tries = 18 },
		later = { headings = 24, powers = { 1, 0.5 }, closest = 10, tries = 12 },
		beam = 8,
		putts = 60,
		moments = 16,
		lines = 4,
	},
}
local LAYERS = 9
-- Shots that differ less than this are the same line.
local SAME_HEADING = math.rad(3)
local SAME_POWER = 0.12
-- With less room than this (degrees) a ball only drops by luck.
local LUCK = 0.1
-- An ace that somebody can go for: this much room in degrees and percent of power, and no more banks than this.
local FAIR = { aim = 0.5, force = 1, banks = 4 }
-- A ball on a raft is hit from this many points of its journey.
local RIDE_STOPS = 8

local Search = {}

-- Shots at holes with moving obstacles are tried at moments spread over this many ticks.
function Search.span(hole)
	local longest = 0
	for _, mover in hole.world.movers do
		longest = math.max(longest, math.abs(mover.data.period))
	end
	local rounds = if #hole.world.movers > 1 then 3 else 1
	return math.round(math.clamp(longest * rounds, 4, 40) * RATE)
end

local function headingApart(a, b)
	return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi)
end

-- The nth of a series of moments at which to hit a ball that has been lying there since place.tick.
local function moment(search, place, n)
	if not search.hole.moving or place.riding then
		return place.tick
	end
	return place.tick + math.floor((n * GOLDEN) % 1 * math.min(place.free, search.span))
end

-- A place where a ball lies. `free` is how long it stays there before an obstacle knocks it away.
local function newPlace(search, ball, tick, shots)
	local riding = ball.state == BallSim.MOVING
	return {
		ball = ball,
		tick = tick,
		shots = shots,
		riding = riding,
		free = if riding then 0 else Flight.undisturbed(search.hole, ball, tick),
	}
end

-- Notes where a ball has come to rest. One that rides on an obstacle is a different place at every moment.
local function addPlaces(search, places, before, flight)
	local ball, tick = flight.ball, flight.tick + flight.ticks
	local shots = table.clone(before.shots)
	table.insert(shots, flight)
	local place = newPlace(search, ball, tick, shots)
	table.insert(places, place)
	if place.riding then
		ball = table.clone(ball)
		for _ = 1, RIDE_STOPS - 1 do
			for _ = 1, search.span // RIDE_STOPS do
				BallSim.step(search.hole.world, ball, tick)
				tick += 1
			end
			if ball.state ~= BallSim.MOVING or not ball.ready then
				break
			end
			table.insert(places, newPlace(search, table.clone(ball), tick, shots))
		end
	end
end

local function play(search, place, heading, power, tick)
	local flight = Flight.play(search.watch, place.ball, heading, power, tick)
	flight.place = place
	Spots.link(search.spots, Spots.add(search.spots, place.ball, place.tick), flight)
	return flight
end

--[[
	Shots in all directions from one place. Sinking ones go to `sunk`, resting places to `places`, and all of them to
	`tries`; `still` gets the same shots without moving obstacles.
]]
local function sweep(search, place, plan, sunk, places, tries, still)
	local hole, caddie, trial = search.hole, search.hole.caddie, search.trial
	local pos = place.ball.pos
	local first = Caddie.heading(pos, Route.point(hole.route, Route.locate(hole.route, pos) + 6))
	local n = 0
	for k, power in plan.powers do
		for i = 0, plan.headings - 1 do
			n += 1
			-- On level ground power does not change the way a ball takes, so every power looks between the others.
			local heading = first + (i + (k - 1) / #plan.powers) * 2 * math.pi / plan.headings
			local flight = play(search, place, heading, power, moment(search, place, n))
			if flight.outcome == Flight.SUNK then
				table.insert(sunk, flight)
			elseif flight.outcome == Flight.RESTED then
				addPlaces(search, places, place, flight)
			end
			table.insert(tries, flight)
			if hole.moving and not place.riding then
				Caddie.try(caddie, trial, place.ball, heading, power, hole.still, 0)
				table.insert(still, { place = place, heading = heading, power = power, near = trial.near })
			end
		end
	end
end

-- The nearest misses, but only those that start in clearly different ways.
local function closest(tries, count)
	table.sort(tries, function(a, b)
		return if a.near ~= b.near then a.near < b.near else a.heading < b.heading
	end)
	local picked = {}
	for _, try in tries do
		local fresh = true
		for _, other in picked do
			if
				other.place == try.place
				and headingApart(try.heading, other.heading) < math.rad(2)
				and math.abs(try.power - other.power) < 0.3
			then
				fresh = false
				break
			end
		end
		if fresh then
			table.insert(picked, try)
			if #picked == count then
				break
			end
		end
	end
	return picked
end

-- A line that works without obstacles: is there a moment at which it also works with them?
local function timeShot(search, place, heading, power, sunk)
	for n = 1, if search.hole.moving and not place.riding then search.plan.moments else 1 do
		local flight = play(search, place, heading, power, moment(search, place, n))
		if flight.outcome == Flight.SUNK then
			table.insert(sunk, flight)
			return true
		end
	end
	return false
end

-- Turns the nearest misses until they drop.
local function improve(search, tries, still, plan, sunk)
	local hole, caddie, trial = search.hole, search.hole.caddie, search.trial
	for _, try in closest(if #still > 0 then still else tries, plan.closest) do
		local place = try.place
		local heading, power, near =
			Caddie.hone(caddie, trial, place.ball, try.heading, try.power, hole.still, 0, plan.tries)
		if near == 0 then
			timeShot(search, place, heading, power, sunk)
		end
	end
	if hole.moving and #sunk == 0 then
		-- Perhaps the obstacle is needed: a raft, a lift, something that pushes.
		for _, try in closest(tries, plan.closest) do
			local place, tick = try.place, try.tick
			local heading, power, near =
				Caddie.hone(caddie, trial, place.ball, try.heading, try.power, hole.world, tick, plan.tries)
			if near == 0 then
				local flight = play(search, place, heading, power, tick)
				if flight.outcome == Flight.SUNK then
					table.insert(sunk, flight)
				end
			end
		end
	end
end

-- Straight at the cup from a place that has a line to it.
local function putt(search, place, sunk)
	local hole, caddie = search.hole, search.hole.caddie
	local from = place.ball.pos
	local heading = Caddie.heading(from, caddie.cup)
	local power = Sight.powerFor(Sight.speedFor(hole.world, from, caddie.cup, 12))
	local near
	heading, power, near = Caddie.hone(caddie, search.trial, place.ball, heading, power, hole.still, 0, 12)
	return near == 0 and timeShot(search, place, heading, power, sunk)
end

local function drops(search, place, heading, power, tick)
	return Flight.play(search.watch, place.ball, heading, power, tick).outcome == Flight.SUNK
end

-- How far a knob can be turned from `value` before the shot fails: walks out in steps, then halves the last one.
local function reach(value, step, works)
	local good = value
	for _ = 1, 60 do
		if not works(good + step) then
			break
		end
		good += step
	end
	for _ = 1, 3 do
		step /= 2
		if works(good + step) then
			good += step
		end
	end
	return good
end

-- Moves a shot that drops to the middle of its window. `aim` is the window in degrees, `force` in percent of full power.
local function measure(search, flight)
	local place, tick = flight.place, flight.tick
	local heading, power = flight.heading, flight.power
	local aim, force = 0, 0
	for _ = 1, 2 do
		local function aimWorks(value)
			return drops(search, place, value, power, tick)
		end
		local step = math.rad(0.4)
		local right, left = reach(heading, step, aimWorks), reach(heading, -step, aimWorks)
		aim = math.deg(right - left)
		if aimWorks((left + right) / 2) then
			heading = (left + right) / 2
		end
		local function powerWorks(value)
			return value > 0 and value <= 1 and drops(search, place, heading, value, tick)
		end
		local more, less = reach(power, 0.02, powerWorks), reach(power, -0.02, powerWorks)
		force = (more - less) * 100
		if powerWorks((more + less) / 2) then
			power = (more + less) / 2
		end
	end

	local starts, count = 0, if search.hole.moving and not place.riding then 60 else 1
	for n = 1, count do
		if count == 1 or drops(search, place, heading, power, moment(search, place, n)) then
			starts += 1 / count
		end
	end
	local banks = Flight.play(search.watch, place.ball, heading, power, tick).banks
	return {
		heading = heading,
		power = power,
		tick = tick,
		banks = banks,
		aim = aim,
		force = force,
		starts = starts,
		-- Nobody plans five banks: the fewer, the more this line is worth.
		worth = aim * force * starts / (1 + banks),
	}
end

-- One shot for every way to drop the ball: those with the fewest banks and, among these, the ones found most often.
local function distinctLines(sunk)
	local groups = {}
	for _, flight in sunk do
		local group
		for _, other in groups do
			if
				headingApart(flight.heading, other.flight.heading) < SAME_HEADING
				and math.abs(flight.power - other.flight.power) < SAME_POWER
			then
				group = other
				break
			end
		end
		if not group then
			group = { flight = flight, count = 0 }
			table.insert(groups, group)
		end
		group.count += 1
		if flight.banks < group.flight.banks then
			group.flight = flight
		end
	end
	table.sort(groups, function(a, b)
		local costA, costB = a.flight.banks - a.count * 0.2, b.flight.banks - b.count * 0.2
		return if costA ~= costB then costA < costB else a.flight.heading < b.flight.heading
	end)
	return groups
end

-- Measures the ways to hole out from the tee. Second result: how many there are, luck included.
local function measureLines(search, sunk)
	local groups = distinctLines(sunk)
	local lines = {}
	for i = 1, math.min(#groups, search.plan.lines) do
		local line = measure(search, groups[i].flight)
		if line.aim >= LUCK then
			table.insert(lines, line)
		end
	end
	table.sort(lines, function(a, b)
		return if a.worth ~= b.worth then a.worth > b.worth else a.heading < b.heading
	end)
	return lines, #groups
end

-- One place per stud, best first; `picked` are the best of these, at most two from the same corner of the lane.
local function promising(search, places, count)
	local caddie = search.hole.caddie
	local seen, list = {}, {}
	for _, place in places do
		local cell = Flight.cell(place.ball.pos)
		if place.riding or not seen[cell] then
			seen[cell] = true
			place.guess = Caddie.guess(caddie, place.ball.pos)
			table.insert(list, place)
		end
	end
	table.sort(list, function(a, b)
		if a.guess ~= b.guess then
			return a.guess < b.guess
		end
		return if a.ball.pos.X ~= b.ball.pos.X then a.ball.pos.X < b.ball.pos.X else a.tick < b.tick
	end)
	local crowd, picked = {}, {}
	for _, place in list do
		local pos = place.ball.pos
		local corner = `{pos.X // 5},{pos.Y // 3},{pos.Z // 5}`
		crowd[corner] = (crowd[corner] or 0) + 1
		if crowd[corner] <= 2 and #picked < count then
			table.insert(picked, place)
		end
	end
	return list, picked
end

-- Of several solutions with the same number of strokes, the one that is easiest to play.
local function simplest(sunk)
	local best, bestCost = nil, math.huge
	for _, flight in sunk do
		local cost = flight.banks + (flight.ball.pos - flight.place.ball.pos).Magnitude / 40
		for _, shot in flight.place.shots do
			cost += shot.banks
		end
		if cost < bestCost then
			best, bestCost = flight, cost
		end
	end
	local shots = table.clone(best.place.shots)
	table.insert(shots, best)
	return shots
end

--[[
	Returns { shots (the best solution, one flight per stroke; empty when the hole cannot be finished), lines (fair aces,
	best first), lucky (the best ace when none is fair), aces (number of different ways to ace it, luck included), missing (studs of the way that nobody
	got past) and nearest (the furthest a ball got) when it cannot be finished }.
]]
function Search.run(hole, watch, spots, quick)
	local plan = if quick then PLANS.quick else PLANS.full
	local search = {
		hole = hole,
		watch = watch,
		spots = spots,
		plan = plan,
		trial = Caddie.newTrial(),
		span = Search.span(hole),
	}
	local tee = newPlace(search, hole.tee, 0, {})
	local result = { shots = {}, lines = {}, lucky = nil, aces = 0, missing = nil, nearest = nil }

	local places = {}
	do
		local sunk, tries, still = {}, {}, {}
		sweep(search, tee, plan.tee, sunk, places, tries, still)
		improve(search, tries, still, plan.tee, sunk)
		local lines
		lines, result.aces = measureLines(search, sunk)
		for _, line in lines do
			if line.aim >= FAIR.aim and line.force >= FAIR.force and line.banks <= FAIR.banks then
				table.insert(result.lines, line)
			end
		end
		local best = result.lines[1]
		if best then
			result.shots = { play(search, tee, best.heading, best.power, best.tick) }
			return result
		end
		result.lucky = lines[1]
	end

	local missing, nearest, idle = math.huge, hole.tee.pos, 0
	for _ = 2, LAYERS do
		local list, picked = promising(search, places, plan.beam)
		idle += 1
		for _, place in list do
			local remaining = Route.remaining(hole.route, place.ball.pos)
			if remaining < missing - 1 then
				missing, nearest, idle = remaining, place.ball.pos, 0
			end
		end
		if idle == 3 then
			break
		end
		local sunk = {}
		for i = 1, math.min(#list, plan.putts) do
			if list[i].guess < 2 then
				putt(search, list[i], sunk)
			end
		end
		places = {}
		if #sunk == 0 then
			local tries, still = {}, {}
			for _, place in picked do
				sweep(search, place, plan.later, sunk, places, tries, still)
			end
			improve(search, tries, still, plan.later, sunk)
		end
		if #sunk > 0 then
			result.shots = simplest(sunk)
			return result
		end
	end
	local lucky = result.lucky
	if lucky then
		result.shots = { play(search, tee, lucky.heading, lucky.power, lucky.tick) }
	else
		result.missing, result.nearest = missing, nearest
	end
	return result
end

return Search
