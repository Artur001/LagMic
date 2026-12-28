--!native
--[[
	Tries to break a hole. Thousands of random shots from everywhere a ball can lie, a walk along every rail, and a look at
	every resting place: can one get to the cup from there, and does an obstacle throw the ball off the world while its
	owner is thinking?

	Findings are errors (nobody should have to play this), warnings (look at it) and notes (good to know).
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

local RANDOM_SHOTS = 4000
local QUICK_RANDOM_SHOTS = 3000
local FULL_POWER_SHARE = 0.2
-- Bumpers that hit a ball this often in one shot are a machine, not an obstacle.
local MANY_KICKS = 30

-- The walk along the rails: a slow ball every SLOW_SPACING studs, a full-power shot every FAST_SPACING.
local SLOW_SPACING, SLOW_POWER = 0.3, Sight.powerFor(8)
local SLOW_TURNS = { 0, -45, 45 }
local FAST_SPACING = 1
local FAST_TURNS = { 0, -50, 50 }
-- Openings up to this wide are mistakes, up to this wide they are suspicious, wider ones are meant to be there.
local GAP, NARROW = 2.5, 6

-- Everybody should get to the cup with this many good shots, wherever the ball lies.
local MOST_STROKES = 6
-- How hard places without a way to the cup are searched for one, round by round.
local RESCUE = {
	{ headings = 8, powers = { 0.75, 0.35 } },
	{ headings = 24, powers = { 1, 0.6, 0.3 } },
	{ headings = 48, powers = { 1, 0.8, 0.55, 0.35, 0.15 } },
}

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

local function play(check, spot, heading, power)
	local flight = Flight.play(check.watch, spot.ball, heading, power, someMoment(check, spot))
	flight.from = spot.ball
	Spots.link(check.spots, spot, flight)
	return flight
end

-- Random shots -------------------------------------------------------------------------------------------------------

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

-- The walk along the rails -------------------------------------------------------------------------------------------

local function isOpen(check, still, point)
	local start = BallSim.newBall(point.start)
	local out = Caddie.heading(Vector3.zero, point.out)
	for _, turn in SLOW_TURNS do
		local flight = Flight.play(still, start, out + math.rad(turn), SLOW_POWER, 0)
		if flight.outcome == Flight.LOST then
			return true
		end
	end
	return false
end

-- Does the way itself lead over this edge? Then it is a jump and meant to be open.
local function onTheWay(hole, pos)
	local along, off = Route.locate(hole.route, pos)
	return off < 1.5 and along > 0.5 and along < hole.route.length - 0.5
end

local function judgeOpening(check, points, first, last, enclosed)
	local width, jump = 0, false
	for i = first, last do
		width += points[i].length
		jump = jump or onTheWay(check.hole, points[i].pos)
	end
	local middle = points[(first + last) // 2]
	local finding = { pos = middle.pos, out = middle.out, width = width }
	if jump or not enclosed or width > NARROW then
		check.openStuds += width
		return
	end
	add(check, if width <= GAP then "gap" else "narrow", finding)
end

-- Finds the openings in one piece of outline: stretches where slow balls roll off, between stretches where they do not.
local function judgeChain(check, chain)
	local points = {}
	for _, point in chain.points do
		if point.tested then
			table.insert(points, point)
		end
	end
	local count = #points
	local turned = 0
	if chain.closed and count == #chain.points then
		-- Begin where a rail stands, so that no opening is cut in two.
		while turned < count and points[turned + 1].open do
			turned += 1
		end
		points =
			table.move(points, turned + 1, count, 1, table.move(points, 1, turned, count - turned + 1, {}))
	end
	local i = 1
	while i <= count do
		if points[i].open then
			local first = i
			while i < count and points[i + 1].open do
				i += 1
			end
			judgeOpening(check, points, first, i, first > 1 and i < count)
		end
		i += 1
	end
end

local function walkRails(check)
	local hole, watch = check.hole, check.watch
	local still = Flight.newWatch(hole, hole.still)
	check.openStuds = 0
	for _, chain in Outline.walk(hole, SLOW_SPACING) do
		local sinceFast = 0
		for _, point in chain.points do
			if not point.start or not watch.seen[Flight.cell(point.start)] then
				continue
			end
			point.tested = true
			point.open = isOpen(check, still, point)
			table.insert(check.outline, point)
			sinceFast += point.length
			if not point.open and sinceFast >= FAST_SPACING then
				sinceFast = 0
				local start = BallSim.newBall(point.start)
				for _, turn in FAST_TURNS do
					local heading = Caddie.heading(Vector3.zero, point.out) + math.rad(turn)
					local flight = Flight.play(still, start, heading, 1, 0)
					flight.from, flight.crash = start, true
					if flight.outcome == Flight.LOST or flight.through then
						table.insert(check.trouble, flight)
					end
				end
			end
		end
		judgeChain(check, chain)
	end
end

-- Lost balls ---------------------------------------------------------------------------------------------------------

-- Where a lost ball passed the edge of the floor, and the nearest point of the outline.
local function findExit(check, flight)
	local trace = {}
	local watch = if flight.crash then check.still else check.watch
	Flight.play(watch, flight.from, flight.heading, flight.power, flight.tick, trace)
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

local function causeOf(flight)
	return if flight.lipped
		then "rim"
		elseif flight.kicked then "bumper"
		elseif flight.mover then "obstacle"
		else "speed"
end

local function sortTrouble(check)
	local leaks, hops = Clusters.new(2.5), {}
	local hopCount, crashes = 0, 0
	for _, flight in check.trouble do
		if flight.through then
			Clusters.add(leaks, flight.through.pos, flight)
		elseif flight.endless then
			add(check, "endless", { pos = flight.last, flight = flight })
		elseif flight.kicks > MANY_KICKS then
			add(check, "bumping", { pos = flight.last, flight = flight, count = flight.kicks })
		elseif flight.tooLong then
			add(check, "tooLong", { pos = flight.last, flight = flight })
		elseif flight.outcome == Flight.LOST then
			check.lost += if flight.crash then 0 else 1
			local exit, edge = findExit(check, flight)
			if flight.air > 4 and edge and not edge.open then
				local cause = causeOf(flight)
				hops[cause] = hops[cause] or Clusters.new(6)
				Clusters.add(hops[cause], exit, flight)
				if flight.crash then
					crashes += 1
				else
					hopCount += 1
				end
			end
		end
	end
	for _, cluster in Clusters.sorted(leaks) do
		add(check, "leak", { pos = cluster.pos, flight = cluster.example, count = cluster.count })
	end
	for cause, clusters in hops do
		for _, cluster in Clusters.sorted(clusters) do
			add(
				check,
				"hop",
				{ pos = cluster.pos, flight = cluster.example, count = cluster.count, cause = cause }
			)
		end
	end
	check.hops, check.crashes = hopCount, crashes
end

-- Dead ends ----------------------------------------------------------------------------------------------------------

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

-- Shots somebody would try who wants to get on, then more and more of everything.
local function rescue(check, spot, round)
	local hole, caddie, pos = check.hole, check.hole.caddie, spot.ball.pos
	local route = hole.route
	if round == 1 then
		if Sight.clear(hole.world, pos, caddie.cup) then
			local heading, power = Caddie.hone(
				caddie,
				check.trial,
				spot.ball,
				Caddie.heading(pos, caddie.cup),
				Sight.powerFor(Sight.speedFor(hole.world, pos, caddie.cup, 12)),
				hole.still,
				0,
				10
			)
			if play(check, spot, heading, power).outcome == Flight.SUNK then
				return
			end
		end
		local along = Route.locate(route, pos)
		for _, ahead in { 10, 24 } do
			for _, pace in { 6, 40 } do
				local target = Route.point(route, along + ahead)
				local speed = Sight.speedFor(hole.world, pos, target, pace)
				play(check, spot, Caddie.heading(pos, target), Sight.powerFor(speed))
			end
		end
	end
	local plan = RESCUE[round]
	for k, power in plan.powers do
		for i = 1, plan.headings do
			play(check, spot, (i + (k - 1) / #plan.powers) * 2 * math.pi / plan.headings, power)
		end
	end
end

local function findTraps(check, solved)
	local rounds = {}
	local stuck = farFromCup(check)
	-- Without a solution every place is a dead end, and the report already says where the way is blocked.
	while solved and #stuck > 0 do
		local busy = false
		for _, spot in stuck do
			local round = (rounds[spot] or 0) + 1
			if RESCUE[round] then
				rounds[spot] = round
				rescue(check, spot, round)
				busy = true
			end
		end
		stuck = farFromCup(check)
		if not busy then
			break
		end
	end
	local traps, far = Clusters.new(6), Clusters.new(10)
	for _, spot in if solved then stuck else {} do
		Clusters.add(if spot.strokes == math.huge then traps else far, spot.ball.pos, spot)
	end
	for _, cluster in Clusters.sorted(traps) do
		add(check, "trap", { pos = cluster.pos, count = cluster.count })
	end
	for _, cluster in Clusters.sorted(far) do
		add(check, "far", { pos = cluster.pos, count = cluster.count, strokes = cluster.example.strokes })
	end
	check.farthest = 0
	for _, spot in check.spots.list do
		if spot.strokes < math.huge then
			check.farthest = math.max(check.farthest, spot.strokes)
		end
	end
end

-- Balls in reach of an obstacle ----------------------------------------------------------------------------------------

local function layDown(check)
	local hole = check.hole
	local loops, carried, leaks = Clusters.new(6), Clusters.new(8), Clusters.new(4)
	for _, spot in check.spots.list do
		local cycle = 0
		for _, mover in hole.world.movers do
			if (spot.ball.pos - mover.sweepCenter).Magnitude < mover.sweepRadius + RADIUS then
				cycle = math.max(cycle, math.abs(mover.data.period))
			end
		end
		if cycle > 0 then
			local ticks = math.ceil((2.2 * cycle + 6) * RATE)
			local flight = Flight.lie(check.watch, spot.ball, spot.tick, ticks)
			if flight.through then
				Clusters.add(leaks, flight.through.pos, flight)
			elseif flight.losses >= 2 then
				Clusters.add(loops, spot.ball.pos, flight)
			elseif flight.losses > 0 and spot.riding then
				Clusters.add(carried, flight.last, flight)
			elseif flight.losses > 0 then
				check.swept += 1
			end
		end
	end
	for kind, clusters in { leak = leaks, loop = loops, carried = carried } do
		for _, cluster in Clusters.sorted(clusters) do
			add(check, kind, { pos = cluster.pos, count = cluster.count, flight = cluster.example })
		end
	end
end

--[[
	Returns { findings, shots, lost (random shots that lost the ball), hops (over a rail), crashes (full-power shots
	straight at a rail that got over it), openStuds (length of the edges without a rail), places, farthest (good shots
	needed from the worst place), swept (places from which an obstacle pushes the ball off, once) }.

	Every finding has a kind (see Report), a position and, where there is one, an example shot.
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
		trouble = {},
		outline = {},
		lost = 0,
		swept = 0,
	}
	randomShots(check, if quick then QUICK_RANDOM_SHOTS else RANDOM_SHOTS)
	walkRails(check)
	sortTrouble(check)
	findTraps(check, solved)
	if hole.moving then
		layDown(check)
	end
	return {
		findings = check.findings,
		shots = check.shots,
		lost = check.lost,
		hops = check.hops,
		crashes = check.crashes,
		openStuds = check.openStuds,
		places = #spots.list,
		farthest = check.farthest,
		swept = check.swept,
	}
end

return Safety
