--!strict
--[[
	Remembers what everybody did in this match, and gives each person one title for it at the podium (Shared/Titles).
	Most of it comes from Feats, which hears everything a ball goes through; the rest is read from the score card.

	Somebody who leaves and comes back during the match keeps what they did.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Content = require(Shared.Content)
local Mastery = require(Shared.Mastery)
local Match = require(script.Parent.Parent.Match)
local Racers = require(script.Parent.Parent.Racers)
local Rules = require(Shared.Rules)
local Titles = require(Shared.Titles)

type Racer = Racers.Racer
type Deeds = Titles.Deeds

type Memory = {
	deeds: Deeds,
	row: number, -- holes in par or better, up to now
	worst: number, -- place
}

local Deeds = {}

local memories: { [number]: Memory } = {} -- by UserId
local given: { [number]: string } = {} -- the titles at this podium, by UserId
local sunkOn = 0 -- the last hole on which a ball went in

-- What Feats reports, and where it is counted.
local COUNTS: { [string]: string } = {
	Putt = "hits",
	Bounce = "bounces",
	Splash = "splashes",
	Kick = "kicks",
	Boost = "boosts",
	Fly = "flights",
	Lip = "lips",
	Bank = "banks",
	Hard = "hard",
	Soft = "soft",
	Clean = "clean",
	Ace = "aces",
	Birdie = "under",
	Item = "items",
	Cheer = "cheers",
}
-- Of these only the best one counts.
local BESTS: { [string]: string } = { RollStuds = "roll", PuttStuds = "putt" }

local function memoryOf(userId: number): Memory
	local memory = memories[userId]
	if not memory then
		memory = {
			deeds = {
				place = 0,
				there = 0,
				missed = 0,
				hits = 0,
				sunk = 0,
				aces = 0,
				under = 0,
				pars = 0,
				bold = 0,
				first = 0,
				putt = 0,
				roll = 0,
				banks = 0,
				hard = 0,
				soft = 0,
				bounces = 0,
				clean = 0,
				splashes = 0,
				kicks = 0,
				boosts = 0,
				flights = 0,
				lips = 0,
				patience = 0,
				seconds = 0,
				cheers = 0,
				items = 0,
				climb = 0,
				finale = 0,
			},
			row = 0,
			worst = 0,
		}
		memories[userId] = memory
	end
	return memory
end

function Deeds.note(player: Player, what: string, amount: number)
	local count, best = COUNTS[what], BESTS[what]
	if count then
		local deeds: any = memoryOf(player.UserId).deeds
		deeds[count] += amount
	elseif best then
		local deeds: any = memoryOf(player.UserId).deeds
		deeds[best] = math.max(deeds[best], amount)
	end
end

local function finished(racer: Racer, number: number, score: Rules.HoleScore)
	local first = false
	if score.outcome == "Holed" then
		first = sunkOn ~= number and #Racers.list > 1
		sunkOn = number
	end
	if not racer.player then
		return
	end
	local memory = memoryOf(racer.userId)
	local deeds = memory.deeds
	if score.outcome ~= "Holed" then
		memory.row = 0
		return
	end
	local hole = Content.hole(Match.setup().holes[number])
	deeds.sunk += 1
	deeds.first += if first then 1 else 0
	deeds.patience = math.max(deeds.patience, score.strokes)
	local since = racer.record:GetAttribute("Since")
	deeds.seconds += math.max(
		workspace:GetServerTimeNow() - (if type(since) == "number" then since else 0),
		0
	)
	if not Match.mode().items and score.strokes <= Mastery.target(hole :: any) then
		deeds.bold += 1
	end
	memory.row = if score.strokes <= hole.par then memory.row + 1 else 0
	deeds.pars = math.max(deeds.pars, memory.row)
	if number == #Match.setup().holes then
		deeds.finale = math.max(hole.par - score.strokes, 0)
	end
end

local function holeEnded()
	for _, racer in Racers.list do
		if racer.player then
			local memory = memoryOf(racer.userId)
			memory.worst = math.max(memory.worst, racer.record:GetAttribute("Place") :: number? or 0)
		end
	end
end

local function complete(racer: Racer, place: number): Deeds
	local memory = memoryOf(racer.userId)
	local deeds = memory.deeds
	deeds.place = place
	deeds.there, deeds.missed = 0, 0
	for _, score in racer.holes do
		if score.outcome == "Late" then
			deeds.missed += 1
		else
			deeds.there += 1
		end
	end
	-- Guests stand behind the others until they were there for half of the holes; that is no comeback.
	deeds.climb = if place > 0 and deeds.missed == 0 then math.max(memory.worst - place, 0) else 0
	return deeds
end

local function matchEnded(results: { Match.Result })
	local places: { [Racer]: number } = {}
	for _, result in results do
		places[result.racer] = result.place
	end
	local people: { Racer } = {}
	for _, racer in Racers.list do
		if racer.player then
			table.insert(people, racer)
		end
	end
	-- Whoever is further behind chooses first when two stand out equally.
	table.sort(people, function(a: Racer, b: Racer): boolean
		local first, second = places[a] or math.huge, places[b] or math.huge
		return if first ~= second then first > second else a.id < b.id
	end)
	local deeds: { Deeds } = {}
	for index, racer in people do
		deeds[index] = complete(racer, places[racer] or 0)
	end
	for index, title in Titles.give(deeds) do
		given[people[index].userId] = title
		Racers.set(people[index], "Title", title)
	end
end

function Deeds.start()
	Match.matchStarted:connect(function()
		table.clear(memories)
		table.clear(given)
		sunkOn = 0
		for _, racer in Racers.list do
			Racers.set(racer, "Title", "")
		end
	end)
	Match.finished:connect(finished)
	Match.holeEnded:connect(holeEnded)
	Match.matchEnded:connect(matchEnded)
	Racers.added:connect(function(racer: Racer)
		Racers.set(racer, "Title", given[racer.userId] or "")
	end)
end

return Deeds
