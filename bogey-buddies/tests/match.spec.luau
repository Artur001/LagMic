-- Whole matches with several players in the simulated engine. Run from the project root:
--   tools/test_place.sh && rosim tests/match.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local Vector3 = Game.Vector3
local test, check, equal = T.test, T.check, T.equal

local FORWARD, BACK = Vector3.new(0, 0, -1), Vector3.new(0, 0, 1)

-- Everybody who is awake plays until the condition holds.
local function playUntil(game, condition, timeout, care)
	local finish = game.session.now + timeout
	while not condition() do
		if game.session.now > finish then
			return false
		end
		game:run(0.25)
		for _, person in game.people do
			if not person.asleep then
				person:putt(care)
			end
		end
	end
	return true
end

local function phaseIs(game, phase)
	return function()
		return game:state("Phase") == phase
	end
end

-- What everybody knows about a racer must be what the server knows.
local function checkRecords(game)
	for _, record in game.server.game.ReplicatedStorage.Match.Racers:GetChildren() do
		for _, person in game.people do
			local copy = person.client.game.ReplicatedStorage.Match.Racers:FindFirstChild(record.Name)
			check(copy, `{person.name} does not know racer {record.Name}`)
			for name, value in record:GetAttributes() do
				equal(copy:GetAttribute(name), value, `{person.name} sees {name} of {record.Name}`)
			end
		end
	end
end

test("a newcomer gets a ball at once", function()
	local game = Game.launch()
	local ana = game:join("Ana")
	check(
		game:runUntil(function()
			return ana:canShoot()
		end, 5),
		"cannot shoot after 5 s"
	)
	equal(game:state("HoleId"), "clover_1", "first hole")
	equal(game:state("PhaseEnds"), 0, "no clock when alone")
	check(ana:shoot(FORWARD, 0.2), "the ball was not hit")
	game:run(1 / 60)
	check(ana:ball().vel.Z < -5, "the own ball reacts in the next frame")
	game:run(0.5)
	equal(ana:mine("Strokes"), 1, "strokes")
	game:run(4)
	local mine, server = ana:ball(), game:service("Balls").of(game:service("Racers").byId(1))
	check((mine.pos - server.pos).Magnitude < 0.05, "server and client disagree about the ball")
	game:finish()
end)

