-- Saved progress and the shop in the simulated engine. Run from the project root:
--   tools/test_place.sh && rosim tests/data.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local test, check, equal = T.test, T.check, T.equal

local Kit = load("tests/progress_kit.luau")
local launch, join, last, toasted, request, act =
	Kit.launch, Kit.join, Kit.last, Kit.toasted, Kit.request, Kit.act
local profileOf, change, loaded, waitLoaded = Kit.profileOf, Kit.change, Kit.loaded, Kit.waitLoaded
local stored, shutDown = Kit.stored, Kit.shutDown

local STORE_TROUBLE = { "ProfileStore%]", "DataStore API error" }

test("progress is there again after leaving", function()
	local game = launch({ studio = false })
	local ana = join(game, "Ana")
	waitLoaded(ana)
	game:run(0.5)
	equal(last(ana, "Profile").coins, 100, "coins at the start")
	change(ana, function(profile)
		profile.coins += 900
		profile.xp += 900
	end)
	equal(request(ana, "Buy", "skin:marble"), true, "buying")
	game:run(0.2)
	local after = last(ana, "Profile")
	check(after.owned["skin:marble"], "owned")
	equal(after.equipped.Skin, "marble", "worn at once")
	equal(ana:mine("Skin"), "marble", "everybody sees it")
	check(ana:mine("Level") > 1, "level on the record")
	act(ana, "Settings", { help = "big", music = 0.25 })
	game:run(0.3)
	equal(ana:mine("Help"), "big", "help on the record")
	ana:leave()
	game:run(2)
	ana = join(game, "Ana", { userId = ana.userId })
	waitLoaded(ana)
	game:run(0.3)
	local again = last(ana, "Profile")
	equal(again.coins, after.coins, "coins")
	equal(again.settings.music, 0.25, "music")
	equal(ana:mine("Skin"), "marble", "skin")
	equal(ana:mine("Help"), "big", "help")
	check(not toasted(ana, "not saved"), "no worries")
	game:finish()
end)

test("the first seconds count, even when loading takes long", function()
	local game = launch({ studio = false })
	stored(game, 555, nil)
	local ana = join(game, "Ana", { userId = 555 })
	waitLoaded(ana)
	change(ana, function(profile)
		profile.coins = 5000
		profile.owned["skin:marble"] = true
	end)
	ana:leave()
	game:run(3)
	game.session.options.dataStore = { fail = true }
	ana = join(game, "Ana", { userId = 555 })
	check(
		game:runUntil(function()
			return ana:canShoot()
		end, 5),
		"plays at once"
	)
	change(ana, function(profile)
		profile.coins += 40
	end)
	act(ana, "Settings", { help = "none" })
	local ok, reason = request(ana, "Buy", "skin:marble")
	check(not ok and string.find(reason, "loading"), "no shopping without the real profile")
	game:run(14)
	check(toasted(ana, "a bit slow today"), "told once")
	equal(last(ana, "Profile").coins, 140, "a stand-in to play with")
	game.session.options.dataStore = nil
	waitLoaded(ana, 40)
	game:run(0.3)
	check(toasted(ana, "is back"), "told that it is back")
	equal(last(ana, "Profile").coins, 5040, "both together")
	equal(last(ana, "Profile").settings.help, "none", "the new setting wins")
	check(last(ana, "Profile").owned["skin:marble"], "nothing lost")
	ana:leave()
	game:run(2)
	equal(stored(game, 555).coins, 5040, "saved")
	game:finish(STORE_TROUBLE)
end)

