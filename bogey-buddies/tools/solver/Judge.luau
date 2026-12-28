--[[
	Runs every check on one hole and decides what is wrong with it.

	The result is a plain table: tools/solve.luau prints it (see Report) or gives it out as JSON. `verdicts` holds
	everything a course designer has to know, as { level, kind, text, pos }. An "error" means that the hole must not be
	shipped, a "warning" that somebody should look at it, a "note" is good to know.
]]

local Bold = require(script.Parent.Bold)
local Dice = require(script.Parent.Dice)
local Flight = require(script.Parent.Flight)
local Hole = require(script.Parent.Hole)
local Obstacles = require(script.Parent.Obstacles)
local PhysicsConfig = shared("Physics/PhysicsConfig")
local Rounds = require(script.Parent.Rounds)
local Safety = require(script.Parent.Safety)
local Search = require(script.Parent.Search)
local Spots = require(script.Parent.Spots)

local RATE = PhysicsConfig.TICK_RATE

local ROUNDS, QUICK_ROUNDS = 200, 60
local LOWEST_PAR, HIGHEST_PAR = 2, 7
-- The simulated casual player reads slopes better than people do, so an average of 2.7 is still a par 3.
local PAR_BONUS = 0.35
-- How far the average may be from the suggested range before the par counts as wrong.
local PAR_SLACK = 0.15
-- Shares of players who should get the ball into the cup in time.
local FINISH = { new = 0.8, casual = 0.95, good = 0.98 }
-- Losing more than this share of all shots is not funny any more.
local MOST_LOST = 0.3
-- Obstacles: the lane should be open for this share of the time and never closed for longer than this (seconds).
local LEAST_OPEN, LONGEST_CLOSED = 0.35, 5
-- Balls that jump over a rail are worth a warning when it takes less than this power and happens in this share of shots.
local HOP_POWER, HOP_SHARE = 0.9, 0.01
local MOST_LINES = 5

local LEVELS = {
	gap = "error",
	leak = "error",
	trap = "error",
	endless = "error",
	tooLong = "error",
	hanging = "error",
	loop = "error",
	narrow = "warning",
	jump = "warning",
	far = "warning",
	carried = "warning",
	swept = "warning",
}

local function places(finding)
	return if finding.count == 1 then "1 place" else `{finding.count} places`
end

local TEXTS = {
	gap = function(finding)
		return string.format("a gap of %.1f studs in the rail, slow balls roll out. Close it.", finding.width)
	end,
	narrow = function(finding)
		return string.format(
			"the rail is open for %.1f studs. Close it, or open it wider if balls are meant to fall here.",
			finding.width
		)
	end,
	leak = function(finding)
		return `a ball went through the floor or a wall ({finding.count}x). Neighbouring triangles must share corners.`
	end,
	jump = function(finding)
		return `a full-power shot from close by jumps the rail ({places(finding)}). Make it higher or steeper.`
	end,
	tooLong = function(finding)
		return `balls still move when the shot limit is over ({finding.count}x). Something keeps pushing or the floor is too fast.`
	end,
	hanging = function(finding)
		return `balls get jammed and tremble until the shot limit ({finding.count}x). Widen or fill the corner.`
	end,
	endless = function(finding)
		return `the ball never comes to rest, it was kicked {finding.kicks} times. Move the bumpers or cannons apart.`
	end,
	trap = function(finding)
		return `no way back from here to the cup ({places(finding)}). Add a ramp, or make it a hazard.`
	end,
	far = function(finding)
		return `the cup is {finding.strokes} good shots away from here ({places(finding)}). Offer a way back.`
	end,
	loop = function(finding)
		return `a returned ball is swept away again before it can be hit ({places(finding)}). Keep the obstacle off this spot.`
	end,
	swept = function(finding)
		return `an obstacle sweeps balls that lie here into the hazard again and again ({places(finding)}).`
	end,
	carried = function(finding)
		return `an obstacle carries resting balls out of the world ({places(finding)}). Add a lip, or stop it earlier.`
	end,
}

local CAUSES = {
	speed = "shots fly over the rail",
	rim = "balls bounce off the cup and fly over the rail",
	bumper = "bumpers throw balls over the rail",
	cannon = "cannons shoot balls over the rail",
	obstacle = "obstacles throw balls over the rail",
}

local Judge = {}

local function percent(share)
	return math.round(share * 100)
end

local function describe(level, kind, text, pos)
	return { level = level, kind = kind, text = text, pos = pos }
