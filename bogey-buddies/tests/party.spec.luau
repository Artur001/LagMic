-- Bots and party items in the simulated engine. Run from the project root:
--   tools/test_place.sh && rosim tests/party.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local Vector3 = Game.Vector3
local test, check, equal = T.test, T.check, T.equal

local FORWARD = Vector3.new(0, 0, -1)
local FROZEN = 5
local HELPFUL = { spring = true, ice = true, magnet = true, bubble = true }
local NAMES = { "Ana", "Ben", "Cem", "Dia", "Eli", "Fay", "Gus", "Hal", "Ida", "Jo", "Kim", "Lou" }

-- A game in Party mode without bots, unless they are asked for. It starts on hole `hole` of the course, by default a
-- straight lane of 46 studs. `holes`: how many are played.
local function party(options, people)
	local game = Game.launch(options)
	game.server:exec(function(env)
		local Config = env.require(env.game:GetService("ReplicatedStorage").Shared.Config)
		Config.FIRST_MODE = if options.mode then options.mode else "Party"
		Config.BOTS = options.bots == true
		local course = env.require(env.game:GetService("ReplicatedStorage").Content.Courses.clover)
		course.holes[1] = `clover_{options.hole or 7}`
	end)
	local house = game:service("Match").house
	house.holes, house.strokeLimit = options.holes or 9, options.strokes
	local list = {}
	for i = 1, people do
		list[i] = game:join(NAMES[i], { latency = 0.02 + 0.03 * (i % 4), fps = options.fps })
	end
	check(
		game:runUntil(function()
			for _, person in list do
				if not person:canShoot() then
					return false
				end
			end
			return true
		end, 8),
		"not everybody can play"
	)
	game:run(1)
	return game, table.unpack(list)
end

local function racerOf(game, person)
	return game:service("Racers")
		.of(person.client.player and game.server.game.Players:FindFirstChild(person.name))
end

local function serverBall(game, person)
	return game:service("Balls").of(racerOf(game, person))
end

-- Puts something in the pocket and uses it the way the button does.
local function use(game, person, item, yaw)
	local record = racerOf(game, person).record
	record:SetAttribute("Item", item)
	game:run(0.2 + 2 * 0.1)
	equal(person:mine("Item"), item, "what is in the pocket")
	person:controller("State").act("UseItem", yaw or 0)
	game:run(0.3)
	return record:GetAttribute("Item") == ""
end

local function settle(game)
	game:run(0.3) -- a shot needs a moment to arrive
	check(
		game:runUntil(function()
			for _, person in game.people do
				local ball = serverBall(game, person)
				if ball and (ball.state == 1 or ball.state == 2 or ball.state == 3) then
					return false
				end
			end
			return true
		end, 30),
		"the balls never lie still"
	)
	game:run(1)
end

local FIELDS = { "radius", "grip", "bounce", "gravity", "wobble", "cupPull", "bubble" }

-- Everybody sees every ball where the server has it, with the same properties.
local function agree(game)
	for _, person in game.people do
		local hole = person:hole()
		for id, seat in game:service("Balls").hole.server.seats do
			local truth, entry = seat.entry.ball, hole.sim.sim.entries[id]
			check(entry, `{person.name} does not know ball {id}`)
			equal(entry.ball.state, truth.state, `{person.name}: state of ball {id}`)
			local gap = (entry.ball.pos - truth.pos).Magnitude
			check(gap < 0.03, `{person.name} sees ball {id} {gap} studs from where it is`)
			for _, field in FIELDS do
				check(
					math.abs(entry.ball[field] - truth[field]) < 1e-3,
					`{person.name}: {field} of ball {id} is {entry.ball[field]}, not {truth[field]}`
				)
			end
		end
	end
end

local USUAL = { radius = 0.5, grip = 1, bounce = 1, gravity = 1, wobble = 0, cupPull = 0, bubble = 0 }

local function checkUsual(game, person)
	local ball = serverBall(game, person)
	for field, value in USUAL do
		if ball then
			equal(ball[field], value, `{field} of {person.name}'s ball`)
		end
	end
