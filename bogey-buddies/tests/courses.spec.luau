--[[
	Plays the real courses from first tee to last cup: one person, who only watches, and a server full of bots. Run from the
	project root:
	  tools/test_place.sh --real && rosim tests/courses.spec.luau
	  TEST_FILTER=cove rosim tests/courses.spec.luau

	Prints what the bots needed on every hole, which is the best measure there is for how hard a hole is: about par is fine for
	bots of mixed strength. Two more than par, or many who reach the limit, means that the hole wants another look.
]]
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local test, check, equal = T.test, T.check, T.equal

local PLACE = host.getenv("REAL_PLACE") or "build/real_place.json"
local FULL = 11 -- fewer give another result every time

local function play(course, mode, bots)
	local game = Game.launch({ place = PLACE, loss = 0 })
	local holes = game.server:exec(function(env)
		local shared = env.game:GetService("ReplicatedStorage").Shared
		env.require(shared.Config).BOTS_FOR_ONE_PLAYER = bots
		return env.require(shared.Content).course(course).holes
	end)
	equal(#holes, 9, "holes of the course")
	local match = game:service("Match")
	match.chosen = { course = course, mode = mode }
	local results = {}
	match.finished:connect(function(racer, number, score)
		if not racer.player then
			results[number] = results[number] or {}
			table.insert(results[number], { strokes = score.strokes, holed = score.outcome == "Holed" })
		end
	end)
	local ana = game:join("Ana")
	local lines, hard = {}, {}
	for number, id in holes do
		check(
			game:runUntil(function()
				return game:state("HoleNumber") == number and game:state("Phase") == "Play" and ana:canShoot()
			end, 40),
			`{id}: the hole does not begin, it is {game:state("HoleId")} in phase {game:state("Phase")}`
		)
		equal(game:state("HoleId"), id)
		local start = game.session.now
		game:runUntil(function()
			return results[number] ~= nil and #results[number] >= bots
		end, 200)
		local seconds = game.session.now - start
		ana:controller("State").act("Skip")
		check(
			game:runUntil(function()
				return game:state("HoleNumber") ~= number or game:state("Phase") ~= "Play"
			end, 30),
			`{id}: the hole does not end`
		)
		local par = game.server:exec(function(env)
			return env.require(env.game:GetService("ReplicatedStorage").Shared.Content).hole(id).par
		end)
		local own = results[number] or {}
		local sum, holed = 0, 0
		for _, result in own do
			sum += result.strokes
			holed += if result.holed then 1 else 0
		end
		local mean = if #own > 0 then sum / #own else 0
		table.insert(
			lines,
			string.format(
				"    %-9s par %d  bots %4.1f strokes, %d of %d in the cup, %3.0f s",
				id,
				par,
				mean,
				holed,
				#own,
				seconds
			)
		)
		if number > 1 and #own > 0 and (mean > par + 2.5 or holed < #own / 2) then
			table.insert(hard, id)
		end
	end
	print(table.concat(lines, "\n"))
	game:finish()
	return hard
end

for _, course in { "clover", "frost", "cove", "manor", "nebula" } do
	test(`{course} can be played to the end`, function()
		equal(table.concat(play(course, "Classic", FULL), " "), "", "too hard for the bots")
	end)
end

test("clover with power-ups can be played to the end, too", function()
	play("clover", "Party", 4)
end)

T.finish()