end

-- How to repeat a shot: headings count from -Z, clockwise seen from above.
local function shotOf(flight)
	return {
		from = (flight.from or flight.place.ball).pos,
		heading = math.deg(flight.heading) % 360,
		power = flight.power,
		second = flight.tick / RATE,
	}
end

local function judgeFinding(finding, shots, quick)
	local verdict
	if finding.kind == "hop" then
		local share = finding.count / shots
		-- Hard shots that hit the cup are rare in real play, so they are only worth a note.
		local serious = finding.cause ~= "rim" and finding.weakest < HOP_POWER and share >= HOP_SHARE
		verdict = describe(
			if serious then "warning" else "note",
			"hop",
			string.format(
				"%s (%.1f %% of random shots, from %d %% power). Raise the rail here%s.",
				CAUSES[finding.cause],
				share * 100,
				percent(finding.weakest),
				if finding.cause == "rim" then " or move the cup away from it" else ""
			),
			finding.pos
		)
	else
		-- One unlucky place among hundreds is a rare nuisance, several of them are a trap.
		local rare = finding.kind == "loop" and finding.count < 3
		local level = if rare then "warning" else LEVELS[finding.kind]
		local text = TEXTS[finding.kind](finding)
		if quick and finding.kind == "trap" then
			-- A quick check may simply not have found the way.
			level = "warning"
			text ..= " Check again without --quick to be sure."
		end
		verdict = describe(level, finding.kind, text, finding.pos)
	end
	if finding.flight and finding.flight.from then
		verdict.shot = shotOf(finding.flight)
	end
	return verdict
end

-- The par at which a casual player needs about par to par + 1, bonus included.
local function suggestPar(average)
	return math.clamp(math.floor(average + PAR_BONUS), LOWEST_PAR, HIGHEST_PAR)
end

local function judgePar(par, average)
	local suggested = suggestPar(average)
	local tooLow = average > par + 1 + PAR_SLACK
	local tooHigh = average < par - PAR_BONUS - PAR_SLACK and par > LOWEST_PAR
	if tooLow or tooHigh then
		return describe(
			"warning",
			"par",
			string.format(
				"casual players need %.1f strokes: par %d fits better than par %d.",
				average,
				suggested,
				par
			)
		)
	end
	return nil
end

local function judgePlayers(levels, add)
	for _, name in Rounds.LEVELS do
		local level = levels[name]
		if level.finished < FINISH[name] then
			local where = level.stuck[1]
			add(
				describe(
					"warning",
					"players",
					`only {percent(level.finished)} % of the {name} players finish in time{if where
						then "; most strokes are wasted here"
						else ""}.`,
					where and where.pos
				)
			)
		end
		if level.lost > MOST_LOST then
			add(
				describe(
					"warning",
					"players",
					`{name} players lose the ball with {percent(level.lost)} % of their shots. Add rails or safer ground.`
				)
			)
		end
	end
end

local function judgeObstacles(obstacles, add)
	for _, obstacle in obstacles do
		if obstacle.onLane and (obstacle.passable < LEAST_OPEN or obstacle.closed > LONGEST_CLOSED) then
			add(
				describe(
					"warning",
					"obstacle",
					string.format(
						"mover %d leaves a way %d %% of the time and closes it for up to %.1f s. Make gaps wider or slow it down.",
						obstacle.mover,
						percent(obstacle.passable),
						obstacle.closed
					),
					obstacle.pos
				)
			)
		end
	end
end

-- What the hole file keeps, as compact JSON (docs/CONTENT_FORMAT.md). `lines` are { degrees, power }.
function Judge.write(solver)
	local lines = {}
	for i, line in solver.lines do
		lines[i] = `[{math.round(line[1] * 10) / 10},{math.round(line[2] * 1000) / 1000}]`
	end
	local bold = solver.bold
	return string.format(
		'{"best":%d,"ace":%s,"average":%s,"lines":[%s],"bold":{"strokes":%d%s}}',
		solver.best,
		tostring(solver.ace),
		tostring(math.round(solver.average * 10) / 10),
		table.concat(lines, ","),
		bold.strokes,
		if bold.heading then `,"heading":{bold.heading},"power":{bold.power},"chance":{bold.chance}` else ""
	)
end

local function block(result)
	local lines = {}
	for i, shot in if result.ace then result.lines else { result.shots[1] } do
		lines[i] = { shot.heading, shot.power }
	end
	return Judge.write({
		best = result.best,
		ace = result.ace,
		average = result.average,
		lines = lines,
		bold = result.bold,
	})
