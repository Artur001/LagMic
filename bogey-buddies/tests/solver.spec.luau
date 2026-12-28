-- Solver and bot tests on small holes drawn as text (tools/solver/HoleMap.luau explains the letters).
-- Run from the project root: rosim tests/solver.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local Modules = load("sim/lib/modules.luau")
local T = load("sim/lib/testkit.luau")
local shared = Modules.mount("src/shared", "Shared")
local solver = Modules.mount("tools/solver", "Solver", { shared = shared, host = host })

local BallSim = shared("Physics/BallSim")
local Bold = solver("Bold")
local BotBrain = shared("Bot/BotBrain")
local Caddie = shared("Bot/Caddie")
local Dice = solver("Dice")
local Hole = solver("Hole")
local HoleMap = solver("HoleMap")
local Judge = solver("Judge")
local Personalities = shared("Bot/Personalities")
local PhysicsConfig = shared("Physics/PhysicsConfig")
local Report = solver("Report")
local Route = shared("Bot/Route")
local World = shared("Physics/World")
local HoleData = shared("Physics/HoleData")

local test, check, near, equal = T.test, T.check, T.near, T.equal
local v3 = Modules.Vector3.new
local RATE = PhysicsConfig.TICK_RATE

-- As if it had been written to a file and read again.
local function build(lines, options)
	return host.jsonDecode(host.jsonEncode(HoleMap.build(lines, options)))
end

local function judge(file)
	return Judge.hole(file, { quick = true })
end

local function find(result, kind)
	for _, verdict in result.verdicts do
		if verdict.kind == kind then
			return verdict
		end
	end
	return nil
end

local function newBall(world)
	return BallSim.newBall(world.data.tee + v3(0, PhysicsConfig.BALL_RADIUS, 0))
end

local function box(x, y, z, hx, hy, hz, surface, mover)
	return {
		shape = "Box",
		surface = surface,
		pos = { x, y, z },
		right = { 1, 0, 0 },
		up = { 0, 1, 0 },
		half = { hx, hy, hz },
		mover = mover,
	}
end

local STRAIGHT = { "...", ".C.", "...", "...", "...", ".T." }
local BANK = { "...", ".C.", "...", ". .", "...", "...", ".T." }
local LONG = {
	"...........   ",
	"...........   ",
	"..       ..   ",
	"..       ..   ",
	"..       .....",
	"..       .....",
	"..          ..",
	"T.          C.",
}

test("a straight putt is an easy ace and nothing is wrong", function()
	local result = judge(build(STRAIGHT))
	equal(result.best, 1, "best")
	check(result.ace and result.lines[1].aim > 3, "a wide ace")
	check(result.ok, Report.full(result, 0))
	equal(result.levels.new.finished, 1, "finished")
	check(result.levels.good.average <= result.levels.new.average, "good players are better")
end)

test("a wall in the way: the ace goes over the rail", function()
	local result = judge(build(BANK))
	equal(result.best, 1, "best")
	check(result.shots[1].banks >= 1, "needs a bank")
	check(result.ok, Report.full(result, 0))
end)

test("a cup that nobody can reach is reported", function()
	local result = judge(build({ "...", ".C.", "...", "   ", "...", "...", ".T." }))
	check(not result.ok and not result.best, "not solved")
	local verdict = find(result, "unsolvable")
	check(verdict and verdict.pos.Z > -14, "the furthest ball lies before the gap")
	equal(result.block, nil, "block")
end)

test("a pit without a way out is a trap", function()
	local file = build({ "...", ".C.", "...", ".v.", "...", "...", ".T." })
	local verdict = find(judge(file), "trap")
	check(verdict, "trap reported")
	near(verdict.pos.X, 0, 2.5, "x")
	near(verdict.pos.Z, -15, 2.5, "z")
	check(verdict.pos.Y < -1, "at the bottom of the pit")
end)

test("a gap in a rail is found where it is", function()
	local result = judge(build(STRAIGHT, { gaps = { { 7.5, -8, 1.8 } } }))
	local verdict = find(result, "gap")
	check(verdict and not result.ok, "gap reported")
	near(verdict.pos.X, 7.5, 0.5, "x")
	near(verdict.pos.Z, -8, 0.6, "z")
end)

test("windmill: how often the lane is open, and when to hit", function()
	local result = judge(build({ ".", "C", ".", ".", ".", ".", "T" }, {
		movers = { { kind = "Spin", pivot = { 0, 3, -15 }, axis = { 0, 0, 1 }, period = 4 } },
		solids = {
			box(0, 3, -15, 0.6, 2.9, 0.3, "Wood", 1),
			box(0, 3, -15, 2.9, 0.6, 0.3, "Wood", 1),
			box(-2.1, 2, -16, 0.8, 2, 0.5, "Wall"),
			box(2.1, 2, -16, 0.8, 2, 0.5, "Wall"),
		},
	}))
	equal(result.best, 1, "best")
	local obstacle = result.obstacles[1]
	check(obstacle.onLane, "on the lane")
	check(obstacle.passable > 0.3 and obstacle.passable < 0.95, `open {obstacle.passable}`)
	check(result.lines[1].starts < 0.9, "the moment matters")
end)

