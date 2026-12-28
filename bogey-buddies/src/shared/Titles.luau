--!strict
--[[
	At the end of a match every person gets one small title for something they really did, and nobody the same one as
	somebody else. No coins, nothing is saved: it is there to be told.

	Services/Rewards/Deeds counts during the match and calls `Titles.give`. The rule: of all titles that are true for
	somebody, the one in which a person stands out most against the others is given first, then the next one, until
	everybody has theirs. Whoever would be left with nothing gets a title from somebody who can do with another one.
	The same match always gives the same titles.

	The attribute `Title` of a racer is the id, and after a space the number that belongs to it: "putt 38".
]]

-- What somebody did in one match.
export type Deeds = {
	place: number, -- on the podium, 0 = none
	there: number, -- holes they were there for
	missed: number, -- holes that were over before they came
	hits: number,
	sunk: number, -- balls in the cup
	aces: number,
	under: number, -- holes under par
	pars: number, -- the longest row of holes in par or better
	bold: number, -- holes as good as their bold line
	first: number, -- how often their ball was the first one in
	putt: number, -- studs, the longest one that went in
	roll: number, -- studs, the longest one at all
	banks: number, -- balls that went in after a wall
	hard: number, -- balls that went in after a hard hit
	soft: number, -- balls that went in after a very gentle one
	bounces: number, -- off walls
	clean: number, -- holes without touching a wall
	splashes: number,
	kicks: number, -- by bumpers
	boosts: number,
	flights: number, -- cannons and portals
	lips: number, -- balls that ran over the cup
	patience: number, -- most hits on a hole on which the ball went in at last
	seconds: number, -- on all holes on which it went in
	cheers: number,
	items: number,
	climb: number, -- places won since their worst moment
	finale: number, -- how much under par the last hole of the match was
}

export type Title = {
	id: string,
	icon: string,
	text: string,
	counted: string?, -- says it with the number, "%d" is its place
	of: (Deeds) -> number, -- how much somebody has of it
	least: number, -- with less than this the words are not true
	top: boolean, -- the words say "the most": only for whoever has the most
	usual: number, -- what somebody alone is compared with
	step: number, -- this much more than the others is remarkable
}

type Extra = { counted: string?, least: number?, top: boolean?, usual: number?, step: number? }

local Titles = {}

local list: { Title } = {}
local byId: { [string]: Title } = {}

local function title(id: string, icon: string, text: string, extra: Extra, of: (Deeds) -> number)
	assert(not byId[id], `two titles are called {id}`)
	local new: Title = {
		id = id,
		icon = icon,
		text = text,
		counted = extra.counted,
		of = of,
		least = extra.least or 1,
		top = extra.top == true,
		usual = extra.usual or 0,
		step = extra.step or 1,
	}
	table.insert(list, new)
	byId[id] = new
end

local NEVER = 1000000 -- for `usual`: nothing for somebody alone

-- Seconds until the ball is in, on the average hole; nil when it never was.
local function pace(deeds: Deeds): number?
	return if deeds.sunk > 0 then deeds.seconds / deeds.sunk else nil
end