end

local ORDER = { error = 1, warning = 2, note = 3 }

--[[
	`file` is what a hole file holds; `options` may have `quick` and `seed`. Returns { id, name, par, best, shots, ace, lines,
	aces, bold, levels, average, suggestedPar, obstacles, safety, verdicts, ok (no errors), block (for the hole file) }.
]]
function Judge.hole(file, options)
	local quick, seed = options.quick or false, options.seed or 1
	local hole = Hole.new(file)
	local watch, spots = Flight.newWatch(hole), Spots.new()
	local verdicts = {}
	local function add(verdict)
		if verdict then
			table.insert(verdicts, verdict)
		end
	end

	local found = Search.run(hole, watch, spots, quick)
	local solved = #found.shots > 0
	local result = {
		id = hole.id,
		name = hole.name,
		par = hole.par,
		quick = quick,
		length = hole.route.length,
		look = math.deg(hole.look),
		best = if solved then #found.shots else nil,
		shots = {},
		ace = #found.lines > 0,
		aces = found.aces,
		lines = {},
		obstacles = {},
		verdicts = verdicts,
	}
	for i, flight in found.shots do
		local shot = shotOf(flight)
		shot.banks = flight.banks
		shot.to = if i < #found.shots then flight.ball.pos else hole.data.cup
		result.shots[i] = shot
	end
	for i = 1, math.min(#found.lines, MOST_LINES) do
		local line = found.lines[i]
		result.lines[i] = {
			heading = math.deg(line.heading) % 360,
			power = line.power,
			second = line.tick / RATE,
			banks = line.banks,
			aim = line.aim,
			force = line.force,
			starts = line.starts,
		}
	end

	if not solved then
		add(
			describe(
				"error",
				"unsolvable",
				string.format(
					"nobody reaches the cup. The furthest balls stop here, %.0f studs before it.",
					found.missing
				),
				found.nearest
			)
		)
	end

	local safety = Safety.check(hole, watch, spots, solved, Dice.new(seed), quick)
	result.safety = {
		shots = safety.shots,
		lost = safety.lost / safety.shots,
		openStuds = safety.openStuds,
		places = safety.places,
		farthest = safety.farthest,
	}
	for _, finding in safety.findings do
		add(judgeFinding(finding, safety.shots, quick))
	end

	if solved then
		result.levels = {}
		for _, level in Rounds.LEVELS do
			result.levels[level] = Rounds.play(hole, level, if quick then QUICK_ROUNDS else ROUNDS, seed)
		end
		result.average = result.levels.casual.average
		result.suggestedPar = suggestPar(result.average)
		add(judgePar(hole.par, result.average))
		judgePlayers(result.levels, add)
		result.obstacles = Obstacles.measure(hole, quick)
		judgeObstacles(result.obstacles, add)
		if found.lucky then
			add(
				describe(
					"note",
					"ace",
					string.format(
						"an ace exists but takes luck: heading %.1f, power %.3f, %d banks, aim window %.1f degrees.",
						math.deg(found.lucky.heading) % 360,
						found.lucky.power,
						found.lucky.banks,
						found.lucky.aim
					)
				)
			)
		end
		local known = {}
		for i, line in result.lines do
			known[i] = { line.heading, line.power }
		end
		result.bold = Bold.find(hole, known, result.best)
		result.block = block(result)
	end

	local order = {}
	for i, verdict in verdicts do
		order[verdict] = i
	end
	table.sort(verdicts, function(a, b)
		if a.level ~= b.level then
			return ORDER[a.level] < ORDER[b.level]
		end
		return order[a] < order[b]
	end)
	result.ok = not verdicts[1] or verdicts[1].level ~= "error"
	return result
end

-- Works out only the bold line of a hole that has been solved before. Returns it, and the new block.
function Judge.bold(file)
	local solver = table.clone(file.solver)
	solver.bold = Bold.find(Hole.new(file), if solver.ace then solver.lines else {}, solver.best)
	return solver.bold, Judge.write(solver)
end

-- Changes only the "solver" field of a hole file's text and leaves every other character as it is. No block: removes it.
function Judge.intoFile(text, block)
	local clean = string.gsub(text, ',"solver":%b{}', "")
	local body, rest = string.match(clean, "^(.*)}(%s*)$")
	return if block then `{body},"solver":{block}}{rest}` else clean
end

return Judge