test("a whole match with three players, results, a vote and the next match", function()
	local game = Game.launch({ seed = 2 })
	local ana = game:join("Ana", { latency = 0.02 })
	local ben = game:join("Ben", { latency = 0.09, fps = 30 })
	local cem = game:join("Cem", { latency = 0.16, clockSkew = 0.03, fps = 144 })
	local results
	game:service("Match").matchEnded:connect(function(list)
		results = list
	end)
	for number = 1, 9 do
		check(
			playUntil(game, function()
				return game:state("HoleNumber") == number and game:state("Phase") == "Play"
			end, 15),
			`hole {number} did not start`
		)
		check(playUntil(game, phaseIs(game, "HoleResult"), 90, 0.97), `hole {number} did not end`)
		game:run(0.6)
		checkRecords(game)
	end
	check(game:reach("Podium", 10), "no podium")
	game:run(0.5)
	equal(#results, 3, "results")
	equal(results[1].place, 1, "somebody won")
	equal(results[1].holesPlayed, 9, "holes played")
	equal(
		ana:mine("Place"),
		results[table.find(
			{ results[1].racer.userId, results[2].racer.userId, results[3].racer.userId },
			ana.userId
		)].place,
		"own place"
	)

	local wanted = game:state("Card2Course")
	check(wanted ~= "clover" and game:state("Card1Course") ~= "clover", "two cards with something new")
	equal(game:state("Card3Course"), "clover", "and one for a revenge")
	equal(game:state("Card3Mode"), game:state("Mode"), "in the same mode")
	for _, person in game.people do
		person:controller("State").act("Vote", 2)
	end
	check(game:reach("Play", 8), "voting early did not shorten the podium")
	equal(game:state("Course"), wanted, "the course everybody wanted")
	equal(game:state("HoleNumber"), 1, "starts from the beginning")
	game:run(1)
	equal(ana:mine("Total"), 0, "a fresh card")
	check(ana:canShoot() and ben:canShoot() and cem:canShoot(), "everybody can play on the new course")
	game:finish()
end)

test("joining late, leaving and coming back", function()
	local game = Game.launch({ seed = 3 })
	local ana, ben = game:join("Ana"), game:join("Ben")
	check(
		playUntil(game, function()
			return game:state("HoleNumber") == 3 and game:state("Phase") == "Play"
		end, 200),
		"hole 3 was not reached"
	)
	local total = ben:mine("Total")
	check(total > 0, "Ben has a score")
	ben:leave()
	game:run(2)
	local cem = game:join("Cem")
	check(
		game:runUntil(function()
			return cem:canShoot()
		end, 6),
		"the late player cannot play"
	)
	equal(cem:mine("Card"), "J0:3,J0:3,-,-,-,-,-,-,-", "par + 1 for missed holes")
	local again = game:join("Ben", { userId = ben.userId })
	game:run(2)
	equal(again:mine("Total"), total, "the card was kept")
	check(again:canShoot(), "back in the game")
	checkRecords(game)
	local _ = ana
	game:finish()
end)

test("alone: restart, skip, and the server waits when everybody has left", function()
	local game = Game.launch({ seed = 4 })
	local ana = game:join("Ana")
	game:run(3)
	local State = ana:controller("State")
	ana:shoot(BACK, 0.3)
	game:run(5)
	equal(ana:mine("Strokes"), 1, "one stroke")
	State.act("Restart")
	game:run(1)
	equal(ana:mine("Strokes"), 0, "restarted")
	check((ana:ball().pos - ana:hole().data.tee).Magnitude < 1, "back on the tee")
	State.act("Skip")
	game:run(0.5)
	equal(ana:mine("Status"), "Skipped", "skipped")
	check(
		game:runUntil(function()
			return game:state("HoleNumber") == 2
		end, 12),
		"the next hole did not start"
	)
	ana:leave()
	game:run(20)
	local serial = game:state("HoleSerial")
	game:run(30)
	equal(game:state("HoleSerial"), serial, "nothing is played for nobody")
	local ben = game:join("Ben")
	check(
		game:runUntil(function()
			return ben:canShoot()
		end, 10),
		"the server did not wake up"
	)
	equal(game:state("HoleNumber"), 1, "a new match")
	game:finish()
end)

test("the clock, the stroke limit and somebody who sleeps", function()
	local game = Game.launch({ seed = 5 })
	local ana, ben = game:join("Ana"), game:join("Ben")
	local sleepy = game:join("Sleepy")
	sleepy.asleep = true
	game:run(3)
	check(game:state("PhaseEnds") > 0, "a clock with several people")
	-- Ana never aims at the cup.
	local strokes = 0
	while ana:mine("Status") == "Playing" and strokes < 14 do
		if ana:canShoot() and ana:shoot(BACK, 0.02) then
			strokes += 1
		end
		game:run(0.5)
	end
	equal(ana:mine("Status"), "Limit", "stroke limit")
	equal(strokes, 10, "strokes until the limit")
	check(
		playUntil(game, function()
			return ben:mine("Status") == "Holed"
		end, 30),
		"Ben did not finish"
	)
	local left = game:state("PhaseEnds") - game.server.workspace:GetServerTimeNow()
	check(left <= 35.1, `two thirds are done, but {left} s are left`)
	equal(game:state("Hurried"), true, "everybody can see that the clock was shortened")
	check(game:reach("HoleResult", 40), "the hole did not end")
	game:run(0.5)
	equal(sleepy:mine("Status"), "TimeUp", "out of time")
	check(string.find(sleepy:mine("Card"), "^T0:10"), "out of time without a hit costs the maximum")
	local function others(hole: number)
		check(
			game:runUntil(function()
				return game:state("HoleNumber") == hole
			end, 15),
			`no hole {hole}`
		)
		game:run(1) -- until the clients know, too
		check(
			playUntil(game, function()
				return ana:mine("Status") == "Holed" and ben:mine("Status") == "Holed"
			end, 60),
			`Ana and Ben did not finish hole {hole}`
		)
	end
	-- They fall asleep on the second hole, and get their time there.
	others(2)
	game:run(4)
	equal(game:state("Phase"), "Play", "they may still come back")
	check(game:reach("HoleResult", 40), "the second hole did not end")
	equal(sleepy:mine("Idle"), true, "asleep")
	-- From now on nobody waits for them.
	others(3)
	check(game:reach("HoleResult", 4), "the game waits for somebody who sleeps")
	-- Until they are back.
	check(game:reach("Play", 10), "no fourth hole")
	game:run(1)
	sleepy:controller("State").act("Active")
	others(4)
	game:run(4)
	equal(game:state("Phase"), "Play", "somebody who is awake again is waited for")
	game:finish()
end)

-- A server that plays short matches in one mode, as a private room could be set up.
local function shortMatch(mode, options)
	local game = Game.launch(options)
	local Match = game:service("Match")
	Match.house.holes = 2
	game.server:exec(function(env)
		env.require(env.game:GetService("ReplicatedStorage").Shared.Config).FIRST_MODE = mode
	end)
	return game, Match
end

test("Rush: seconds count, and a slow player is not kept waiting for", function()
	local game, Match = shortMatch("Rush", { seed = 5 })
	local ana, ben = game:join("Ana"), game:join("Ben", { latency = 0.1 })
	local scores = {}
	Match.finished:connect(function(racer, number, score)
		scores[`{racer.name}{number}`] = score
	end)
	check(game:reach("Play", 5), "no match")
	equal(game:state("Mode"), "Rush", "mode")
	ben.asleep = true
	check(
		playUntil(game, function()
			return ana:mine("Status") == "Holed"
		end, 40),
		"Ana did not finish"
	)
	game:run(5)
	ben.asleep = false
	check(playUntil(game, phaseIs(game, "HoleResult"), 90), "the hole did not end")
	check(scores.Ana1.score < scores.Ben1.score, `fast {scores.Ana1.score} beats slow {scores.Ben1.score}`)
	check(scores.Ana1.score >= scores.Ana1.strokes * 15, "every stroke costs 1.5 seconds")
	equal(ana:mine("Total"), scores.Ana1.score, "total in tenths of a second")
	equal(ana:mine("Place"), 1, "place")
	check(playUntil(game, phaseIs(game, "Podium"), 120), "two holes, then the podium")
	game:finish()
end)

-- Hits the ball away from the cup so that something happens and nobody finishes.
local function waste(game, person, times)
	for _ = 1, times do
		check(
			game:runUntil(function()
				return person:canShoot()
			end, 10),
			`{person.name} cannot shoot`
		)
		person:shoot(BACK, 0.02)
		game:run(0.6)
	end
end

local function sink(game, person)
	check(
		playUntil(game, function()
			return person:mine("Status") == "Holed"
		end, 60),
		`{person.name} did not finish`
	)
end

test("Rush: whoever watches the flight over the hole loses nothing", function()
	local game, Match = shortMatch("Rush", { seed = 15, jitter = 0, loss = 0 })
	local ana, ben = game:join("Ana", { latency = 0.03 }), game:join("Ben", { latency = 0.03 })
	local scores = {}
	Match.finished:connect(function(racer, number, score)
		scores[`{racer.name}{number}`] = score
	end)
	game:runUntil(function()
		return ana:canShoot() and ben:canShoot()
	end, 5)
	local epoch = game:state("HoleEpoch")
	local function clock()
		return game.server.workspace:GetServerTimeNow() - epoch
	end
	game:run(1.5 - clock())
	ana:putt()
	game:run(4.2 - clock())
	ben:putt()
	game:runUntil(function()
		return scores.Ana1 ~= nil and scores.Ben1 ~= nil
	end, 10)
	equal(`{scores.Ana1.strokes} {scores.Ben1.strokes}`, "1 1", "the same shot")
	local more = scores.Ben1.score - scores.Ana1.score
	check(more >= 0 and more <= 4, `Ben hit 0.2 s after the flight and lost {more} tenths`)
	check(math.abs(ana:mine("Since") - epoch - 1.5) < 0.2, "Ana's time began with her hit")
	game:finish()
end)

test("Rush: joining in the middle of a hole does not cost the time that loading takes", function()
	local game, Match = shortMatch("Rush", { seed = 16, jitter = 0, loss = 0 })
	local ana, ben = game:join("Ana"), game:join("Ben")
	game:reach("Play")
	game:run(6)
	local cem = game:join("Cem", { loadTime = 2 })
	local scores = {}
	Match.finished:connect(function(racer, number, score)
		scores[`{racer.name}{number}`] = score
	end)
	game:runUntil(function()
		return cem:canShoot()
	end, 12)
	check(cem:mine("Since") > game.server.workspace:GetServerTimeNow(), "Cem's time has not begun")
	game:run(1)
	cem:putt()
	game:run(0.3)
	check(cem:mine("Since") <= game.server.workspace:GetServerTimeNow(), "it begins with the first hit")
	ana:putt()
	ben:putt()
	game:runUntil(function()
		return scores.Cem1 ~= nil and scores.Ana1 ~= nil
	end, 15)
	check(
		scores.Cem1.score < scores.Ana1.score,
		`the clock of Cem: {scores.Cem1.score}, of Ana: {scores.Ana1.score}`
	)
	game:finish()
end)

test("the score card goes when everybody wants to go on, and not before", function()
	local game = shortMatch("Classic", { seed = 23 })
	game:service("Match").house.holes = 3
	local ana, ben, cem = game:join("Ana"), game:join("Ben"), game:join("Cem")
	local function goOn(person)
		person:controller("State").act("GoOn")
	end
	local function resultLasts()
		check(playUntil(game, phaseIs(game, "HoleResult"), 90), "the hole did not end")
		local begin = game.session.now
		return function()
			check(game:reach("Play", 15), "no next hole")
			return game.session.now - begin
		end
	end
	check(game:reach("Play", 5), "no match")
	goOn(ana) -- in the middle of a hole that says nothing
	local seconds = resultLasts()
	game:run(1.5)
	equal(ana:mine("GoesOn"), false, "a new question")
	goOn(ana)
	goOn(ben)
	game:run(1)
	equal(game:state("Phase"), "HoleResult", "Cem is still reading")
	equal(cem:state("Phase") and ana:mine("GoesOn"), true, "everybody sees who is ready")
	goOn(cem)
	local lasted = seconds()
	check(lasted < 3.6, `it took {lasted} s`)
	-- Nobody waits for somebody who sleeps, and without any press it takes its time.
	seconds = resultLasts()
	game:service("Racers").byId(tonumber(cem:mine("Colour"))).idle = true
	goOn(ana)
	goOn(ben)
	check(seconds() < 2, "the sleeper is waited for")
	game:finish()
end)

test("nobody wins with holes they were not there for", function()
	local game = shortMatch("Classic", { seed = 10 })
	local ana, ben = game:join("Ana"), game:join("Ben")
	check(playUntil(game, phaseIs(game, "HoleResult"), 90), "the first hole did not end")
	game:run(1)
	local cem = game:join("Cem")
	game:run(1.5)
	equal(string.sub(cem:mine("Card"), 1, 4), "J0:3", "joining between two holes")
	equal(cem:mine("Place"), 0, "no place yet")
	check(playUntil(game, phaseIs(game, "Podium"), 90), "no podium")
	game:run(2)
	local place = ana:mine("Place")
	local dora = game:join("Dora")
	game:run(3)
	equal(dora:mine("Card"), "J0:3,J0:3", "joining at the podium")
	equal(dora:mine("Place"), 0, "no place for somebody who has only just come")
	equal(ana:mine("Place"), place, "the others keep theirs")
	local _ = ben
	game:finish()
end)

test("leaving a bad hole does not pay, and a lost connection costs little", function()
	local game, Match = shortMatch("Classic", { seed = 11 })
	Match.house.holes = 3
	local ana, ben = game:join("Ana"), game:join("Ben")
	check(game:reach("Play", 5), "no match")
	-- Back on the same hole: the strokes are still there.
	waste(game, ben, 6)
	ben:leave()
	game:run(2)
	ben = game:join("Ben", { userId = ben.userId })
	check(
		game:runUntil(function()
			return ben:canShoot()
		end, 8),
		"Ben cannot go on"
	)
	equal(ben:mine("Strokes"), 6, "strokes")
	-- Back for the next hole.
	ben:leave()
	sink(game, ana)
	check(game:reach("HoleResult", 10), "the first hole did not end")
	ben = game:join("Ben", { userId = ben.userId })
	game:run(2)
	equal(string.sub(ben:mine("Card"), 1, 4), "J6:7", "one more than what was hit")
	-- Somebody who has finished and loses the connection does not have to wait.
	check(game:reach("Play", 10), "no second hole")
	ben.asleep = true
	game:run(1)
	sink(game, ana)
	local card = ana:mine("Card")
	ana:leave()
	game:run(1)
	ana = game:join("Ana", { userId = ana.userId })
	game:run(2)
	equal(ana:mine("Card"), card, "the card is kept")
	equal(ana:mine("Status"), "Holed", "still finished")
	ben:leave()
	check(game:reach("HoleResult", 5), "the hole does not end")
	game:finish()
end)

test("the last allowed hit rolls to its end, and does not come back", function()
	-- With a clock a little ahead a hit arrives for the very tick that is beginning. The ball lies still then, and that is
	-- not the end of it.
	for _, way in { { 0, 0 }, { 0.005, 0.01 }, { 0.01, 0.02 }, { 0.02, 0.04 } } do
		local game, Match = shortMatch("Classic", { seed = 21, loss = 0, jitter = 0 })
		Match.house.strokeLimit = 3
		local ana = game:join("Ana", { latency = way[1], clockSkew = way[2] })
		check(game:reach("Play", 5), "no match")
		waste(game, ana, 2)
		check(
			game:runUntil(function()
				return ana:putt()
			end, 5),
			"no third hit"
		)
		game:runUntil(function()
			return ana:mine("Status") ~= "Playing"
		end, 15)
		equal(ana:mine("Status"), "Holed", `latency {way[1]} s, clock {way[2]} s ahead`)
		game:finish()
	end
	-- Whoever loses the connection while it rolls has none left, and nobody waits for them.
	local game, Match = shortMatch("Classic", { seed = 22 })
	Match.house.strokeLimit = 3
	Match.house.clock = 0
	local ana, ben = game:join("Ana"), game:join("Ben")
	check(game:reach("Play", 5), "no match")
	waste(game, ben, 2)
	game:runUntil(function()
		return ben:shoot(BACK, 0.4)
	end, 5)
	game:run(0.3)
	equal(ben:mine("Strokes"), 3, "strokes")
	ben:leave()
	game:run(1)
	ben = game:join("Ben", { userId = ben.userId })
	game:run(3)
	equal(ben:mine("Status"), "Limit", "a ball that cannot be hit")
	sink(game, ana)
	check(game:reach("HoleResult", 10), "the others wait for nobody")
	game:finish()
end)

test("the host goes on to the next hole, and changes the limit in the middle of one", function()
	local game, Match = shortMatch("Classic", { seed = 12 })
	local ana, ben = game:join("Ana"), game:join("Ben")
	check(game:reach("Play", 5), "no match")
	waste(game, ben, 5)
	Match.house.strokeLimit = 3
	waste(game, ben, 1)
	equal(ben:mine("Strokes"), 6, "the limit of this hole stays")
	Match.cut = "Hole"
	check(game:reach("HoleResult", 2), "the hole goes on")
	game:run(0.5)
	equal(ana:mine("Status"), "Cut", "status")
	equal(string.sub(ana:mine("Card"), 1, 4), "C0:3", "par + 1 for whoever had not begun")
	equal(string.sub(ben:mine("Card"), 1, 4), "C6:7", "what was hit still counts")
	check(game:reach("Play", 10), "no second hole")
	game:run(0.5)
	equal(game:state("StrokeLimit"), 3, "the new limit")
	waste(game, ben, 3)
	game:run(1)
	equal(ben:mine("Status"), "Limit", "it counts now")
	game:finish()
end)

test("a hit in the last moment counts for everybody, near or far", function()
	for _, latency in { 0.03, 0.3 } do
		local game = Game.launch({ seed = 13, jitter = 0, loss = 0 })
		local ana, ben = game:join("Ana", { latency = latency }), game:join("Ben")
		check(
			game:runUntil(function()
				return (game:state("PhaseEnds") or 0) > 0 and ana:canShoot()
			end, 10),
			"no clock"
		)
		game:run(game:state("PhaseEnds") - game.server.workspace:GetServerTimeNow() - 0.15)
		check(ana:canShoot(), "Ana can still shoot")
		ana:putt()
		game:run(3)
		equal(ana:mine("Status"), "Holed", `with {latency} s on the way`)
		equal(ben:mine("Status"), "TimeUp", "Ben did not play")
		game:finish()
	end
end)

test("only sleepers are left: the hole ends soon, but not at once", function()
	local game, Match = shortMatch("Classic", { seed = 14 })
	Match.house.clock = 0
	local ana, ben = game:join("Ana"), game:join("Ben")
	ben.asleep = true
	game:run(50)
	equal(ben:mine("Idle"), true, "Ben seems to sleep")
	waste(game, ana, 1)
	sink(game, ana)
	game:run(2)
	equal(game:state("Phase"), "Play", "Ben may still come back")
	local left = game:state("PhaseEnds") - game.server.workspace:GetServerTimeNow()
	check(left > 25 and left <= 35, `{left} s left`)
	equal(game:state("Hurried"), true, "everybody knows")
	ben:controller("State").act("Active")
	game:run(0.5)
	equal(game:state("PhaseEnds"), 0, "this room has no clock for people who play")
	equal(game:state("Hurried"), false, "no hurry any more")
	game:run(50)
	check(game:state("PhaseEnds") > 0, "asleep again")
	check(game:reach("HoleResult", 40), "the hole does not end")
	game:finish()
end)

test("alone and asleep: a hole stays for five minutes, and so does the next one", function()
	local game, Match = shortMatch("Classic", { seed = 16 })
	Match.house.bots = false
	local ana = game:join("Ana", { fps = 10 })
	game:run(150)
	waste(game, ana, 1)
	game:run(200)
	equal(game:state("HoleNumber"), 1, "counted from the last hit")
	check(game:reach("HoleResult", 110), "the hole does not end")
	check(game:reach("Play", 10), "no second hole")
	game:run(250)
	equal(game:state("HoleNumber"), 2, "a sleeping phone does not have to load hole after hole")
	game:finish()
end)

for _, mode in { "Classic", "Rush", "Party" } do
	test(`{mode}: a good hole brings somebody to the top at once, not when everybody is in`, function()
		local game = shortMatch(mode, { seed = 18 })
		local ana, ben, cem = game:join("Ana"), game:join("Ben"), game:join("Cem")
		local people = { ana, ben, cem }
		check(playUntil(game, phaseIs(game, "HoleResult"), 90), "the first hole did not end")
		-- Everybody is level after the first hole.
		local Racers = game:service("Racers")
		for _, racer in Racers.list do
			racer.holes[1] = { outcome = "Holed", strokes = 2, score = if mode == "Rush" then 130 else 2 }
		end
		game:runUntil(function()
			return game:state("HoleNumber") == 2 and ana:canShoot() and ben:canShoot() and cem:canShoot()
		end, 20)
		local function places()
			game:run(0.5)
			return `{ana:mine("Place")} {ben:mine("Place")} {cem:mine("Place")}`
		end
		local function onlyFor(player)
			for _, person in people do
				person.asleep = person ~= player
			end
			sink(game, player)
		end
		onlyFor(ana)
		check(
			ana:mine("Strokes") < ana:hole().doc.par,
			"Ana's hole is not a good one, this test proves nothing"
		)
		equal(places(), "1 2 2", "Ana is in with a good hole, the others still play")
		waste(game, ben, 6)
		if mode == "Rush" then
			game:run(25)
		end
		onlyFor(ben)
		if mode == "Rush" then
			equal(places(), "1 2 2", "Ben was slow, but Cem needs even longer")
		else
			equal(places(), "1 3 2", "Ben had a bad hole")
		end
		onlyFor(cem)
		check(playUntil(game, phaseIs(game, "HoleResult"), 60), "the second hole did not end")
		game:run(0.5)
		-- In the end only the totals count.
		for _, one in people do
			local better = 1
			for _, other in people do
				better += if other:mine("Total") < one:mine("Total") then 1 else 0
			end
			equal(one:mine("Place"), better, `{one.name}'s place at the end`)
		end
		game:finish()
	end)
end

test("Party: the last hole counts double", function()
	local game, Match = shortMatch("Party", { seed = 17 })
	local ana, ben = game:join("Ana"), game:join("Ben")
	local scores = {}
	Match.finished:connect(function(racer, number, score)
		scores[`{racer.name}{number}`] = score
	end)
	check(playUntil(game, phaseIs(game, "Podium"), 180), "no podium")
	for _, person in { ana, ben } do
		local first, last = scores[`{person.name}1`], scores[`{person.name}2`]
		equal(first.score, first.strokes, "an ordinary hole")
		equal(last.score, 2 * last.strokes, "the golden hole")
		equal(person:mine("Total"), first.score + last.score, "total")
		equal(person:mine("ToPar"), first.strokes - 2 + 2 * (last.strokes - 2), "to par")
	end
	game:finish()
end)

test("Party: balls bump into each other", function()
	local game = shortMatch("Party", { seed = 6 })
	local ana, ben = game:join("Ana"), game:join("Ben")
	check(game:reach("Play", 5), "no match")
	equal(game:state("Collisions"), true, "collisions")
	equal(game:state("StrokeLimit"), 12, "stroke limit")
	game:run(2)
	-- Ben rolls a little and stops in the way, Ana hits him.
	check(ben:shoot(FORWARD, 0.15), "Ben cannot shoot")
	game:runUntil(function()
		return ben:canShoot()
	end, 10)
	local before = ben:ball().pos
	local offset = before - ana:ball().pos
	check(ana:shoot((offset * Vector3.new(1, 0, 1)).Unit, 0.6), "Ana cannot shoot")
	game:run(3)
	check((ben:ball().pos - before).Magnitude > 1, "Ben's ball was not pushed")
	equal(ben:mine("Strokes"), 1, "being pushed is not a stroke")
	game:finish()
end)

test("house rules: no clock, a stroke limit, another course next", function()
	local game, Match = shortMatch("Classic", { seed = 7 })
	Match.house.clock = 0
	Match.house.strokeLimit = 3
	Match.house.voting = false
	local ana, ben = game:join("Ana"), game:join("Ben")
	check(game:reach("Play", 5), "no match")
	game:run(60)
	equal(game:state("PhaseEnds"), 0, "no clock")
	equal(game:state("Phase"), "Play", "still the first hole")
	for _ = 1, 3 do
		check(
			game:runUntil(function()
				return ben:canShoot()
			end, 20),
			"Ben cannot shoot"
		)
		ben:shoot(BACK, 0.05)
		game:run(0.5)
	end
	game:run(3)
	equal(ben:mine("Status"), "Limit", "three strokes are the limit")
	Match.cut = "Match"
	check(game:reach("Podium", 20), "the host ended the match")
	game:run(0.5)
	equal(ana:state("Voting"), false, "no vote")
	ana:controller("State").act("Vote", 1)
	game:run(0.5)
	equal(ana:mine("Vote"), 0, "votes do not count")
	Match.chosen = { course = "frost", mode = "Rush" }
	check(game:reach("Play", 10), "the host's choice did not start")
	equal(game:state("Course"), "frost", "course")
	equal(game:state("Mode"), "Rush", "mode")
	game:finish()
end)

test("a player who wants a lot of help gets a cup that pulls, on both sides", function()
	local game = shortMatch("Classic", { seed = 9 })
	local ana, ben = game:join("Ana"), game:join("Ben")
	check(game:reach("Play", 5), "no match")
	game:run(1)
	local racer = game:service("Racers").byId(tonumber(ana:mine("Colour")))
	local function choose(help)
		ana:controller("State").act("Settings", { help = help })
		game:run(0.5)
	end
	local function hit()
		check(ana:shoot(FORWARD, 0.05), "Ana cannot hit")
		game:run(0.5)
	end
	-- Before the first hit everybody may still choose.
	choose("big")
	equal(ana:ball().cupPull, 4, "counts at once before the first hit")
	choose("none")
	equal(ana:ball().cupPull, 0, "and not any more")
	hit()
	check(not racer.helped, "only looked at the help")
	choose("big")
	ben:act(function(env)
		local record =
			env.game:GetService("ReplicatedStorage").Match.Racers:FindFirstChild(tostring(racer.id))
		equal(record:GetAttribute("Help"), "big", "everybody can see it")
	end)
	equal(ana:ball().cupPull, 0, "not in the middle of a hole")
	check(playUntil(game, phaseIs(game, "HoleResult"), 90), "the hole did not end")
	check(game:reach("Play", 15), "no second hole")
	game:run(1)
	equal(ana:ball().cupPull, 4, "Ana's own ball")
	equal(ben:ball().cupPull, 0, "Ben's ball is not changed")
	equal(ben:hole().sim.sim.entries[racer.id].ball.cupPull, 4, "Ana's ball as Ben sees it")
	-- Less help in the middle of a hole counts from the next tee on, too, and so nobody gets both: the pull and the prize.
	hit()
	choose("none")
	equal(ana:ball().cupPull, 4, "decided with the first hit")
	equal(racer.pull, 4, "what the rewards ask for")
	check(racer.helped, "does not count for world records")
	ben:leave()
	game:run(1)
	ana:controller("State").act("Restart")
	game:run(1)
	equal(ana:ball().cupPull, 0, "a new start is a new tee")
	equal(racer.pull, 0, "without help now")
	check(racer.helped, "but this match has seen help")
	game:finish()
end)

test("a full server: twelve people with all kinds of connections", function()
	local game = shortMatch("Party", { seed = 8, loss = 0.05, jitter = 0.03 })
	for i = 1, 12 do
		game:join(
			`P{i}`,
			{ latency = 0.01 + 0.02 * i, fps = if i % 3 == 0 then 30 else 60, clockSkew = (i - 6) * 0.01 }
		)
		game:run(0.3)
	end
	check(playUntil(game, phaseIs(game, "Podium"), 300, 0.96), "the match did not end")
	game:run(1)
	checkRecords(game)
	game:finish()
end)

test("nonsense from a client changes nothing", function()
	local game = Game.launch({ seed = 6 })
	local eve, ana = game:join("Eve"), game:join("Ana")
	game:run(3)
	eve:act(function(env)
		local remotes = env.game.ReplicatedStorage.Remotes
		local junk = {
			0,
			-1,
			1e308,
			"Vote",
			"",
			true,
			{},
			{ { {} } },
			Vector3.zero,
			buffer.create(0),
			buffer.create(7),
			buffer.fromstring(string.rep("\7", 11)),
		}
		for _, name in
			{
				"Ready",
				"Vote",
				"React",
				"UseItem",
				"Settings",
				"Restart",
				"Reset",
				"Skip",
				"Active",
				"Nothing",
			}
		do
			for _, value in junk do
				remotes.Action:FireServer(name, value)
				env.task.wait(0.05)
			end
			remotes.Action:FireServer(name)
		end
		for _, value in junk do
			remotes.Shot:FireServer(value)
			remotes.Snapshot:FireServer(value)
			remotes.Action:FireServer(value)
			env.task.wait(0.2)
			remotes.Request:InvokeServer(value)
		end
	end)
	game:run(1)
	equal(eve:mine("Strokes"), 0, "no stroke counted")
	check(ana:canShoot(), "Ana plays on")
	-- Several hits in the same moment count once.
	local message = buffer.create(11)
	local tick = ana:hole().sim.sim.clock
	buffer.writeu8(message, 0, 7)
	buffer.writeu8(message, 1, game:state("HoleSerial"))
	buffer.writeu32(message, 2, tick)
	buffer.writeu8(message, 6, 1)
	buffer.writeu16(message, 9, 20000)
	eve:act(function(env)
		for _ = 1, 5 do
			env.game.ReplicatedStorage.Remotes.Shot:FireServer(message)
		end
	end)
	game:run(1)
	equal(eve:mine("Strokes"), 1, "five copies of a shot are one stroke")
	game:finish()
end)

T.finish()