title("ace", "trophy", "Hole in one", { step = 0.35 }, function(deeds)
	return deeds.aces
end)
title(
	"putt",
	"ball",
	"Longest putt",
	{ counted = "Longest putt: %d studs", least = 12, top = true, usual = 25, step = 12 },
	function(deeds)
		return deeds.putt
	end
)
title(
	"roll",
	"trail",
	"Giant roll",
	{ counted = "Giant roll: %d studs", least = 45, usual = 60, step = 22 },
	function(deeds)
		return deeds.roll
	end
)
title(
	"splash",
	"bubble",
	"Splash champion",
	{ counted = "Splash champion: %d splashes", least = 2, top = true, usual = 1, step = 1.5 },
	function(deeds)
		return deeds.splashes
	end
)
title(
	"bounce",
	"spring",
	"Bounce master",
	{ counted = "Bounce master: %d walls", least = 8, usual = 15, step = 9 },
	function(deeds)
		return deeds.bounces
	end
)
title("straight", "arrow_right", "Straight as an arrow", { least = 2, usual = 2, step = 1.5 }, function(deeds)
	return deeds.clean
end)
title("bank", "star", "Lucky bounce", { usual = 1, step = 1.3 }, function(deeds)
	return deeds.banks
end)
title("quick", "rush", "Quick as a flash", { least = -30, top = true, usual = -20, step = 8 }, function(deeds)
	local seconds = pace(deeds)
	return if seconds and seconds <= 30 and deeds.missed == 0 then -seconds else -31
end)
title("slow", "clock", "Took their time", { least = 15, top = true, usual = 40, step = 18 }, function(deeds)
	return pace(deeds) or 0
end)
title(
	"first",
	"flag",
	"First in the cup",
	{ counted = "First in the cup: %d times", least = 2, usual = NEVER, step = 2 },
	function(deeds)
		return deeds.first
	end
)
title("climb", "arrow_up", "Great comeback", { step = 1.3 }, function(deeds)
	-- Back from the second place to the first one is a comeback, back to the third one takes a little more.
	return if deeds.climb >= 2 or deeds.place == 1 then deeds.climb else 0
end)
title(
	"fan",
	"clap",
	"Loudest fan",
	{ counted = "Loudest fan: %d cheers", least = 3, top = true, usual = 3, step = 3 },
	function(deeds)
		return deeds.cheers
	end
)
title("brave", "celebrate", "Brave shot", { usual = 1 }, function(deeds)
	return deeds.hard
end)
title("gentle", "hand", "Gentle touch", { usual = 3, step = 2 }, function(deeds)
	return deeds.soft
end)
title("steady", "check", "Steady hand", { least = 3, usual = 3, step = 2 }, function(deeds)
	return deeds.pars
end)
title("bold", "crosshair", "Bold and brilliant", { usual = 1, step = 1.6 }, function(deeds)
	return deeds.bold
end)
title("patient", "restart", "Never gives up", { least = 5, usual = 6, step = 2 }, function(deeds)
	return deeds.patience
end)
title("finale", "confetti", "Grand finale", { step = 1.2 }, function(deeds)
	return deeds.finale
end)
title("bumper", "magnet", "Bumper buddy", { least = 2, usual = 4, step = 4 }, function(deeds)
	return deeds.kicks
end)
title("boost", "gust", "Turbo driver", { least = 2, usual = 4, step = 3 }, function(deeds)
	return deeds.boosts
end)
title("flyer", "play", "Frequent flyer", { usual = 2, step = 2 }, function(deeds)
	return deeds.flights
end)
title("close", "eye", "So close", { usual = 2, step = 2 }, function(deeds)
	return deeds.lips
end)
title("party", "party", "Life of the party", { least = 2, usual = 4, step = 2.5 }, function(deeds)
	return deeds.items
end)
title("fresh", "horn", "Fresh legs", { least = 0.1, usual = NEVER, step = 1 }, function(deeds)
	-- The shorter somebody was there, the less there is that fits better.
	return if deeds.missed > 0 and deeds.hits > 0
		then 0.8 + 2 * deeds.missed / (deeds.missed + deeds.there)
		else 0
end)

-- True for nearly everybody, so they come last. With them there is something for each of twelve people, whatever happened.
local function common(id: string, icon: string, text: string, isTrue: (Deeds) -> boolean)
	title(id, icon, text, { least = 0, usual = NEVER }, function(deeds)
		return if isTrue(deeds) then 0 else -1
	end)
end
local function played(deeds: Deeds): boolean
	return deeds.hits > 0
end
local function always(): boolean
	return true
