-- Coins, medals, missions, gifts and leaderboards in the simulated engine. Run from the project root:
--   tools/test_place.sh && rosim tests/progress.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Kit = load("tests/progress_kit.luau")
local test, check, equal = T.test, T.check, T.equal
local launch, join, last, toasted, request, act =
	Kit.launch, Kit.join, Kit.last, Kit.toasted, Kit.request, Kit.act
local profileOf, change, waitLoaded, stored = Kit.profileOf, Kit.change, Kit.waitLoaded, Kit.stored

local function shared(game, name)
	return game.server:exec(function(env)
		return env.require(env.game:GetService("ReplicatedStorage").Shared[name])
	end)
end

local function racerOf(person)
	local _, player = profileOf(person)
	return person.game:service("Racers").of(player)
end

local function set(person, attribute, value)
	racerOf(person).record:SetAttribute(attribute, value)
end

-- Holes of this match that somebody finished. The robot players run into an obstacle now and then.
local function sunk(person)
	local _, count = string.gsub(racerOf(person).record:GetAttribute("Card"), "H", "")
	return count
end

-- Everybody who is awake plays until the phase begins.
local function playUntil(game, phase, timeout)
	local finish = game.session.now + (timeout or 900)
	while game:state("Phase") ~= phase do
		if game.session.now > finish then
			return false
		end
		game:run(0.25)
		for _, person in game.people do
			if not person.asleep then
				person:putt(person.care)
			end
		end
	end
	return true
end

-- Gives somebody these missions as the ones of today.
local function giveMissions(person, ...)
	local Missions = shared(person.game, "Missions")
	local ids = { ... }
	change(person, function(profile)
		local list = {}
		for index, id in ids do
			list[index] = { id = id, goal = Missions.get(id).goal, progress = 0, claimed = false }
		end
		profile.missions = { day = Missions.today(), list = list }
	end)
end

local function report(game, racer, strokes, outcome)
	game.server:exec(function()
		game:service("Match").finished:fire(racer, 1, {
			outcome = outcome or "Holed",
			strokes = strokes,
			score = strokes,
		})
	end)
end

