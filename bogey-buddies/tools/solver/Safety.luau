--!native
--[[
	Tries to break a hole. Thousands of random shots from everywhere a ball can lie, a walk along every rail, and a look at
	every resting place: can one get to the cup from there, and does an obstacle throw the ball off the world while its
	owner is thinking?
]]

local BallSim = shared("Physics/BallSim")
local Caddie = shared("Bot/Caddie")
local Clusters = require(script.Parent.Clusters)
local Flight = require(script.Parent.Flight)
local Outline = require(script.Parent.Outline)
local PhysicsConfig = shared("Physics/PhysicsConfig")
local Route = shared("Bot/Route")
local Search = require(script.Parent.Search)
local Sight = shared("Bot/Sight")
local Spots = require(script.Parent.Spots)

local RATE = PhysicsConfig.TICK_RATE
local RADIUS = PhysicsConfig.BALL_RADIUS

local RANDOM_SHOTS = 6000
local QUICK_RANDOM_SHOTS = 3000
local FULL_POWER_SHARE = 0.2
-- Bumpers that hit a ball this often in one shot are a machine, not an obstacle.
local MANY_KICKS = 30

-- The walk along the rails: a slow ball every SLOW_SPACING studs, a full-power shot every FAST_SPACING.
local SLOW_SPACING, SLOW_POWER = 0.3, Sight.powerFor(8)
local SLOW_TURNS = { 0, -45, 45 }
local SLOW_REACH = 6
local FAST_SPACING = 1
local FAST_TURNS = { 0, -50, 50 }
-- Openings up to this wide are mistakes, up to this wide they are suspicious, wider ones are meant to be there.
local GAP, NARROW = 2.5, 6
-- A ball that touched the ground for the last time this close to where it was hit at the rail jumped at the rail.
local CRASH_REACH = 1.5
local CRASH_TICKS = 14

-- Everybody should get to the cup with this many good shots, wherever the ball lies.
local MOST_STROKES = 6
-- Places without a way to the cup are searched for one harder and harder. Every round only looks at a few places
-- (`examples`) from each corner; the others find their way with the shots that worked there.
local RESCUE = {
	{ headings = 8, powers = { 0.75, 0.35 }, examples = 6 },
	{ headings = 24, powers = { 1, 0.6, 0.3 }, examples = 3 },
	{ headings = 48, powers = { 1, 0.8, 0.55, 0.35, 0.15 }, examples = 2 },
}
local CORNER = 6
local NEIGHBOURS, NEIGHBOUR_REACH = 4, 5
-- A ball that is swept into the water again and again needs a moment like this in between, or nobody can hit it.
local QUIET = 2.5 * RATE

local Safety = {}

local function add(check, kind, finding)
	finding.kind = kind
	table.insert(check.findings, finding)
end

