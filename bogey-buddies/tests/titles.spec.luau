-- What everybody takes home from a match: the titles, the result card, the line about the rival and the board of tonight.
-- Run from the project root:
--   tools/test_place.sh && rosim tests/titles.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local Titles = load("sim/lib/modules.luau").mount("src/shared", "Shared")("Titles")
local test, check, equal = T.test, T.check, T.equal

-- The rules, without a game --------------------------------------------------------------------------------------------

local NOTHING = {}
for _, name in
	string.split(
		"place there missed hits sunk aces under pars bold first putt roll banks hard soft bounces clean splashes kicks "
			.. "boosts flights lips patience seconds cheers items climb finale",
		" "
	)
do
	NOTHING[name] = 0
end

local function deeds(what)
	local new = table.clone(NOTHING)
	for name, value in what do
		assert(new[name], `there is no {name}`)
		new[name] = value
	end
	return new
end

-- Somebody who played like most people do.
local function player(what)
	local new = deeds({
		there = 9,
		hits = 27,
		sunk = 9,
		pars = 2,
		putt = 18,
		roll = 50,
		bounces = 10,
		clean = 2,
		patience = 4,
		seconds = 180,
	})
	for name, value in what do
		new[name] = value
	end
	return new
end

local function idOf(value)
	return string.split(value, " ")[1]
end

local function checkAll(people, given, when)
	local seen = {}
	equal(#given, #people, `{when}: titles`)
	for index, value in given do
		local title, words = Titles.read(value)
		check(title, `{when}: person {index} goes home without a title`)
		check(not seen[title.id], `{when}: two people are "{words}"`)
		seen[title.id] = true
		check(title.of(people[index]) >= title.least, `{when}: "{words}" is not true for person {index}`)
		if title.top then
			for _, other in people do
				check(title.of(other) <= title.of(people[index]), `{when}: "{words}", but somebody had more`)
			end
		end
	end
end

test("everybody gets the title in which they stand out", function()
	local people = {
		player({ splashes = 6, seconds = 200 }),
		player({ putt = 61.7 }),
		player({ cheers = 14 }),
		player({ seconds = 45, first = 3 }),
		player({ bounces = 48 }),
	}
	local given = Titles.give(people)
	checkAll(people, given, "five")
	equal(table.concat(given, ","), "splash 6,putt 62,fan 14,quick,bounce 48", "titles")
	local _, words = Titles.read(given[2])
	equal(words, "Longest putt: 62 studs", "with the number")
	equal(select(2, Titles.read(given[4])), "Quick as a flash", "without one")
	equal(table.concat(Titles.give(people), ","), table.concat(given, ","), "the same match again")
end)

test("somebody who came late, slept, or arrived for the party", function()
	local people = {
		deeds({}),
		player({ there = 1, missed = 8, hits = 3, sunk = 1, seconds = 20, bounces = 1, roll = 20, clean = 0 }),
		deeds({ there = 9 }),
		player({ place = 1, pars = 7 }),
	}
	local given = Titles.give(people)
	checkAll(people, given, "guests")
	equal(given[1], "guest", "only here for the party")
	equal(given[2], "fresh", "one hole")
	equal(given[3], "dreamer", "never hit the ball")
end)

test("alone: a title for something remarkable, or none", function()
	equal(Titles.give({ player({}) })[1], "", "a normal round")
	equal(Titles.give({ player({ aces = 1 }) })[1], "ace", "a hole in one")
	equal(Titles.give({ player({ putt = 70 }) })[1], "putt 70", "a very long putt")
	equal(#Titles.give({}), 0, "nobody")
end)

test("twelve people always find twelve different titles that are true", function()
	-- A hole that the host ended at once: everybody did nearly the same.
	local people = {}
	for index = 1, 12 do
		people[index] = deeds({ there = 1, hits = 1 })
	end
	checkAll(people, Titles.give(people), "one hit each")

	math.randomseed(3)
	local function roll(most)
		return math.random(0, most)
	end
	local used = {}
	for round = 1, 300 do
		local crowd = {}
		for index = 1, 2 + round % 11 do
			local sunk = roll(9)
			crowd[index] = deeds({
				there = 9,
				hits = 9 + roll(30),
				sunk = sunk,
				aces = if sunk > 0 and roll(12) == 0 then 1 else 0,
				pars = roll(5),
				bold = roll(2),
				first = roll(3),
				putt = if sunk > 0 then roll(60) else 0,
				roll = roll(90),
				banks = roll(2),
				hard = roll(1),
				soft = roll(4),
				bounces = roll(30),
				clean = roll(4),
				splashes = roll(4),
				kicks = roll(5),
				flights = roll(3),
				lips = roll(3),
				patience = if sunk > 0 then roll(9) else 0,
				seconds = sunk * (5 + roll(40)),
				cheers = roll(9),
				climb = roll(3),
				finale = roll(1),
			})
		end
		local given = Titles.give(crowd)
		checkAll(crowd, given, `round {round}`)
		for _, value in given do
			local title = Titles.get(idOf(value))
			used[title.id] = (used[title.id] or 0) + 1
		end
	end
	local kinds = 0
	for _ in used do
		kinds += 1
	end
	check(kinds >= 20, `only {kinds} different titles in 300 matches`)
end)

test("the words are short, and nonsense is no title", function()
	local words = {}
	for _, title in Titles.list do
		check(#title.text <= 20, `"{title.text}" is too long for a sign above a head`)
		check(#(title.counted or "") <= 28, `"{title.counted}" is too long for the card`)
		check(not words[title.text], `"{title.text}" twice`)
		words[title.text] = true
	end
	for _, bad in { "", "nobody", "nobody 5", 7, false, {} } do
		local title, text = Titles.read(bad)
		check(title == nil and text == "", `{tostring(bad)} is a title`)
	end
	equal(select(2, Titles.read("putt")), "Longest putt", "a lost number")
end)

T.finish()
