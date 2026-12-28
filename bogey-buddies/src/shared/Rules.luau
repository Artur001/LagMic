--!strict
--[[
	Scores, places, medals, coins and votes: pure functions, so that the server, the scoreboard and
	the tests agree on every number.

	A score counts strokes, or tenths of a second in modes that are scored by time. Less is better.
]]

local Config = require(script.Parent.Config)
local Modes = require(script.Parent.Modes)

type Mode = Modes.Mode

-- How somebody's hole ended.
export type Outcome =
	"Holed"
	| "Limit" -- used up all strokes
	| "TimeUp"
	| "Skipped" -- gave up on it, alone
	| "Cut" -- the host of the room went on to the next hole
	| "Late" -- was not there, or not until the end

export type HoleScore = {
	outcome: Outcome,
	strokes: number,
	score: number,
}

export type Medal = "gold" | "silver" | "bronze"

local Rules = {}

-- What running out of time costs on top.
local LATE_STROKES, LATE_TENTHS = 2, 100

-- Whether a hole counts double: in Party the last one, so that nothing is decided before.
function Rules.golden(mode: Mode, number: number, count: number): boolean
	return mode.golden and count > 1 and number == count
end

function Rules.holeSeconds(mode: Mode, par: number): number
	return mode.baseSeconds + mode.parSeconds * par
end

--[[
	The score of one hole. `limit` and `clock` are the house rules of a private room: the most strokes, and how many times
	the usual time there is.
]]
function Rules.score(
	mode: Mode,
	par: number,
	outcome: Outcome,
	strokes: number,
	seconds: number,
	limit: number?,
	clock: number?
): number
	local timed = mode.scoring == "Time"
	local needed = if timed then math.floor((seconds + strokes * mode.strokeSeconds) * 10 + 0.5) else strokes
	local most = if timed
		then math.floor(Rules.holeSeconds(mode, par) * (clock or 1) * 10)
		else limit or mode.strokeLimit
	if outcome == "Holed" then
		return math.min(needed, most)
	elseif outcome == "TimeUp" and strokes > 0 then
		-- Slow is not bad: a little more than what they had needed so far. Who never hit the ball gets the most.
		return math.min(if timed then needed + LATE_TENTHS else math.max(strokes, par) + LATE_STROKES, most)
	elseif outcome == "Late" or outcome == "Cut" then
		-- Joining in the middle of a match, or a host in a hurry, should not ruin the evening. What somebody has needed so
		-- far still counts, and a little more: otherwise it would pay to leave a hole that goes badly.
		local kind = if timed then math.floor(Rules.holeSeconds(mode, par) * 5) else par + 1
		return math.min(math.max(kind, needed + (if timed then LATE_TENTHS else 1)), most)
	end
	return most
end

local LETTERS: { [Outcome]: string } =
	{ Holed = "H", Limit = "L", TimeUp = "T", Skipped = "S", Cut = "C", Late = "J" }
local OUTCOMES: { [string]: Outcome } = {}
for outcome, letter in LETTERS do
	OUTCOMES[letter] = outcome
end

-- A score card as one short text for an attribute: "H2:2,H3:3,L10:10" is outcome, strokes, score per hole.
function Rules.packCard(holes: { [number]: HoleScore }, count: number): string
	local fields = {}
	for number = 1, count do
		local hole = holes[number]
		table.insert(fields, if hole then `{LETTERS[hole.outcome]}{hole.strokes}:{hole.score}` else "-")
	end
	return table.concat(fields, ",")
end

function Rules.unpackCard(card: string): { [number]: HoleScore }
	local holes: { [number]: HoleScore } = {}
	for number, field in string.split(card, ",") do
		local letter, strokes, score = string.match(field, "^(%u)(%d+):(%d+)$")
		if letter and OUTCOMES[letter] then
			holes[number] = {
				outcome = OUTCOMES[letter],
				strokes = tonumber(strokes) :: number,
				score = tonumber(score) :: number,
			}
		end
	end
	return holes
end

-- "3", or "1:04.2" for times.
function Rules.format(mode: Mode, score: number): string
	if mode.scoring ~= "Time" then
		return tostring(score)
	end
	local tenths = score % 600
	return if score >= 600
		then string.format("%d:%02d.%d", score // 600, tenths // 10, tenths % 10)
		else string.format("%d.%d", tenths // 10, tenths % 10)
end

-- "E", "+2", "-3"
function Rules.toPar(difference: number): string
	return if difference == 0 then "E" elseif difference > 0 then `+{difference}` else tostring(difference)
end

local NAMES = {
	[-4] = "Condor",
	[-3] = "Albatross",
	[-2] = "Eagle",
	[-1] = "Birdie",
	[0] = "Par",
	[1] = "Bogey",
	[2] = "Double Bogey",
	[3] = "Triple Bogey",
}

function Rules.strokeName(strokes: number, par: number): string
	if strokes == 1 then
		return "Hole in One"
	end
	local difference = strokes - par
	return NAMES[math.max(difference, -4)] or `{difference} over`
end

--[[
	Places for a list of totals: the same total shares a place, the next one is skipped
	(1, 2, 2, 4). `tie` breaks ties where it differs; smaller is better.
]]
function Rules.places(totals: { number }, tie: { number }?): { number }
	local places = {}
	for i, total in totals do
		local place = 1
		for j, other in totals do
			if other < total or (other == total and tie and tie[j] < tie[i]) then
				place += 1
			end
		end
		places[i] = place
	end
	return places
end

-- Medal for a complete round in strokes, nil when it was not good enough.
function Rules.medal(strokes: number, par: number): Medal?
	local over = (strokes - par) / math.max(par, 1)
	return if over <= -0.2
		then "gold"
		elseif over <= 0.05 then "silver"
		elseif over <= 0.4 then "bronze"
		else nil
end

-- Coins for one hole.
function Rules.holeCoins(outcome: Outcome, strokes: number, par: number): number
	if outcome == "Late" then
		return 0
	elseif outcome ~= "Holed" then
		return 2
	elseif strokes == 1 then
		return 40
	end
	return math.max(4, 12 - 4 * (strokes - par))
end

-- Coins at the end of a match. Only people count as opponents, not bots.
function Rules.matchCoins(place: number, people: number, holesPlayed: number, holeCount: number): number
	local share = holesPlayed / holeCount
	local base = 40 * share
	local win = if people >= 2 then 60 * share * (1 - (place - 1) / (people - 1)) else 0
	return math.floor(base + win + 0.5)
end

function Rules.friendBonus(friends: number): number
	return math.min(friends * Config.FRIEND_BONUS, Config.FRIEND_BONUS_LIMIT)
end

-- Experience is coins earned, so there is one thing to understand. Every level takes a bit more.
function Rules.level(xp: number): (number, number, number)
	local level, need = 1, 100
	while xp >= need do
		xp -= need
		level += 1
		need = math.min(100 + 40 * (level - 1), 1200)
	end
	return level, xp, need
end

--[[
	The card with the most votes wins. Ties, also "nobody voted", are decided by `random`
	(a number from 0 to 1).
]]
function Rules.winner(votes: { number }, random: number): number
	local best = math.max(table.unpack(votes))
	local tied = {}
	for card, count in votes do
		if count == best then
			table.insert(tied, card)
		end
	end
	return tied[math.min(math.floor(random * #tied) + 1, #tied)]
end

return Rules