end

-- Everybody has played once; then the balls lie side by side, so that they do not bump into each other.
local function firstHits(game)
	for index, person in game.people do
		check(person:shoot(FORWARD, 0.12), `{person.name} cannot hit`)
		game:run(0.3)
		local spot = Vector3.new((index - 2) * 2.5, 0.51, -8)
		game:service("Balls").act(racerOf(game, person), "Place", { pos = spot })
	end
	settle(game)
end

test("everybody starts a hole with an item, and Classic has none", function()
	local game, ana, ben = party({ seed = 1 }, 2)
	check(ana:mine("Item") ~= "" and ben:mine("Item") ~= "", "empty pockets")
	game:finish()

	local plain, cem = party({ seed = 1, mode = "Classic" }, 1)
	equal(cem:mine("Item"), "", "an item in Classic")
	equal(#plain.server.game.ReplicatedStorage.Match.Field:GetChildren(), 0, "boxes in Classic")
	racerOf(plain, cem).record:SetAttribute("Item", "spring")
	cem:controller("State").act("UseItem", 0)
	plain:run(0.5)
	equal(cem:mine("Item"), "spring", "an item was used in Classic")
	plain:finish()
end)

test("spring: hops off the ground, costs no stroke, not before the first hit", function()
	local game, ana = party({ seed = 2 }, 2)
	check(not use(game, ana, "spring"), "used on the tee")
	equal(ana:mine("Item"), "spring", "the item stays in the pocket")
	firstHits(game)
	local before = serverBall(game, ana).pos
	check(use(game, ana, "spring", 0), "not used")
	check(serverBall(game, ana).pos.Y > before.Y + 1, "it did not hop")
	settle(game)
	local way = serverBall(game, ana).pos - before
	check(way.Z < -4 and math.abs(way.X) < 1, `hopped the wrong way: {way}`)
	equal(ana:mine("Strokes"), 1, "strokes")
	-- in motion
	check(ana:shoot(FORWARD, 0.2), "cannot shoot after the hop")
	check(use(game, ana, "spring", 0), "not used while rolling")
	settle(game)
	agree(game)
	checkUsual(game, ana)
	game:finish()
end)

test("ice: stops a rolling ball, which can be hit from there", function()
	local game, ana = party({ seed = 3 }, 2)
	check(not use(game, ana, "ice"), "froze a ball that lies still")
	firstHits(game)
	racerOf(game, ana).record:SetAttribute("Item", "ice")
	game:run(0.3)
	check(ana:shoot(FORWARD, 0.4), "cannot shoot")
	game:run(0.15)
	ana:controller("State").act("UseItem", 0)
	game:run(0.5)
	equal(serverBall(game, ana).state, FROZEN, "state")
	agree(game)
	local spot = serverBall(game, ana).pos
	game:run(1)
	equal(serverBall(game, ana).pos, spot, "a frozen ball moves")
	check(ana:shoot(FORWARD, 0.1), "cannot shoot a frozen ball")
	game:run(0.5)
	equal(ana:mine("Strokes"), 3, "strokes")
	settle(game)
	agree(game)
	game:finish()
end)

test("magnet, bubble and goo: end by themselves", function()
	local game, ana, ben = party({ seed = 4 }, 3)
	check(use(game, ana, "magnet"), "magnet")
	check(serverBall(game, ana).cupPull > 5, "no pull")
	check(use(game, ben, "bubble"), "bubble")
	equal(serverBall(game, ben).bubble, 1, "bubble")
	game:run(3)
	check(serverBall(game, ana).cupPull > 5, "the magnet waits for the shot")
	firstHits(game)
	checkUsual(game, ana)
	equal(serverBall(game, ben).bubble, 1, "a bubble lasts until it is needed")
	check(not use(game, ben, "bubble"), "a second bubble")
	agree(game)

	check(use(game, ana, "goo"), "goo")
	local field = game.server.game.ReplicatedStorage.Match.Field
	local function puddles()
		local count = 0
		for _, thing in field:GetChildren() do
			count += if thing:GetAttribute("Kind") == "Goo" then 1 else 0
		end
		return count
	end
	check(ana:shoot(FORWARD, 0.4), "cannot shoot")
	settle(game)
	check(puddles() > 0 and puddles() <= 5, `{puddles()} puddles`)
	local late = game:join("Late")
	game:run(4)
	local copy = late.client.game.ReplicatedStorage.Match.Field
	equal(#copy:GetChildren(), #field:GetChildren(), "what a late joiner sees")
	game:run(26)
	equal(puddles(), 0, "puddles that never dry")
	agree(game)
	game:finish()
end)

test("a bubble brings a lost ball back to the lane", function()
	local game, ana, ben = party({ seed = 11 }, 2)
	firstHits(game)
	check(use(game, ana, "bubble"), "bubble")
	local Balls = game:service("Balls")
	local lost = { [ana] = false, [ben] = false }
	for person in lost do
		-- beside the lane, on its way down
		Balls.act(
			racerOf(game, person),
			"Place",
			{ pos = Vector3.new(9, 1, if person == ana then -20 else -26) }
		)
		Balls.act(racerOf(game, person), "Push", { yaw = 49152, power = 6 })
	end
	for _ = 1, 90 do
		game:run(1 / 30)
		for person in lost do
			lost[person] = lost[person] or serverBall(game, person).state == 2
		end
	end
	check(lost[ben], "this test needs a ball that gets lost")
	check(not lost[ana], "the bubble did not help")
	settle(game)
	local pos = serverBall(game, ana).pos
	check(math.abs(pos.X) < 5 and pos.Y > 0.3, `it came back to {pos}`)
	checkUsual(game, ana)
	agree(game)
	game:finish()
end)

test("goo slows others down for a moment", function()
	local game, ana, ben = party({ seed = 5 }, 2)
	firstHits(game)
	local Field = game.server:exec(function(env)
		return env.require(env.game:GetService("ServerScriptService").Server.Services.Items.Field)
	end)
	local Vector = Vector3.new
	local spot = serverBall(game, ben).pos + Vector(0, -0.5, -4)
	Field.addGoo(spot, Vector(0, 1, 0), racerOf(game, ana).id, math.huge)
	game:run(0.5)
	check(ben:shoot(FORWARD, 0.35), "cannot shoot")
	local most = 1
	for _ = 1, 40 do
		game:run(1 / 60)
		most = math.max(most, serverBall(game, ben).grip)
	end
	check(most > 1.5, "nothing sticks")
	settle(game)
	checkUsual(game, ben)
	agree(game)
	game:finish()
end)

test("shape swap and gust: only for those who have played", function()
	local game, ana, ben, cem = party({ seed = 6 }, 3)
	check(not use(game, ana, "shape"), "swapped somebody on the tee")
	firstHits(game)
	check(use(game, ana, "shape"), "shape")
	game:run(0.5)
	local a, b, c = serverBall(game, ana), serverBall(game, ben), serverBall(game, cem)
	equal(a.wobble, 0, "swapped the own ball")
	check((b.wobble > 0) ~= (c.wobble > 0), "exactly one other ball changes its shape")
	local victim = if b.wobble > 0 then ben else cem
	agree(game)
	check(victim:shoot(FORWARD, 0.25), "cannot shoot a star")
	settle(game)
	checkUsual(game, victim)

	game:run(5)
	racerOf(game, ana).record:SetAttribute("Item", "gust")
	game:run(0.3)
	check(ben:shoot(FORWARD, 0.25), "cannot shoot")
	ana:controller("State").act("UseItem", 49152) -- towards +X
	local side = 0
	for _ = 1, 30 do
		game:run(1 / 30)
		side = math.max(side, serverBall(game, ben).vel.X)
	end
	check(side > 2, `the wind has no effect: {side}`)
	settle(game)
	agree(game)
	for _, person in { ana, ben, cem } do
		equal(
			person:mine("Strokes"),
			if person == victim or person == ben
				then (if victim == ben and person == ben then 3 else 2)
				else 1,
			`strokes of {person.name}`
		)
	end
	game:finish()
end)

test("an item box is picked up, comes back, and refuses full pockets", function()
	local game, ana = party({ seed = 7 }, 2)
	local field = game.server.game.ReplicatedStorage.Match.Field
	local boxes = field:GetChildren()
	check(#boxes >= 1 and #boxes <= 3, `{#boxes} boxes`)
	firstHits(game)
	local box = boxes[1]
	local record = racerOf(game, ana).record
	local function rollOver()
		local Balls = game:service("Balls")
		Balls.act(racerOf(game, ana), "Place", { pos = box:GetAttribute("Pos") + Vector3.new(0, 0.51, 4) })
		game:run(0.6)
		check(ana:shoot(FORWARD, 0.2), "cannot shoot")
		game:run(1)
	end
	record:SetAttribute("Item", "goo")
	rollOver()
	equal(box:GetAttribute("Open"), true, "a full pocket took a box")
	record:SetAttribute("Item", "")
	settle(game)
	rollOver()
	equal(box:GetAttribute("Open"), false, "the box is still there")
	check(record:GetAttribute("Item") ~= "", "nothing in the pocket")
	game:run(6.5)
	equal(box:GetAttribute("Open"), true, "the box never comes back")
	game:finish()
end)

test("a shot counts although an item touches the ball in the same moment", function()
	local game, ana = party({ seed = 12, strokes = 30 }, 2)
	firstHits(game)
	local racer = racerOf(game, ana)
	for number = 1, 12 do
		check(
			ana:shoot(if number % 2 == 0 then FORWARD else Vector3.new(0, 0, 1), 0.1),
			`shot {number}: cannot shoot`
		)
		-- The shot arrives at some point during these frames.
		for _ = 1, 6 do
			game:run(0.011 + number * 0.001)
			game:service("Balls").act(racer, "Set", { field = "bubble", value = 1 })
		end
		settle(game)
		equal(ana:mine("Strokes"), 1 + number, "strokes")
	end
	agree(game)
	game:finish()
end)

test("nonsense from a client does nothing", function()
	local game, ana = party({ seed = 8 }, 1)
	firstHits(game)
	local record = racerOf(game, ana).record
	local spot = serverBall(game, ana).pos
	for _, argument in { "no", 0 / 0, -1, 1e9, math.huge, {} } do
		record:SetAttribute("Item", "spring")
		ana:controller("State").act("UseItem", argument)
		game:run(0.4)
	end
	ana:controller("State").act("UseItem")
	game:run(0.4)
	equal(record:GetAttribute("Item"), "spring", "pocket")
	record:SetAttribute("Item", "rocket")
	ana:controller("State").act("UseItem", 0)
	game:run(0.4)
	equal(serverBall(game, ana).pos, spot, "the ball moved")
	game:finish()
end)

test("bots join somebody who is alone and leave when another person comes", function()
	local game, ana = party({ seed = 9, bots = true, mode = "Classic" }, 1)
	local racers = game.server.game.ReplicatedStorage.Match.Racers
	check(
		game:runUntil(function()
			return #racers:GetChildren() == 3
		end, 15),
		"no bots"
	)
	local names = {}
	for _, record in racers:GetChildren() do
		local bot = record:GetAttribute("Bot")
		equal(bot, record:GetAttribute("UserId") == 0, "marked as a bot")
		check(not names[record:GetAttribute("DisplayName")], "two with the same name")
		names[record:GetAttribute("DisplayName")] = true
	end
	check(
		game:runUntil(function()
			for _, record in racers:GetChildren() do
				if record:GetAttribute("Bot") and record:GetAttribute("Strokes") > 0 then
					return true
				end
			end
			return false
		end, 20),
		"the bots do not play"
	)
	equal(game:state("PhaseEnds"), 0, "a clock although there is only one person")
	local ben = game:join("Ben")
	game:run(1)
	equal(#racers:GetChildren(), 4, "the bots finish the hole first")
	for _ = 1, 200 do
		ana:putt()
		ben:putt()
		game:run(0.3)
		if game:state("HoleNumber") == 2 and game:state("Phase") == "Play" then
			break
		end
	end
	equal(game:state("HoleNumber"), 2, "hole")
	equal(#racers:GetChildren(), 2, "the bots are still here")
	ben:leave()
	check(
		game:runUntil(function()
			return #racers:GetChildren() == 3
		end, 20),
		"the bots do not come back"
	)
	game:finish()
end)

-- The robots of a game: name to Skill.effort (0 is the gentle kind), and how often they have hit together.
local function robots(game)
	local list = game.server:exec(function(env)
		return env.require(env.game:GetService("ReplicatedStorage").Shared.Bot.Personalities).list
	end)
	local found, count, strokes = {}, 0, 0
	for _, racer in game:service("Racers").list do
		if not racer.player then
			count += 1
			strokes += racer.strokes
			for _, personality in list do
				if personality.name == racer.name then
					found[racer.name] = personality.skill.effort
				end
			end
		end
	end
	return found, count, strokes
end

local function waitForRobots(game, wanted, seconds)
	check(
		game:runUntil(function()
			return select(2, robots(game)) == wanted
		end, seconds),
		`{select(2, robots(game))} robots instead of {wanted}`
	)
end

local function holeClock(game)
	return game.server.workspace:GetServerTimeNow() - game:state("HoleEpoch")
end

test("robots let a beginner go first, but not for ever", function()
	local game, ana = party({ seed = 21, bots = true, mode = "Classic" }, 1)
	waitForRobots(game, 2, 12)
	for name, effort in robots(game) do
		equal(effort, 0, `{name} is too good for a beginner`)
	end
	game:runUntil(function()
		return holeClock(game) > 11.8
	end, 12)
	equal(select(3, robots(game)), 0, "strokes before Ana has begun")
	check(
		game:runUntil(function()
			return select(3, robots(game)) > 0
		end, 12),
		"the robots wait for ever"
	)
	-- On the next hole Ana begins early, and so do they.
	for _ = 1, 100 do
		if game:state("HoleNumber") == 2 and game:state("Phase") == "Play" then
			break
		end
		ana:putt()
		game:run(0.4)
	end
	check(
		game:runUntil(function()
			return ana:mine("Status") == "Playing" and ana:canShoot()
		end, 8),
		"Ana cannot play the second hole"
	)
	ana:shoot(FORWARD, 0.1)
	check(
		game:runUntil(function()
			return select(3, robots(game)) > 0
		end, 11.5 - holeClock(game)),
		"the robots do not follow"
	)
	game:finish()
end)

test("whoever loses alone against robots gets gentle ones", function()
	local game, ana = party({ seed = 22, bots = true, mode = "Classic", holes = 1 }, 1)
	-- Somebody who has played for a while meets good ones, too.
	local Bots = game:service("Bots")
	equal(Bots.strongest(), -1, "the first match of all is an easy one")
	racerOf(game, ana).record:SetAttribute("Level", 12)
	local strongest = 0
	for match = 1, 3 do
		equal(Bots.strongest(), ({ 2, 0, -1 })[match], `match {match}`)
		waitForRobots(game, 2, 15)
		for name, effort in robots(game) do
			strongest = math.max(strongest, effort)
			check(match == 1 or effort == 0, `{name} comes after a lost match`)
		end
		if match < 3 then
			ana:controller("State").act("Skip") -- costs the maximum
			game:run(0.5)
			if ana:mine("Status") ~= "Skipped" then
				game:run(1)
			end
			check(game:reach("Podium", 60), "no podium")
			check((ana:mine("Place") or 0) > 1, "Ana should have lost")
			check(game:reach("Play", 40), "no further match")
			racerOf(game, ana).record:SetAttribute("Level", 12)
			game:run(1)
		end
	end
	check(strongest > 0, "the first ones were gentle already")
	game:finish()
end)

test("robots in a private room: with friends, as many as fit, gone when the host says so", function()
	local game, ana, ben = party({ seed = 23, mode = "Classic" }, 2)
	local house, Bots = game:service("Match").house, game:service("Bots")
	equal(Bots.wanted(), 0, "nobody asked for robots")
	house.bots = true
	waitForRobots(game, 2, 12)
	equal(game:service("Racers").people(), 2, "two friends and two robots")
	-- Room for one only.
	game.server:exec(function(env)
		env.require(env.game:GetService("ReplicatedStorage").Shared.Config).MAX_PLAYERS = 3
	end)
	equal(Bots.wanted(), 1, "as many as fit")
	house.bots = false
	equal(Bots.wanted(), 0, "the host does not want them any more")
	for _ = 1, 200 do
		if game:state("HoleNumber") == 2 then
			break
		end
		ana:putt()
		ben:putt()
		game:run(0.4)
	end
	waitForRobots(game, 0, 5)
	game:finish()
end)

test("whoever is last gets a second item, the others do not", function()
	local game, ana, ben = party({ seed = 24, hole = 7 }, 2)
	local first = ben:mine("Item")
	racerOf(game, ben).record:SetAttribute("Item", "") -- as if he had used it
	-- Ana finishes, Ben gives up on this hole: he plays past the limit.
	for _ = 1, 200 do
		if game:state("HoleNumber") == 2 and game:state("Phase") == "Play" then
			break
		end
		ana:putt()
		if ben:canShoot() then
			ben:shoot(Vector3.new(1, 0, 0), 0.03)
		end
		game:run(0.4)
	end
	equal(game:state("HoleNumber"), 2, "hole")
	game:run(1)
	equal(ben:mine("Place"), 2, "Ben is last")
	if first ~= "magnet" then
		equal(ben:mine("Item"), "magnet", "far behind he finds what helps most")
	end
	for _, person in { ana, ben } do
		check(person:mine("Item") ~= "", `{person.name} starts with an item`)
		check(use(game, person, "magnet"), `{person.name} cannot use it`)
	end
	game:run(7)
	check(HELPFUL[ben:mine("Item")], `Ben gets another one that helps, not "{ben:mine("Item")}"`)
	equal(ana:mine("Item"), "", "Ana does not")
	check(use(game, ben, "magnet"), "the second one works as well")
	game:run(7)
	equal(ben:mine("Item"), "", "but not a third")
	game:finish()
end)

test("a Party match with twelve people who use everything", function()
	local game = party({ seed = 10, hole = 9, holes = 3, fps = 20 }, 12)
	local match = game.server.game.ReplicatedStorage.Match
	local used, turn = {}, 0
	local finish = game.session.now + 3 * 120
	local checked = 0
	while game:state("Phase") ~= "Podium" and game.session.now < finish do
		game:run(0.25)
		turn += 1
		for index, person in game.people do
			if (turn + index) % 5 == 0 then
				local item = person:mine("Item")
				if item ~= "" and person:mine("Status") == "Playing" then
					used[item] = (used[item] or 0) + 1
					person:controller("State").act("UseItem", (turn * 7919 + index * 104729) % 65536)
				end
			end
			if (turn + index) % 3 == 0 then
				person:putt(0.8)
			end
		end
		if game:state("Phase") == "HoleResult" and checked < game:state("HoleNumber") then
			checked = game:state("HoleNumber")
			for _, racer in game:service("Racers").list do
				equal(racer.strokes, racer.record:GetAttribute("Strokes"), "strokes")
				local score = racer.holes[checked]
				check(
					score.strokes >= 1,
					`{racer.name} finished hole {checked} without a stroke: {score.outcome}`
				)
			end
		end
	end
	equal(match:GetAttribute("Phase"), "Podium", "phase")
	equal(checked, 3, "holes")
	for _, id in { "spring", "ice", "magnet", "bubble", "goo", "shape", "gust" } do
		check((used[id] or 0) > 0, `nobody ever had {id}`)
	end
	game:finish()
end)

T.finish()