local function pick(random, list)
	return list[math.min(math.floor(random() * #list) + 1, #list)]
end

-- A moment at which the ball still lies where it came to rest.
local function someMoment(check, spot)
	if spot.riding or not check.hole.moving then
		return spot.tick
	end
	if not spot.free then
		spot.free = Flight.undisturbed(check.hole, spot.ball, spot.tick)
	end
	return spot.tick + math.floor(check.random() * math.min(spot.free, check.span))
end

-- Hits the ball at a spot. Returns the flight, and the spot where it came to rest.
local function play(check, spot, heading, power)
	local flight = Flight.play(check.watch, spot.ball, heading, power, someMoment(check, spot))
	flight.from = spot.ball
	return flight, Spots.link(check.spots, spot, flight)
end

local function randomShots(check, count)
	local spots, random, route = check.spots, check.random, check.hole.route
	local tee = Spots.add(spots, check.hole.tee, 0)
	for _ = 1, count do
		local spot = if random() < 0.1 then tee else pick(random, spots.list)
		local heading = 2 * math.pi * random()
		if random() < 0.4 then
			local pos = spot.ball.pos
			local ahead = Route.point(route, Route.locate(route, pos) + 8)
			heading = Caddie.heading(pos, ahead) + (random() - 0.5) * math.rad(80)
		end
		local power = if random() < FULL_POWER_SHARE then 1 else 0.05 + 0.95 * random()
		local flight = play(check, spot, heading, power)
		if flight.outcome == Flight.LOST or flight.through or flight.tooLong or flight.kicks > MANY_KICKS then
			table.insert(check.trouble, flight)
		end
	end
	check.shots = count
end

-- Whether a slow ball leaves the course right here. (One that rolls on, into a looping for example, and is lost
-- somewhere else says nothing about this rail.)
local function rollsOff(check, point)
	local start = BallSim.newBall(point.start)
	local out = Caddie.heading(Vector3.zero, point.out)
	for _, turn in SLOW_TURNS do
		local flight = Flight.play(check.still, start, out + math.rad(turn), SLOW_POWER, 0)
		if flight.outcome == Flight.LOST and (flight.last - start.pos).Magnitude < SLOW_REACH then
			return true
		end
	end
	return false
end

-- Full-power shots at the rail from close by: a moment later the ball has to be on the lane or above it.
local function crash(check, point)
	local start = BallSim.newBall(point.start)
	local out = Caddie.heading(Vector3.zero, point.out)
	for _, turn in FAST_TURNS do
		local flight = Flight.play(check.still, start, out + math.rad(turn), 1, 0, CRASH_TICKS)
		local pos = flight.ball.pos
		if flight.through then
			flight.from = start
			table.insert(check.trouble, flight)
		elseif
			not flight.cause
			and flight.air > CRASH_TICKS / 2
			and (flight.last - start.pos).Magnitude < CRASH_REACH
			and not Sight.floor(check.hole.world, pos.X, pos.Y, pos.Z)
		then
			Clusters.add(check.jumps, point.pos, { out = point.out })
		end
	end
end

-- Does the way itself lead over this edge? Then it is a jump and meant to be open.
local function onTheWay(hole, pos)
	local along, off = Route.locate(hole.route, pos)
	return off < 1.5 and along > 0.5 and along < hole.route.length - 0.5
end

local function judgeOpening(check, points, first, last)
	local width, jump = 0, false
	for i = first, last do
		width += points[i].length
		jump = jump or onTheWay(check.hole, points[i].pos)
	end
	local enclosed = first > 1 and last < #points
	if jump or not enclosed or width > NARROW then
		check.openStuds += width
	else
		local middle = points[(first + last) // 2]
		add(
			check,
			if width <= GAP then "gap" else "narrow",
			{ pos = middle.pos, out = middle.out, width = width }
		)
	end
end

-- Finds the openings in one piece of outline: stretches where slow balls roll off between stretches where they do not.
local function judgeChain(check, chain)
	local points = {}
	for _, point in chain.points do
		if point.tested then
			table.insert(points, point)
		end
	end
	if chain.closed and #points == #chain.points then
		-- Begin where a rail stands, so that no opening is cut in two.
		local turned = 0
		while turned < #points and points[turned + 1].open do
			turned += 1
		end
		for _ = 1, turned do
			table.insert(points, table.remove(points, 1))
		end
	end
	local first
	for i, point in points do
		if point.open then
			first = first or i
			if i == #points or not points[i + 1].open then
				judgeOpening(check, points, first, i)
				first = nil
			end
		end
	end
end

local function walkRails(check)
	for _, chain in Outline.walk(check.hole, SLOW_SPACING) do
		local sinceCrash = 0
		for _, point in chain.points do
			if point.start and Flight.visited(check.watch, point.start) then
				point.tested = true
				point.open = rollsOff(check, point)
				table.insert(check.outline, point)
				sinceCrash += point.length
				if not point.open and sinceCrash >= FAST_SPACING then
					sinceCrash = 0
					crash(check, point)
				end
			end
		end
		judgeChain(check, chain)
	end
	for _, cluster in Clusters.sorted(check.jumps) do
		add(check, "jump", { pos = cluster.pos, out = cluster.example.out, count = cluster.count })
	end
end

-- Where a lost ball passed the edge of the floor, and the nearest point of the outline.
local function findExit(check, flight)
	local trace = {}
	Flight.play(check.watch, flight.from, flight.heading, flight.power, flight.tick, nil, trace)
	local exit = flight.last
	for i = math.max(#trace - flight.air + 1, 1), #trace do
		local pos = trace[i]
		if not Sight.floor(check.hole.world, pos.X, pos.Y, pos.Z) then
			exit = pos
			break
		end
	end
	local nearest, best = nil, 3
	for _, point in check.outline do
		local offset = point.pos - exit
		local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude + math.max(point.pos.Y - exit.Y, 0)
		if distance < best then
			nearest, best = point, distance
		end
	end
	return exit, nearest
end

-- What went wrong with the random shots?
local function sortTrouble(check)
	local clusters = { leak = Clusters.new(2.5), tooLong = Clusters.new(5), hanging = Clusters.new(5) }
	local hops = {}
	for _, flight in check.trouble do
		if flight.through then
			Clusters.add(clusters.leak, flight.through.pos, flight)
		elseif flight.endless or flight.kicks > MANY_KICKS then
			add(check, "endless", { pos = flight.last, flight = flight, kicks = flight.kicks })
		elseif flight.tooLong then
			Clusters.add(if flight.hanging then clusters.hanging else clusters.tooLong, flight.last, flight)
		elseif flight.outcome == Flight.LOST then
			check.lost += 1
			local exit, edge = findExit(check, flight)
			if flight.air > 4 and edge and not edge.open then
				local cause = flight.cause or "speed"
				local hop = hops[cause]
				if not hop then
					hop = { cause = cause, count = 0, weakest = 1, places = Clusters.new(8) }
					hops[cause] = hop
				end
				hop.count += 1
				hop.weakest = math.min(hop.weakest, flight.power)
				Clusters.add(hop.places, exit, flight)
			end
		end
	end
	for _, kind in { "leak", "tooLong", "hanging" } do
		for _, cluster in Clusters.sorted(clusters[kind]) do
			add(check, kind, { pos = cluster.pos, count = cluster.count, flight = cluster.example })
		end
	end
	for _, cause in { "speed", "rim", "bumper", "cannon", "obstacle" } do
		local hop = hops[cause]
		if hop then
			local worst = Clusters.sorted(hop.places)[1]
			add(check, "hop", {
				pos = worst.pos,
				flight = worst.example,
				cause = cause,
				count = hop.count,
				weakest = hop.weakest,
			})
		end
	end
end

local function farFromCup(check)
	Spots.countStrokes(check.spots)
	local list = {}
	for _, spot in check.spots.list do
		if spot.strokes > MOST_STROKES then
			table.insert(list, spot)
		end
	end
	return list
end

-- Tries the shots that work from places nearby.
local function followNeighbours(check, spot)
	local near = {}
	for _, other in check.spots.list do
		if other.strokes < MOST_STROKES then
			local distance = (other.ball.pos - spot.ball.pos).Magnitude
			if distance < NEIGHBOUR_REACH then
				table.insert(near, { spot = other, cost = distance + 3 * other.strokes })
			end
		end
	end
	table.sort(near, function(a, b)
		return a.cost < b.cost
	end)
	for i = 1, math.min(#near, NEIGHBOURS) do
		local best
		for _, exit in near[i].spot.exits do
			local strokes = if exit.to then exit.to.strokes else 0
			if not best or strokes < best.strokes then
				best = { heading = exit.heading, power = exit.power, strokes = strokes }
			end
		end
		local flight, to = play(check, spot, best.heading, best.power)
		if flight.outcome == Flight.SUNK or (to and to.strokes < MOST_STROKES) then
			spot.strokes = if to then to.strokes + 1 else 1
			return
		end
	end
end

-- What somebody would try who wants to get on: at the cup, along the way.
local function goOn(check, spot)
	local hole, caddie, pos = check.hole, check.hole.caddie, spot.ball.pos
	local world, route = hole.world, hole.route
	if Sight.clear(world, pos, caddie.cup) then
		local heading = Caddie.heading(pos, caddie.cup)
		local power = Sight.powerFor(Sight.speedFor(world, pos, caddie.cup, 12))
		heading, power = Caddie.hone(caddie, check.trial, spot.ball, heading, power, hole.still, 0, 10)
		if play(check, spot, heading, power).outcome == Flight.SUNK then
			return true
		end
	end
	local along = Route.locate(route, pos)
	for _, ahead in { 10, 24 } do
		for _, pace in { 6, 40 } do
			local target = Route.point(route, along + ahead)
			local power = Sight.powerFor(Sight.speedFor(world, pos, target, pace))
			play(check, spot, Caddie.heading(pos, target), power)
		end
	end
	return false
end

-- Lets places without a way to the cup learn from places that have one, until nothing changes any more.
local function spreadTheWord(check)
	local stuck = farFromCup(check)
	local before
	repeat
		before = #stuck
		for _, spot in stuck do
			followNeighbours(check, spot)
		end
		stuck = farFromCup(check)
	until #stuck == 0 or #stuck >= before
	return stuck
end

-- Looks for a way to the cup from every place that has none so far. Returns the places without one.
local function rescue(check)
	local stuck = spreadTheWord(check)
	for round, plan in RESCUE do
		local corners = Clusters.new(CORNER)
		for _, spot in stuck do
			if Clusters.add(corners, spot.ball.pos) > plan.examples or (round == 1 and goOn(check, spot)) then
				continue
			end
			for k, power in plan.powers do
				for i = 1, plan.headings do
					play(check, spot, (i + (k - 1) / #plan.powers) * 2 * math.pi / plan.headings, power)
				end
			end
		end
		if #stuck > 0 then
			stuck = spreadTheWord(check)
		end
	end
	return stuck
end

local function findTraps(check)
	local traps, far = Clusters.new(6), Clusters.new(10)
	for _, spot in rescue(check) do
		Clusters.add(if spot.strokes == math.huge then traps else far, spot.ball.pos, spot)
	end
	for _, cluster in Clusters.sorted(traps) do
		add(check, "trap", { pos = cluster.pos, count = cluster.count })
	end
	for _, cluster in Clusters.sorted(far) do
		add(check, "far", { pos = cluster.pos, count = cluster.count, strokes = cluster.example.strokes })
	end
	for _, spot in check.spots.list do
		if spot.strokes < math.huge then
			check.farthest = math.max(check.farthest, spot.strokes)
		end
	end
end

--[[
	Lets a ball lie at every place an obstacle can reach, as if it had just come back from the water to be hit again. The
	obstacle may push it around, but not into the water over and over, and not through a rail.
]]
local function layDown(check)
	local hole = check.hole
	local clusters = {
		leak = Clusters.new(4),
		loop = Clusters.new(6),
		swept = Clusters.new(6),
		carried = Clusters.new(8),
	}
	for _, spot in check.spots.list do
		local cycle = 0
		for _, mover in hole.world.movers do
			if (spot.ball.pos - mover.sweepCenter).Magnitude < mover.sweepRadius + RADIUS then
				cycle = math.max(cycle, math.abs(mover.data.period))
			end
		end
		if cycle > 0 then
			local ball = table.clone(spot.ball)
			if not spot.riding then
				ball.lastRest = ball.pos
			end
			local flight = Flight.lie(check.watch, ball, spot.tick, math.ceil((2.2 * cycle + 6) * RATE))
			local kind = if flight.through
				then "leak"
				elseif flight.losses == 0 then nil
				elseif spot.riding then "carried"
				elseif flight.losses < 2 then nil
				elseif flight.quiet < QUIET then "loop"
				else "swept"
			if kind then
				Clusters.add(clusters[kind], if flight.through then flight.through.pos else ball.pos, flight)
			end
		end
	end
	for _, kind in { "leak", "loop", "carried", "swept" } do
		for _, cluster in Clusters.sorted(clusters[kind]) do
			add(check, kind, { pos = cluster.pos, count = cluster.count, flight = cluster.example })
		end
	end
end

--[[
	`solved`: the search has found a way to the cup. Without one every place is a dead end, so nobody has to look for them.

	Returns { findings, shots, lost (random shots that lost the ball), openStuds (length of the edges without a rail),
	places, farthest (good shots needed from the worst place) }. Every finding has a `kind` (Report explains them all) and a
	position, and where there is one an example `flight`.
]]
function Safety.check(hole, watch, spots, solved, random, quick)
	local check = {
		hole = hole,
		watch = watch,
		still = Flight.newWatch(hole, hole.still),
		spots = spots,
		random = random,
		trial = Caddie.newTrial(),
		span = Search.span(hole),
		findings = {},
		trouble = {}, -- shots to look at more closely
		outline = {},
		jumps = Clusters.new(6),
		lost = 0,
		openStuds = 0,
		farthest = 0,
	}
	randomShots(check, if quick then QUICK_RANDOM_SHOTS else RANDOM_SHOTS)
	walkRails(check)
	sortTrouble(check)
	if solved then
		findTraps(check)
	end
	if hole.moving then
		layDown(check)
	end
	return {
		findings = check.findings,
		shots = check.shots,
		lost = check.lost,
		openStuds = check.openStuds,
		places = #spots.list,
		farthest = check.farthest,
	}
end

return Safety
