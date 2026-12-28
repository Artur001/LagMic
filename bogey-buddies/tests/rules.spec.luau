-- Scoring, places, medals, coins, levels, votes. Run from the project root: rosim tests/rules.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local Modules = load("sim/lib/modules.luau")
local T = load("sim/lib/testkit.luau")
local shared = Modules.mount("src/shared", "Shared")

local Rules = shared("Rules")
local Modes = shared("Modes")
local test, check, equal = T.test, T.check, T.equal

local classic, party, rush = Modes.Classic, Modes.Party, Modes.Rush

test("scores by strokes", function()
	equal(Rules.score(classic, 3, "Holed", 2, 20), 2, "holed")
	equal(Rules.score(classic, 3, "Limit", 10, 20), 10, "limit")
	equal(Rules.score(classic, 3, "TimeUp", 4, 90), 6, "out of time costs two strokes more")
	equal(Rules.score(classic, 4, "TimeUp", 1, 90), 6, "at least two over par")
	equal(Rules.score(classic, 3, "TimeUp", 9, 90), 10, "never more than the limit")
	equal(Rules.score(classic, 3, "TimeUp", 0, 90), 10, "the maximum for whoever never hit the ball")
	equal(Rules.score(classic, 3, "Skipped", 1, 5), 10, "skipping costs the maximum")
	equal(Rules.score(classic, 3, "Late", 0, 0), 4, "joining late costs par + 1")
	equal(Rules.score(classic, 3, "Late", 7, 40), 8, "leaving a bad hole does not help")
	equal(Rules.score(classic, 3, "Cut", 1, 9), 4, "the host went on")
	equal(Rules.score(classic, 3, "Cut", 5, 9), 6, "the host went on, after more hits than that")
	equal(Rules.score(classic, 3, "Limit", 6, 20, 6), 6, "the limit of a room")
	equal(Rules.score(classic, 3, "Skipped", 0, 5, 15), 15, "the limit of a room")
end)

test("the golden hole", function()
	equal(Rules.golden(party, 9, 9), true, "the last one in Party")
	equal(Rules.golden(party, 8, 9), false, "not the one before")
	equal(Rules.golden(party, 1, 1), false, "not when there is only one")
	equal(Rules.golden(classic, 9, 9), false, "not in Classic")
	equal(Rules.golden(rush, 9, 9), false, "not in Rush")
end)

test("scores by time", function()
	equal(Rules.holeSeconds(rush, 3), 60, "seconds")
	equal(Rules.score(rush, 3, "Holed", 2, 10.04), 130, "10.0 s and 2 strokes of 1.5 s")
	equal(Rules.score(rush, 3, "Holed", 15, 59), 600, "never worse than the whole clock")
	equal(Rules.score(rush, 3, "TimeUp", 3, 60), 600, "out of time")
	equal(Rules.score(rush, 3, "TimeUp", 2, 30), 430, "cut short: ten seconds more")
	equal(Rules.score(rush, 3, "TimeUp", 0, 30), 600, "never hit the ball")
	equal(Rules.score(rush, 3, "Holed", 4, 70, nil, 2), 760, "a room with twice the time")
	equal(Rules.score(rush, 3, "Late", 0, 0), 300, "joining late costs half")
	equal(Rules.score(rush, 3, "Late", 2, 40), 530, "leaving a slow hole does not help")
	equal(
		Rules.score(rush, 3, "Late", 2, 40),
		Rules.score(rush, 3, "TimeUp", 2, 40),
		"like running out of time"
	)
	equal(Rules.score(rush, 3, "Cut", 2, 10), 300, "the host went on")
	equal(Rules.score(rush, 3, "Late", 5, 59), 600, "never worse than the whole clock")
	equal(Rules.format(rush, 130), "13.0", "seconds")
	equal(Rules.format(rush, 1234), "2:03.4", "minutes")
	equal(Rules.format(classic, 7), "7", "strokes")
end)

test("names and signs", function()
	equal(Rules.strokeName(1, 4), "Hole in One", "ace")
	equal(Rules.strokeName(2, 3), "Birdie", "birdie")
	equal(Rules.strokeName(2, 7), "Condor", "five under")
	equal(Rules.strokeName(8, 3), "5 over", "five over")
	equal(Rules.toPar(0), "E", "even")
	equal(Rules.toPar(3), "+3", "over")
	equal(Rules.toPar(-2), "-2", "under")
end)

test("a card survives packing", function()
	local holes = {
		[1] = { outcome = "Holed", strokes = 2, score = 2 },
		[3] = { outcome = "Late", strokes = 0, score = 4 },
		[4] = { outcome = "Skipped", strokes = 1, score = 10 },
	}
	equal(Rules.packCard(holes, 5), "H2:2,-,J0:4,S1:10,-", "text")
	local back = Rules.unpackCard("H2:2,-,J0:4,S1:10,-")
	equal(back[2], nil, "not played")
	equal(back[3].outcome, "Late", "outcome")
	equal(back[4].score, 10, "score")
	equal(next(Rules.unpackCard("")), nil, "empty card")
	equal(next(Rules.unpackCard("X9:9,H,::")), nil, "nonsense")
end)

test("places share ties", function()
	local places = Rules.places({ 20, 18, 20, 25, 18 })
	equal(table.concat(places, " "), "3 1 3 5 1", "places")
	equal(table.concat(Rules.places({ 5, 5 }, { 2, 1 }), " "), "2 1", "tie break")
	equal(#Rules.places({}), 0, "nobody")
end)

test("medals, coins and levels", function()
	equal(Rules.medal(20, 27), "gold", "a great round")
	equal(Rules.medal(27, 27), "silver", "par")
	equal(Rules.medal(36, 27), "bronze", "bogeys")
	equal(Rules.medal(60, 27), nil, "try again")
	check(Rules.holeCoins("Holed", 1, 3) > Rules.holeCoins("Holed", 2, 3), "an ace pays best")
	check(Rules.holeCoins("Holed", 9, 3) > Rules.holeCoins("TimeUp", 9, 3), "finishing pays")
	equal(Rules.matchCoins(1, 1, 9, 9), 40, "alone")
	equal(Rules.matchCoins(1, 4, 9, 9), 100, "winner")
	equal(Rules.matchCoins(4, 4, 9, 9), 40, "last")
	equal(Rules.matchCoins(1, 4, 3, 9), 33, "joined late")
	equal(Rules.friendBonus(10), 0.6, "limited")
	local level, into, need = Rules.level(0)
	equal(`{level} {into} {need}`, "1 0 100", "start")
	level, into, need = Rules.level(250)
	equal(`{level} {into} {need}`, "3 10 180", "after 100 + 140")
end)

test("votes", function()
	equal(Rules.winner({ 0, 3, 1 }, 0.9), 2, "most votes")
	equal(Rules.winner({ 2, 0, 2 }, 0), 1, "tie, first")
	equal(Rules.winner({ 2, 0, 2 }, 0.999), 3, "tie, second")
	equal(Rules.winner({ 0, 0, 0 }, 1), 3, "nobody voted")
end)

T.finish()