test("the missions of all days", function()
	local game = launch()
	local Missions = shared(game, "Missions")
	local used, total = {}, 0
	local before = {}
	for day = 20000, 20800 do
		local picks = Missions.ofDay(day)
		equal(#picks, 3, "three per day")
		equal(picks[1].kind, "easy", "an easy one first")
		equal(picks[2].kind, "skill", "then skill")
		equal(picks[3].kind, "adventure", "then an adventure")
		local now, counts = {}, {}
		for _, pick in picks do
			check(not before[pick.id], `{pick.id} two days in a row`)
			check(not counts[pick.counts], `{pick.counts} twice on day {day}`)
			now[pick.id], counts[pick.counts] = true, true
			if not used[pick.id] then
				used[pick.id] = true
				total += 1
			end
			check(#pick.text <= 52, `"{pick.text}" is too long`)
		end
		before = now
	end
	check(total >= 30, `only {total} different missions`)
end)

test("a round alone: coins, medal, missions, and again tomorrow", function()
	local game = launch({ studio = false })
	local ana = join(game, "Ana", { userId = 501 })
	waitLoaded(ana)
	giveMissions(ana, "holes6", "clean3", "medal1")
	check(playUntil(game, "Podium"), "the match ends")
	game:run(0.5)
	local profile = profileOf(ana)
	equal(profile.stats.holes, sunk(ana), "holes")
	equal(profile.stats.matches, 1, "matches")
	equal(profile.stats.wins, 0, "nobody was beaten")
	local best = profile.best.clover
	check(best and best.medal ~= "", "a medal")
	local reward = last(ana, "Reward")
	equal(reward.medal, best.medal, "medal in the message")
	equal(reward.reasons[1].text, "Match finished", "first reason")
	local sum = 0
	for _, reason in reward.reasons do
		sum += reason.coins
	end
	equal(sum, reward.coins, "the reasons add up")
	equal(#ana.news.Reward, 10, "one message per hole and one for the match")
	local got = 0
	for _, entry in ana.news.Reward do
		got += entry.coins
	end
	equal(profile.coins, 100 + got, "all coins")
	check(got > 150 and got < 1200, `a sensible amount: {got}`)
	check(profile.missions.list[1].progress == 6 and toasted(ana, "Mission done!"), "mission done")

	local ok, coins = request(ana, "ClaimMission", 1)
	check(ok and coins == 40, "collected")
	equal(profileOf(ana).coins >= 140 + got, true, "paid")
	check(not request(ana, "ClaimMission", 1), "only once")
	for _, bad in { 0, 4, 1.5, "1", {}, false } do
		check(not request(ana, "ClaimMission", bad), "bad number")
	end
	check(request(ana, "ClaimMission", 3), "the medal counts")
	giveMissions(ana, "vote2", "clean3", "medal1")
	act(ana, "Vote", 1)
	game:run(0.5)
	equal(profileOf(ana).missions.list[1].progress, 0, "it counts matches, not votes")

	-- Two days later, with a finished mission that was not collected.
	change(ana, function(mine)
		mine.missions.list[2].progress = mine.missions.list[2].goal
		mine.missions.day -= 2
		mine.lastDay -= 2
	end)
	local before = profileOf(ana).coins
	ana:leave()
	game:run(3)
	ana = join(game, "Ana", { userId = 501 })
	waitLoaded(ana)
	game:run(8)
	profile = profileOf(ana)
	equal(profile.missions.day, shared(game, "Missions").today(), "new missions")
	equal(profile.missions.list[2].progress, 0, "at the start")
	equal(profile.streak, 2, "second day")
	equal(profile.coins, before + 70 + 40, "missed coins and the gift")
	check(toasted(ana, "gift for day 2"), "says so")
	game:finish()
end)

test("three people: places, friends, leaderboards", function()
	local game = launch({ studio = false, seed = 4 })
	local ana = join(game, "Ana", { userId = 511, friends = { 512 } })
	local ben = join(game, "Ben", { userId = 512, friends = { 511 }, care = 1 })
	local cem = join(game, "Cem", { userId = 513 })
	ben.care, cem.care = 0.8, 0.6
	waitLoaded(ana)
	waitLoaded(ben)
	waitLoaded(cem)
	set(ana, "FriendsHere", 1)
	set(ben, "FriendsHere", 1)
	giveMissions(ana, "match1", "far2", "friend1")
	check(playUntil(game, "Podium"), "the match ends")
	game:run(1)
	local wins = 0
	for _, person in { ana, ben, cem } do
		local place = racerOf(person).record:GetAttribute("Place")
		local ending = if place == 1 then "st" elseif place == 2 then "nd" else "rd"
		equal(last(person, "Reward").reasons[1].text, `{place}{ending} place`, person.name)
		wins += profileOf(person).stats.wins
	end
	check(wins >= 1, "somebody won")
	equal(last(ana, "Reward").reasons[2].text, "Playing with friends", "bonus")
	equal(profileOf(ana).stats.friendMatches, 1, "with a friend")
	equal(profileOf(cem).stats.friendMatches, 0, "without")
	equal(profileOf(ana).missions.list[3].progress, 1, "friend mission")

	-- In the leaderboards some seconds later.
	game:run(15)
	for _, name in { "Coins", "CoinsWeek" } do
		local ok, board = request(ana, "Board", name)
		check(ok, `{name}: {board}`)
		equal(#board.rows, 3, `{name} rows`)
		check(board.rows[1].value >= board.rows[2].value and board.rows[1].place == 1, "sorted")
		equal(
			board.rows[1].name,
			game.server.game.Players:GetPlayerByUserId(board.rows[1].userId).Name,
			"name"
		)
		check(board.me and board.me.value > 100, "me")
	end
	local ok, winners = request(ben, "Board", "Wins")
	check(ok and #winners.rows == wins, "winners")
	local _, friends = request(ana, "Board", "Friends")
	equal(friends.course, "clover", "course")
	equal(#friends.rows, 2, "Ana and Ben, not Cem")
	check(friends.rows[1].value <= friends.rows[2].value, "fewest strokes first")
	local _, other = request(ana, "Board", "Friends", "cove")
	equal(#other.rows, 0, "nobody was there yet")
	for _, bad in { "Losers", "", "Week", "FriendsWeek", 5, {} } do
		check(not request(ana, "Board", bad), "unknown board")
	end

	-- When the stores fail, the last answer is still good; an unknown board says that it is not available.
	game:run(61)
	game.session.options.dataStore = { fail = true }
	check(request(ana, "Board", "Coins"), "from memory")
	local fine, reason = request(ana, "Board", "AcesWeek")
	check(not fine and string.find(reason, "not available"), "an honest answer")
	game.session.options.dataStore = nil
	game:run(16)
	check(request(ana, "Board", "AcesWeek"), "and works again")
	game:finish()
end)

-- Every friend whose result is read counts against the limits of the data stores (the simulator warns when they are hit).
test("the board of friends with a hundred and fifty friends, on every course", function()
	local people, friends = {}, {}
	for index = 1, 150 do
		friends[index] = 7000 + index
		people[friends[index]] = { name = `Friend{index}`, hasPlayed = index % 2 == 0 }
	end
	local game = launch({ studio = false, people = people })
	local ana = join(game, "Ana", { userId = 514, friends = friends })
	waitLoaded(ana)
	game.server:exec(function(env)
		local store = env.game:GetService("DataStoreService"):GetOrderedDataStore(
			`{env.require(env.game:GetService("ReplicatedStorage").Shared.Config).LEADERBOARD_STORE}_Best_clover`
		)
		env.task.spawn(function()
			store:SetAsync("7002", 24)
			store:SetAsync("7008", 21)
		end)
	end)
	game:run(5)
	local courses = game.server:exec(function(env)
		return env.require(env.game:GetService("ReplicatedStorage").Shared.Content).courses()
	end)
	for index = 1, 5 do -- a test place has fewer courses than the game
		local course = courses[(index - 1) % #courses + 1].id
		local ok, board = request(ana, "Board", "Friends", course)
		check(ok, `{course}: {board}`)
		equal(board.course, course)
		equal(#board.rows, if course == "clover" then 2 else 0, course)
		if course == "clover" then
			equal(board.rows[1].name, "Friend8", "the best")
		end
		game:run(3)
	end
	game:finish()
end)

test("somebody with a lot of help earns, but not for the leaderboards", function()
	local game = launch({ studio = false })
	local kid = join(game, "Kid", { userId = 521 })
	waitLoaded(kid)
	act(kid, "Settings", { help = "big" })
	check(playUntil(game, "Podium"), "the match ends")
	game:run(10)
	check(profileOf(kid).best.clover.medal ~= "", "medal")
	equal(profileOf(kid).stats.holes, sunk(kid), "holes")
	local _, board = request(kid, "Board", "Coins")
	equal(#board.rows, 0, "leaderboard")
	local _, friends = request(kid, "Board", "Friends", "clover")
	equal(#friends.rows, 0, "best rounds")
	game:finish()
end)

test("playing without help pays a little more, and bold lines give stamps once", function()
	local game = launch({ studio = false })
	local ana = join(game, "Ana", { userId = 551 })
	waitLoaded(ana)
	set(ana, "Help", "none")
	local Mastery = shared(game, "Mastery")
	-- One stamp is missing in this course.
	change(ana, function(profile)
		profile.stamps = { clover = 2 ^ Mastery.HOLES - 2 }
	end)
	check(playUntil(game, "HoleResult"), "hole 1")
	game:run(0.5)
	local reward, texts = last(ana, "Reward"), {}
	for _, reason in reward.reasons do
		texts[reason.text] = reason.coins
	end
	check(texts["Without help"] and texts["Without help"] >= 1, "coins for playing without help")
	local profile = profileOf(ana)
	local card = racerOf(ana).holes[1]
	local target = game.server:exec(function(env)
		local Content = env.require(env.game:GetService("ReplicatedStorage").Shared.Content)
		return Mastery.target(Content.hole(Content.course("clover").holes[1]))
	end)
	local bold = card.outcome == "Holed" and card.score <= target
	equal(profile.stamps.clover, if bold then 511 else 510, "stamps")
	equal(texts["Bold line"], if bold then 25 else nil, "coins for the stamp")
	equal(profile.stats.boldCourses, if bold then 1 else 0, "whole courses")
	game:finish()
end)

test("saved stamps and new settings come back, nonsense does not", function()
	local game = launch({ studio = false })
	local Clean = game:service("Data")
		and game.server:exec(function(env)
			return env.require(env.game:GetService("ServerScriptService").Server.Services.Data.Clean)
		end)
	local profile = Clean.profile({
		stamps = { clover = 7, cove = 9999, manor = "x", ["bad key!"] = 3 },
		settings = { captions = true, ghost = "yes", refusals = 7 },
	})
	equal(profile.stamps.clover, 7, "clover")
	equal(profile.stamps.cove, 511, "cove")
	equal(profile.stamps.manor, nil, "manor")
	equal(profile.stamps["bad key!"], nil, "bad key")
	equal(profile.settings.captions, true, "captions")
	equal(profile.settings.ghost, false, "ghost")
	equal(profile.settings.refusals, 2, "refusals")
	equal(next(Clean.profile({ stamps = 5 }).stamps), nil, "damaged")
	game:finish()
end)

test("a private server pays, but not for the leaderboards", function()
	local game = launch({ studio = false, privateServerId = "secret", privateServerOwnerId = 531 })
	local ana = join(game, "Ana", { userId = 531 })
	waitLoaded(ana)
	check(playUntil(game, "Podium"), "the match ends")
	game:run(8)
	check(profileOf(ana).coins > 200, "coins")
	local _, board = request(ana, "Board", "Coins")
	equal(#board.rows, 0, "leaderboard")
	local _, friends = request(ana, "Board", "Friends", "clover")
	equal(#friends.rows, 1, "friends may compare")
	game:finish()
end)

test("starting a hole again does not make a medal cheaper", function()
	local game = launch({ studio = false })
	local ana = join(game, "Ana", { userId = 541 })
	waitLoaded(ana)
	check(
		game:runUntil(function()
			return ana:canShoot()
		end, 10),
		"ready"
	)
	for _ = 1, 3 do
		ana:shoot(Kit.Vector3.new(1, 0, 0), 0.1)
		game:runUntil(function()
			return ana:canShoot()
		end, 10)
		act(ana, "Restart")
		game:run(0.5)
	end
	-- A lost connection does not wash them away either, as long as somebody is there and the match goes on.
	local ben = join(game, "Ben", { userId = 542 })
	waitLoaded(ben)
	ana:leave()
	game:run(6)
	ana = join(game, "Ana", { userId = 541 })
	waitLoaded(ana)
	check(playUntil(game, "HoleResult"), "hole 1")
	check(playUntil(game, "Podium"), "the match ends")
	game:run(0.5)
	local total = racerOf(ana).record:GetAttribute("Total")
	equal(profileOf(ana).best.clover.strokes, total + 3, "all hits count")
	equal(profileOf(ana).stats.strokes, total + 3, "in the numbers, too")
	game:finish()
end)

test("a round with a hole that was cut short gets no medal, a golden hole counts what was hit", function()
	for _, case in { { mode = "Classic", cut = true }, { mode = "Party", cut = false } } do
		local game = launch({ studio = false })
		game.server:exec(function(env)
			env.require(env.game:GetService("ReplicatedStorage").Shared.Config).FIRST_MODE = case.mode
		end)
		local ana, ben = join(game, "Ana"), join(game, "Ben")
		waitLoaded(ana)
		check(game:reach("Play", 10), "no match")
		local Match, racer = game:service("Match"), racerOf(ana)
		local total, strokes = 0, 0
		game.server:exec(function(env)
			local Shared = env.game:GetService("ReplicatedStorage").Shared
			local Content, Rules = env.require(Shared.Content), env.require(Shared.Rules)
			local setup = Match.setup()
			for number, id in setup.holes do
				local par = Content.hole(id).par
				local weight = if Rules.golden(Match.mode(), number, #setup.holes) then 2 else 1
				equal(
					weight,
					if case.mode == "Party" and number == 9 then 2 else 1,
					"the last hole of a party"
				)
				racer.holes[number] = {
					outcome = if case.cut and number == 4 then "Cut" else "Holed",
					strokes = par,
					score = par * weight,
				}
				racerOf(ben).holes[number] =
					{ outcome = "Holed", strokes = par + 1, score = (par + 1) * weight }
				strokes += par
				total += par * weight
			end
			Match.matchEnded:fire({
				{ racer = racer, place = 1, total = total, strokes = strokes, holesPlayed = 9 },
				{ racer = racerOf(ben), place = 2, total = total + 9, strokes = strokes, holesPlayed = 9 },
			}, setup)
		end)
		game:run(0.5)
		local best = profileOf(ana).best.clover
		if case.cut then
			equal(best, nil, "a medal for eight holes")
		else
			equal(best and best.strokes, strokes, "the best round counts real strokes")
			equal(best.medal, "silver", "a round at par")
		end
		equal(profileOf(ana).stats.wins, 1, "it was a match, though")
		game:finish()
	end
end)

-- The end of a match in which everybody hit par on every hole and hole 4 ended like this.
local function endMatch(game, people, fourth)
	game.server:exec(function(env)
		local Content = env.require(env.game:GetService("ReplicatedStorage").Shared.Content)
		local Match = game:service("Match")
		local setup, results = Match.setup(), {}
		for place, person in people do
			local racer, total = racerOf(person), 0
			for number, id in setup.holes do
				local par = Content.hole(id).par
				racer.holes[number] =
					{ outcome = if number == 4 then fourth else "Holed", strokes = par, score = par }
				total += par
			end
			table.insert(
				results,
				{ racer = racer, place = place, total = total, strokes = total, holesPlayed = 9 }
			)
		end
		Match.matchEnded:fire(results, setup)
	end)
	game:run(1)
end

local BADGES = { clover = 101, frost = 102, friends = 106 }

-- The badges on somebody's Roblox profile.
local function badgesOf(person)
	local owned
	person.game.server:exec(function(env)
		env.task.spawn(function()
			local list = {}
			for _, id in BADGES do
				table.insert(list, id)
			end
			owned = {}
			for _, badge in env.game:GetService("BadgeService"):GetUserBadgesAsync(person.userId, list) do
				table.insert(owned, badge.BadgeId)
			end
			table.sort(owned)
		end)
	end)
	person.game:run(1)
	return table.concat(owned, " ")
end

test("cloth patches: once for every course and for company, and as badges on the Roblox profile", function()
	local game = launch({ studio = false })
	local known = shared(game, "Config").BADGES
	for name, id in BADGES do
		equal(known[name], 0, "nothing is given away before the owner made the badges")
		known[name] = id
	end
	-- Ana was here before there were any badges.
	stored(game, 551, {
		Data = { patches = { frost = true, ["not a patch!"] = true, cove = "yes" } },
		MetaData = { ProfileCreateTime = 1, SessionLoadCount = 1, MetaTags = {} },
		GlobalUpdates = { 0, {} },
	})
	local ana = join(game, "Ana", { userId = 551 })
	waitLoaded(ana)
	game:run(1)
	equal(badgesOf(ana), "102", "what somebody earned earlier")
	equal(profileOf(ana).patches.cove, nil, "nonsense")

	endMatch(game, { ana }, "Skipped")
	equal(profileOf(ana).patches.clover, nil, "whoever skips a hole has not seen it all")
	endMatch(game, { ana }, "Limit")
	equal(profileOf(ana).patches.clover, true, "played to the end, however badly")
	local reward = last(ana, "Reward")
	equal(table.concat(reward.patches, " "), "clover", "in the message")
	local paid, name = false, shared(game, "Content").course("clover").name
	for _, reason in reward.reasons do
		paid = paid or (reason.text == `New patch: {name}` and reason.coins == 50)
	end
	check(paid, "and coins for it")
	equal(badgesOf(ana), "101 102", "on the profile")
	set(ana, "FriendsHere", 1)
	endMatch(game, { ana }, "Holed")
	equal(table.concat(last(ana, "Reward").patches, " "), "friends", "a match with a friend")
	equal(badgesOf(ana), "101 102 106", "that one, too")
	endMatch(game, { ana }, "Holed")
	equal(last(ana, "Reward").patches, nil, "once each")

	-- Trouble with the badges is no trouble for the game.
	game.session.options.badges = { fail = true }
	local ben = join(game, "Ben", { userId = 552 })
	waitLoaded(ben)
	endMatch(game, { ben }, "Holed")
	equal(profileOf(ben).patches.clover, true, "the patch counts without the badge")
	game.session.options.badges = nil
	game:finish({ "could not be given" })
end)

test("a race against the clock brings the patch of the course, but no medal", function()
	local game = launch({ studio = false })
	shared(game, "Config").FIRST_MODE = "Rush"
	local ana = join(game, "Ana", { userId = 553 })
	waitLoaded(ana)
	check(game:reach("Play", 10), "no match")
	equal(game:state("Mode"), "Rush", "mode")
	endMatch(game, { ana }, "Holed")
	equal(profileOf(ana).patches.clover, true, "patch")
	equal(profileOf(ana).best.clover, nil, "seconds are not hits")
	game:finish()
end)

test("coins and wins go by the places of the podium", function()
	-- Ben came for the last holes only: fewer strokes, but he stands behind Ana, who played them all. A robot stands
	-- between them and counts for nothing.
	local game = launch({ studio = false })
	local ana, ben = join(game, "Ana"), join(game, "Ben")
	waitLoaded(ana)
	waitLoaded(ben)
	check(game:reach("Play", 10), "no match")
	local before = { profileOf(ana).coins, profileOf(ben).coins }
	game.server:exec(function(env)
		local Content = env.require(env.game:GetService("ReplicatedStorage").Shared.Content)
		local Match = game:service("Match")
		local setup, first, last = Match.setup(), racerOf(ana), racerOf(ben)
		local robot = { name = "Robot", record = env.Instance.new("Folder"), holes = {} }
		for number, id in setup.holes do
			local par = Content.hole(id).par
			first.holes[number] = { outcome = "Holed", strokes = par + 4, score = par + 4 }
			robot.holes[number] = first.holes[number]
			last.holes[number] = if number < 7
				then { outcome = "Late", strokes = 0, score = par + 1 }
				else { outcome = "Holed", strokes = 1, score = 1 }
		end
		Match.matchEnded:fire({
			{ racer = first, place = 1, total = 60, strokes = 60, holesPlayed = 9 },
			{ racer = robot, place = 2, total = 60, strokes = 60, holesPlayed = 9 },
			{ racer = last, place = 3, total = 21, strokes = 3, holesPlayed = 3 },
		}, setup)
	end)
	game:run(1)
	equal(profileOf(ana).stats.wins, 1, "the win is Ana's")
	equal(profileOf(ben).stats.wins, 0, "and not Ben's")
	check(profileOf(ana).coins - before[1] > profileOf(ben).coins - before[2], "and so are the coins")
	game:finish()
end)

test("the card says the place of the podium, and never first behind a robot", function()
	local game = launch({ studio = false })
	local ana, ben = join(game, "Ana"), join(game, "Ben")
	waitLoaded(ana)
	waitLoaded(ben)
	check(game:reach("Play", 10), "no match")
	game.server:exec(function(env)
		local Match = game:service("Match")
		local setup, first, second = Match.setup(), racerOf(ana), racerOf(ben)
		local robot = { name = "Robot", record = env.Instance.new("Folder"), holes = {} }
		for number in setup.holes do
			robot.holes[number] = { outcome = "Holed", strokes = 1, score = 1 }
			first.holes[number] = { outcome = "Holed", strokes = 3, score = 3 }
			second.holes[number] = { outcome = "Holed", strokes = 4, score = 4 }
		end
		Match.matchEnded:fire({
			{ racer = robot, place = 1, total = 9, strokes = 9, holesPlayed = 9 },
			{ racer = first, place = 2, total = 27, strokes = 27, holesPlayed = 9 },
			{ racer = second, place = 3, total = 36, strokes = 36, holesPlayed = 9 },
		}, setup)
	end)
	game:run(1)
	equal(last(ana, "Reward").reasons[1].text, "Best of the people", "the best one behind a robot")
	equal(last(ben, "Reward").reasons[1].text, "3rd place", "the other one, as on the podium")
	equal(profileOf(ana).stats.wins, 1, "it is a win all the same")
	check(string.find(game:state("Tonight"), "Ana", 1, true), "and written on the board")
	check(not string.find(game:state("Tonight"), "Robot", 1, true), "robots are not on the board")
	game:finish()
end)

test("saved help counts from the first hole on", function()
	local game = launch({ studio = false })
	local ana = join(game, "Ana", { userId = 561 })
	waitLoaded(ana)
	change(ana, function(profile)
		profile.settings.help = "big"
	end)
	game:run(1)
	ana:leave()
	game:run(8)
	ana = join(game, "Ana", { userId = 561 })
	waitLoaded(ana)
	check(
		game:runUntil(function()
			return ana:canShoot()
		end, 10),
		"Ana cannot play"
	)
	equal(racerOf(ana).record:GetAttribute("Help"), "big", "the setting is back")
	equal(ana:ball().cupPull, 4, "the cup pulls")
	check(ana:shoot(Kit.Vector3.new(0, 0, -1), 0.05), "Ana cannot hit")
	game:run(0.5)
	check(racerOf(ana).helped, "and this match is not for the world lists")
	game:finish()
end)

test("late, asleep, gone", function()
	local game = launch({ studio = false })
	local ana = join(game, "Ana", { userId = 551 })
	local sleeper = join(game, "Sleeper", { userId = 552 })
	sleeper.asleep = true
	waitLoaded(ana)
	waitLoaded(sleeper)
	for _ = 1, 2 do
		check(playUntil(game, "HoleResult"), "a hole")
		check(playUntil(game, "Play"), "the next one")
	end
	equal(profileOf(sleeper).coins, 100, "nothing for sleeping")
	equal(#(sleeper.news.Reward or {}), 0, "no message either")
	local late = join(game, "Late", { userId = 553 })
	waitLoaded(late)
	check(playUntil(game, "HoleResult"), "hole 3")
	local coins = profileOf(ana).coins
	ana:leave()
	game:run(3)
	equal(stored(game, 551).coins, coins, "what was earned stays")
	check(playUntil(game, "Podium"), "the match ends")
	game:run(1)
	equal(profileOf(late).best.clover, nil, "no medal for half a round")
	equal(profileOf(late).stats.matches, 1, "but a match")
	game:run(8)
	local _, board = request(late, "Board", "Coins")
	equal(#board.rows, 2, "also those who left early")
	game:finish()
end)

test("playing for hours pays less, but always something", function()
	local game = launch({ studio = false })
	local ana = join(game, "Ana", { userId = 561 })
	waitLoaded(ana)
	game:run(1)
	local racer = racerOf(ana)
	report(game, racer, 1)
	game:run(0.1)
	equal(last(ana, "Reward").reasons[1].text, "Hole in One", "text")
	local first = last(ana, "Reward").reasons[1].coins
	equal(first, 40, "an ace")
	for _ = 1, 250 do
		report(game, racer, 1)
	end
	game:run(0.1)
	local tired = last(ana, "Reward").reasons[1].coins
	equal(tired, 10, "a quarter at the end")
	check(profileOf(ana).xp < 6000, `{profileOf(ana).xp} coins`)
	game:run(900)
	report(game, racer, 1)
	game:run(0.1)
	check(last(ana, "Reward").reasons[1].coins > 10, "after a break it is more again")
end)

test("levels bring gifts and unlock things", function()
	local game = launch({ studio = false })
	local ana = join(game, "Ana", { userId = 571 })
	waitLoaded(ana)
	game:run(1)
	change(ana, function(profile)
		profile.xp = 95
	end)
	report(game, racerOf(ana), 1)
	game:run(0.2)
	local reward = last(ana, "Reward")
	equal(reward.level, 2, "level")
	check(reward.unlocked and #reward.unlocked >= 1, "unlocked something")
	check(toasted(ana, "You earned a new"), "and says what")
	equal(ana:mine("Level"), 2, "everybody sees it")
	equal(profileOf(ana).coins, 100 + reward.coins, "with the gift")
	equal(profileOf(ana).xp, 95 + 40 + 25, "hole and bold line count, gifts are no experience")
	game:finish()
end)

test("leaderboards survive trouble and shutdown", function()
	local game = launch({ studio = false })
	local ana = join(game, "Ana", { userId = 581 })
	waitLoaded(ana)
	check(playUntil(game, "HoleResult"), "hole 1")
	check(playUntil(game, "Play"), "hole 2")
	game.session.options.dataStore = {
		fail = function(call)
			return string.find(call.store, "Board") ~= nil
		end,
	}
	game.server:exec(function()
		local Boards = game:service("Boards")
		Boards.add(581, "Wins", 2)
		Boards.add(581, "Wins", 3)
		Boards.best(581, "clover", 30)
		Boards.best(581, "clover", 25)
	end)
	game:run(20)
	game.session.options.dataStore = nil
	game:run(40)
	local _, board = request(ana, "Board", "Wins")
	equal(board.rows[1].value, 5, "written later")
	game.server:exec(function()
		game:service("Boards").best(581, "clover", 28)
	end)
	game:run(5)
	local _, friends = request(ana, "Board", "Friends", "clover")
	equal(friends.rows[1].value, 25, "the best one stays")
	check(Kit.shutDown(game), "closes in time")

	-- Coins of a match that never ended.
	local again = launch({ studio = false }, true)
	local ben = join(again, "Ben", { userId = 582 })
	waitLoaded(ben)
	local _, coins = request(ben, "Board", "Coins")
	equal(#coins.rows, 1, "saved while closing")
	equal(coins.rows[1].name, "Golfer", "somebody we know nothing about")
	again:finish()
end)

test("a full server writes within its budget", function()
	local game = launch({ studio = false })
	for index = 1, 12 do
		waitLoaded(join(game, `P{index}`, { userId = 600 + index }))
	end
	game.server:exec(function()
		for index = 1, 12 do
			for _, kind in { "Wins", "Aces", "Coins" } do
				game:service("Boards").add(600 + index, kind, index)
			end
		end
	end)
	game:run(25)
	local _, board = request(game.people[1], "Board", "WinsWeek")
	equal(#board.rows, 12, "all of them")
	equal(board.rows[1].value, 12, "best first")
	equal(board.me.place, 12, "me")
	game:finish()
end)

T.finish()