end
common("finder", "flag", "Found the cup", function(deeds)
	return deeds.sunk > 0
end)
common("dreamer", "music", "Happy dreamer", function(deeds)
	return deeds.hits == 0 and deeds.there > 0
end)
common("sport", "star", "Great sport", played)
common("swinger", "ball", "Happy putter", played)
common("golfer", "classic", "True golfer", played)
common("whisperer", "sound", "Ball whisperer", played)
common("ready", "play", "Ready for more", played)
common("explorer", "camera", "Keen explorer", played)
common("smile", "emote", "Sunny mood", played)
common("friend", "friends", "Good company", always)
common("gang", "home", "Part of the gang", always)
title("guest", "crown", "Guest of honour", { least = 0, usual = NEVER }, function(deeds)
	-- For whoever comes just in time for the party.
	return if deeds.there == 0 then 1 else 0
end)
common("neighbour", "hand", "Nice neighbour", always)
common("calm", "shape", "Calm and cosy", always)

Titles.list = list

function Titles.get(id: string): Title?
	return byId[id]
end

-- What an attribute `Title` says: the title and its words, with the number when there is one.
function Titles.read(value: unknown): (Title?, string)
	if type(value) ~= "string" then
		return nil, ""
	end
	local parts = string.split(value, " ")
	local found = byId[parts[1]]
	if not found then
		return nil, ""
	end
	local number = tonumber(parts[2])
	return found, if found.counted and number then string.format(found.counted, number) else found.text
end

local function write(found: Title, amount: number): string
	return if found.counted then `{found.id} {math.floor(amount + 0.5)}` else found.id
end

-- Alone there is nobody to compare with: a title only for something remarkable.
local ALONE = 1

type Choice = { person: number, title: number, worth: number }

-- What is true for each person, and how much they stand out with it: worth[person][title].
local function weigh(people: { Deeds }): { { [number]: number } }
	local worth: { { [number]: number } } = {}
	for person in people do
		worth[person] = {}
	end
	for number, each in list do
		local sum, most = 0, -math.huge
		for _, deeds in people do
			local amount = each.of(deeds)
			sum += amount
			most = math.max(most, amount)
		end
		for person, deeds in people do
			local amount = each.of(deeds)
			if amount >= each.least and (amount == most or not each.top) then
				local usual = if #people > 1 then (sum - amount) / (#people - 1) else each.usual
				worth[person][number] = (amount - usual) / each.step
			end
		end
	end
	return worth
end

--[[
	One title for each of these people, as the attribute says it; "" for somebody alone who did nothing remarkable. The order
	of the list decides when everything else is equal: whoever comes first chooses first.
]]
function Titles.give(people: { Deeds }): { string }
	local worth = weigh(people)
	local choices: { Choice } = {}
	for person, mine in worth do
		for number, value in mine do
			if #people > 1 or value >= ALONE then
				table.insert(choices, { person = person, title = number, worth = value })
			end
		end
	end
	table.sort(choices, function(a: Choice, b: Choice): boolean
		if a.worth ~= b.worth then
			return a.worth > b.worth
		elseif a.person ~= b.person then
			return a.person < b.person
		end
		return a.title < b.title
	end)

	local owner: { [number]: number } = {} -- title → person
	local given: { [number]: number } = {} -- person → title
	for _, choice in choices do
		if not owner[choice.title] and not given[choice.person] then
			owner[choice.title], given[choice.person] = choice.person, choice.title
		end
	end

	-- Somebody is left: they take a title that is true for them, and its owner another one.
	local function find(person: number, asked: { [number]: boolean }): boolean
		for _, choice in choices do
			local number = choice.title
			if choice.person == person and not asked[number] then
				asked[number] = true
				local before = owner[number]
				if not before or find(before, asked) then
					owner[number], given[person] = person, number
					return true
				end
			end
		end
		return false
	end
	local result = table.create(#people, "")
	for person in people do
		if not given[person] then
			find(person, {})
		end
	end
	for person, number in given do
		result[person] = write(list[number], list[number].of(people[person]) :: number)
	end
	return result
end

return Titles