test("without data stores everything works, and the player knows", function()
	for _, trouble in { true, "unpublished" } do
		local game = launch({ studio = true, dataStore = { fail = trouble } })
		local ana = join(game, "Ana")
		waitLoaded(ana)
		game:run(0.5)
		equal(#(ana.news.Toast or {}), 1, "one toast")
		check(toasted(ana, "not saved"), "says so")
		change(ana, function(profile)
			profile.coins += 900
		end)
		equal(request(ana, "Buy", "skin:marble"), true, "the shop is open")
		local ok, board = request(ana, "Board", "Wins")
		check(ok and #board.rows == 0, "empty leaderboard")
		game:finish()
	end
end)

test("two servers do not fight over a profile", function()
	local first = launch({ studio = false, jobId = "one" })
	local second = launch({ studio = false, jobId = "two", seed = 9 }, true)
	local function both(seconds)
		for _ = 1, seconds * 10 do
			first:run(0.1)
			second:run(0.1)
		end
	end
	local ana = join(first, "Ana", { userId = 700 })
	waitLoaded(ana)
	change(ana, function(profile)
		profile.coins = 777
	end)
	both(1)
	local twin = join(second, "Ana", { userId = 700 })
	for _ = 1, 300 do
		both(0.1)
		if loaded(twin) then
			break
		end
	end
	check(loaded(twin), "the new server gets the profile")
	check(not loaded(ana), "the old one lets go")
	equal(profileOf(twin).coins, 777, "with what was earned there")
	-- The old server goes on with a copy. What happens there now must not overwrite anything.
	change(ana, function(profile)
		profile.coins += 5
	end)
	check(ana:mine("Status") ~= nil, "still plays")
	both(3)
	change(twin, function(profile)
		profile.coins += 3
	end)
	twin:leave()
	both(3)
	equal(stored(second, 700).coins, 780, "saved by the new server")
	-- If the player is still there after a while, the old server asks for the profile again.
	first:run(65)
	second:run(65)
	check(loaded(ana), "back again")
	ana:leave()
	both(3)
	equal(stored(second, 700).coins, 785, "with everything that happened")
	first:finish(STORE_TROUBLE)
	second:finish(STORE_TROUBLE)
end)

test("a server that shuts down saves everybody", function()
	local game = launch({ studio = false })
	local people = {}
	for index = 1, 6 do
		people[index] = join(game, `P{index}`, { userId = 800 + index })
	end
	for index, person in people do
		waitLoaded(person)
		change(person, function(profile)
			profile.coins = index * 1000
		end)
	end
	check(shutDown(game), "closes in time")
	for index in people do
		equal(stored(game, 800 + index).coins, index * 1000, `coins of {index}`)
	end
	game:finish()
end)

test("damaged and old profiles", function()
	local game = launch({ studio = false })
	local function meta(data)
		return {
			Data = data,
			MetaData = { ProfileCreateTime = 1, SessionLoadCount = 3, MetaTags = {} },
			GlobalUpdates = { 0, {} },
		}
	end
	stored(
		game,
		901,
		meta({
			coins = -50,
			xp = "many",
			owned = { ["skin:marble"] = true, ["skin:from_the_future"] = true, ["hat:crown"] = "yes" },
			equipped = { Skin = "from_the_future", Trail = 7, Hat = "nonsense" },
			settings = {
				music = 99,
				sounds = "loud",
				help = "huge",
				quality = "low",
				trembling = true,
				[5] = 5,
			},
			stats = { wins = 3.7, matches = {}, loops = 12 },
			garden = { trees = 3 },
			["no key"] = 1,
			best = { clover = { strokes = 20, medal = "platinum" }, manor = "good" },
			missions = { day = "today", list = { { id = "nothing" }, 5 } },
			streak = 4,
		})
	)
	stored(game, 902, meta({ coins = 321 }))
	stored(game, 903, "garbage")
	local broken = join(game, "Broken", { userId = 901 })
	local old = join(game, "Old", { userId = 902 })
	local garbage = join(game, "Garbage", { userId = 903 })
	waitLoaded(broken)
	waitLoaded(old)
	waitLoaded(garbage)
	game:run(0.5)
	local profile = last(broken, "Profile")
	equal(profile.coins, 0, "coins")
	equal(profile.xp, 0, "xp")
	check(profile.owned["skin:marble"] and profile.owned["skin:from_the_future"], "owned things stay")
	equal(profile.owned["hat:crown"], nil, "only true counts")
	equal(profile.equipped.Skin, "classic", "unknown skin")
	equal(profile.equipped.Hat, "", "unknown hat")
	equal(profile.settings.music, 1, "music")
	equal(profile.settings.sounds, 0.8, "sounds")
	equal(profile.settings.help, "some", "help")
	equal(profile.settings.quality, "low", "quality")
	-- A newer version of the game may have written these. Whoever visits an old server must not lose them.
	equal(profile.settings.trembling, true, "unknown setting")
	equal(profile.stats.loops, 12, "unknown number")
	equal(profile.garden.trees, 3, "unknown part")
	check(profile["no key"] == nil and profile.settings[5] == nil, "but no garbage")
	equal(profile.stats.wins, 3, "wins")
	equal(profile.stats.holes, 0, "missing number")
	equal(profile.best.clover.medal, "", "unknown medal")
	equal(profile.best.manor, nil, "broken best")
	equal(#profile.missions.list, 3, "missions of today")
	equal(profile.streak, 4, "streak")
	equal(last(old, "Profile").coins, 321, "old profile")
	equal(last(old, "Profile").settings.help, "some", "filled in")
	equal(last(garbage, "Profile").coins, 100, "a fresh start for garbage")
	game:finish(STORE_TROUBLE)
end)

test("the shop cannot be cheated", function()
	local game = launch({ studio = false })
	local eve = join(game, "Eve")
	waitLoaded(eve)
	game:run(1)
	local Catalog = eve:act(function(env)
		return env.require(env.game:GetService("ReplicatedStorage").Shared.Catalog)
	end)
	local marble = Catalog.byKey("skin:marble")
	change(eve, function(profile)
		profile.coins = marble.price + 10
	end)
	for _, bad in { false, 5, {}, "", "skin:", "skin:nothing", "missions", string.rep("x", 5000) } do
		check(not request(eve, "Buy", bad), "bad key")
	end
	check(not request(eve, "Buy"), "no key")
	-- A flood of the same request: one purchase.
	eve:act(function(env)
		local remote = env.game:GetService("ReplicatedStorage").Remotes.Request
		for _ = 1, 60 do
			env.task.spawn(function()
				remote:InvokeServer("Buy", "skin:marble")
			end)
		end
	end)
	game:run(2)
	equal(profileOf(eve).coins, 10, "paid once")
	game:run(4)
	local ok, reason
	for _, entry in Catalog.list("Skin") do
		if entry.price > 10 and entry.level == 1 and entry.id ~= "marble" then
			ok, reason = request(eve, "Buy", entry.key)
			break
		end
	end
	check(not ok and string.find(reason, "more coins"), "says what is missing")
	for _, entry in Catalog.list("Trail") do
		if entry.unlock then
			ok, reason = request(eve, "Buy", entry.key)
			check(not ok and reason == entry.unlock.text, "says what to do")
			check(not request(eve, "Equip", "Trail", entry.id), "not without earning it")
			break
		end
	end
	game:run(3)
	check(not request(eve, "Equip", "Coins", "5"), "unknown kind")
	check(not request(eve, "Equip", "Skin", ""), "a ball needs a skin")
	check(not request(eve, "Equip", {}, {}), "tables")
	check(request(eve, "Equip", "Skin", "classic"), "what everybody has")
	check(request(eve, "Equip", "Hat", ""), "no hat")
	act(eve, "Settings", "x")
	act(eve, "Settings", { music = 0 / 0, help = "BIG", sounds = true, coins = 1e6 })
	act(eve, "Settings")
	game:run(0.5)
	local profile = profileOf(eve)
	equal(profile.coins, 10, "still")
	equal(profile.settings.help, "some", "help")
	equal(profile.settings.music, 0.5, "music")
	game:finish()
end)

test("leaving while the profile loads", function()
	local game = launch({ studio = false, dataStore = { latency = 1.5 } })
	for _ = 1, 3 do
		local ana = join(game, "Ana", { userId = 950 })
		game:run(0.5)
		ana:leave()
		game:run(0.2)
	end
	local ana = join(game, "Ana", { userId = 950 })
	waitLoaded(ana, 30)
	equal(profileOf(ana).coins, 100, "a normal profile")
	game:finish(STORE_TROUBLE)
end)

test("leaving and coming back at once", function()
	local game = launch({ studio = false, dataStore = { latency = 0.4 } })
	local ana = join(game, "Ana", { userId = 951 })
	waitLoaded(ana)
	for coins = 1, 3 do
		change(ana, function(profile)
			profile.coins = 1000 * coins
		end)
		ana:leave()
		ana = join(game, "Ana", { userId = 951 })
		waitLoaded(ana, 10)
		equal(profileOf(ana).coins, 1000 * coins, "coins")
	end
	game:finish()
end)

T.finish()