test("a solution can be repeated in the game, stroke by stroke", function()
	local file = build(LONG, { par = 6 })
	local result = judge(file)
	check(find(result, "par") and result.suggestedPar < 6, "the wrong par is noticed as well")
	check(result.best >= 2, "takes several strokes")
	local world = World.new(HoleData.parse(file))
	local ball, tick = newBall(world), 0
	for _, shot in result.shots do
		while tick < math.round(shot.second * RATE) do
			BallSim.step(world, ball, tick)
			tick += 1
		end
		check(ball.ready, "ready for the next stroke")
		BallSim.strike(ball, Caddie.direction(math.rad(shot.heading)), shot.power)
		repeat
			BallSim.step(world, ball, tick)
			tick += 1
		until ball.ready or ball.state == BallSim.SUNK
	end
	equal(ball.state, BallSim.SUNK, "state")
end)

test("the same hole always gets the same report", function()
	local file = build(BANK)
	equal(Report.full(judge(file), 0), Report.full(judge(file), 0), "report")
end)

test("the bold line is one stroke where people who know it can do it", function()
	local file = build(STRAIGHT)
	local result = judge(file)
	local bold = result.bold
	equal(bold.strokes, 1, "strokes")
	check(bold.chance > 0.5, `a chance of only {bold.chance}`)
	file.solver = host.jsonDecode(result.block)
	equal(file.solver.bold.power, bold.power, "power in the hole file")
	-- The fast way finds the same without solving everything again, and keeps the rest.
	local again, block = Judge.bold(file)
	equal(block, result.block, "block of the fast way")
	equal(again.heading, bold.heading, "heading of the fast way")
end)

test("an ace that is only luck is not asked for", function()
	local hole = Hole.new(build(STRAIGHT))
	local wild = Bold.find(hole, { { 25, 0.9 } }, 1)
	equal(wild.strokes, 2, "strokes instead of the ace")
	equal(wild.heading, nil, "a direction")
	equal(Bold.find(hole, {}, 3).strokes, 3, "the fewest known strokes")
end)

test("the result goes into the hole file and leaves the rest alone", function()
	local text = '{"id":"a","art":{"x":[1,{}]}}\n'
	local block = '{"best":1,"lines":[[2,0.5]]}'
	local written = Judge.intoFile(text, block)
	equal(written, '{"id":"a","art":{"x":[1,{}]},"solver":{"best":1,"lines":[[2,0.5]]}}\n')
	equal(Judge.intoFile(written, block), written, "written twice")
	equal(Judge.intoFile(written, nil), text, "removed")
end)

test("a ball on the lip of an open floor rolls off or lies still", function()
	local world = World.new(HoleData.parse(build({ "~~~", "~C~", "~.~", "~.~", "~.~", "~T~" })))
	local random = Dice.new(3)
	for _ = 1, 4000 do
		local ball, ticks = newBall(world), 0
		BallSim.strike(ball, Caddie.direction(random() * 2 * math.pi), 0.04 + 0.12 * random())
		repeat
			BallSim.step(world, ball, ticks)
			ticks += 1
		until ball.ready or ball.state == BallSim.HAZARD or ball.state == BallSim.SUNK
		check(ticks < 10 * RATE, `a slow ball still moved after {ticks / RATE} s at {ball.pos}`)
	end
end)

-- Lets a bot play a hole like the server does: a little thinking time every other tick. Returns strokes, the seconds
-- before its first shot, and its longest call.
local function botPlays(file, personality, seed)
	local world = World.new(HoleData.parse(file))
	local ball = newBall(world)
	local brain = BotBrain.new(world, file, personality, Dice.new(seed))
	local strokes, firstShot, slowest = 0, nil, 0
	for tick = 0, 120 * RATE do
		if tick % 2 == 0 then
			local before = os.clock()
			local shot = brain:think(ball, tick, 0.001)
			slowest = math.max(slowest, os.clock() - before)
			if shot then
				firstShot = firstShot or tick / RATE
				strokes += 1
				BallSim.strike(ball, shot.direction, shot.power)
			end
		end
		BallSim.step(world, ball, tick)
		if ball.state == BallSim.SUNK then
			return strokes, firstShot, slowest
		end
	end
	return nil, firstShot, slowest
end

test("whoever looks ahead sees the cannon, not where it shoots to", function()
	-- 20 studs to a cannon, over the sea, 20 studs to the cup
	local route = {
		points = { v3(0, 0, 0), v3(0, 0, -20), v3(0, 0, -100), v3(0, 0, -120) },
		along = { 0, 20, 21, 41 },
		jumps = { false, true, false },
		length = 41,
	}
	equal(Route.ahead(route, 0, 12).Z, -12, "far away")
	equal(Route.ahead(route, 14, 12).Z, -20, "close to it")
	equal(Route.ahead(route, 20, 12).Z, -20, "beside it")
	equal(Route.ahead(route, 21, 12).Z, -112, "on the other side")
end)

test("every bot finishes a hole, waits like a person and never holds up the server", function()
	check(#Personalities.list >= 6, "at least six bots")
	local file = build(LONG)
	local slowest = 0
	for i, personality in Personalities.list do
		local strokes, firstShot, longest = botPlays(file, personality, i)
		check(strokes and strokes <= 15, `{personality.name} needed {strokes} strokes`)
		check(firstShot >= 0.5 and firstShot < 12, `{personality.name} waited {firstShot} s`)
		slowest = math.max(slowest, longest)
	end
	-- The budget is 1 ms. Other programs on the test machine may interrupt a call, so this only catches real mistakes.
	check(slowest < 0.02, `one call took {slowest * 1000} ms`)
end)

T.finish()
