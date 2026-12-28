--!strict
--[[
	Watches the people play and reports what they achieve, for the missions and for the titles at the podium:
	Feats.start(function(player, what, amount)). What can be reported is listed in Shared/Missions (`counts`), and in
	Deeds what only the titles need.

	It reads the events of the ball simulation when a ball comes to rest, sinks or is lost, so it costs nothing while
	balls roll.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local BallSim = require(Shared.Physics.BallSim)
local Balls = require(script.Parent.Parent.Balls)
local HoleSim = require(Shared.Netcode.HoleSim)
local Gallery = require(script.Parent.Parent.Gallery)
local Items = require(script.Parent.Parent.Items)
local Match = require(script.Parent.Parent.Match)
local Missions = require(Shared.Missions)
local Racers = require(script.Parent.Parent.Racers)
local Rules = require(Shared.Rules)

type Racer = Racers.Racer
type Report = (player: Player, what: string, amount: number) -> ()

-- One person on one hole.
type Track = {
	hits: number, -- all of them, also those before "Restart"
	from: Vector3?, -- where the rolling ball was hit from
	power: number, -- of that hit, 0 to 1
	bounces: number, -- off walls, since the last hit
	touched: number, -- walls on this hole
	splashes: number,
}

local FAR = 25 -- studs between the ball and the cup
local ROLL = 45 -- studs from hit to rest
local HARD, SOFT = 0.62, 0.14 -- power of a hit
local FULL = HoleSim.packPower(1)
local CHEER_PAUSE = 1.5 -- seconds between two that count

local Feats = {}

local tracks: { [Racer]: Track } = {}
-- Good holes in a row, by racer.
local streaks: { [Racer]: { under: number, par: number } } = {}
local lastCheer: { [Player]: number } = {}
-- Courses somebody has played on today, by UserId.
local visited: { [number]: { day: number, courses: { [string]: boolean } } } = {}

local function trackOf(racer: Racer): Track
	local track = tracks[racer]
	if track then
		return track
	end
	local new: Track = { hits = 0, from = nil, power = 0, bounces = 0, touched = 0, splashes = 0 }
	tracks[racer] = new
	return new
end

-- Hits on the current hole that really happened, however often it was started again.
function Feats.hits(racer: Racer): number
	return trackOf(racer).hits
end

-- How hard the ball was hit just now.
local function powerOf(racer: Racer): number
	local hole = Balls.hole
	local entry = hole and hole.server.sim.entries[racer.id]
	if entry then
		for index = #entry.ops, 1, -1 do
			local op = entry.ops[index]
			if op.kind == "Shot" then
				return op.power / FULL
			end
		end
	end
	return 0.5
end

-- What the ball went through since the last time.
local function hear(racer: Racer, report: Report)
	local player, hole = racer.player, Balls.hole
	local entry = hole and hole.server.sim.entries[racer.id]
	if not player or not entry then
		return
	end
	local track = trackOf(racer)
	local counts: { [string]: number } = {}
	local function note(what: string)
		counts[what] = (counts[what] or 0) + 1
	end
	for _, event in entry.events do
		if event.kind == "Bounce" then
			track.bounces += 1
			track.touched += 1
			note("Bounce")
		elseif event.kind == "Splash" then
			track.splashes += 1
			note("Splash")
		elseif event.kind == "Kick" or event.kind == "Boost" then
			note(event.kind)
		elseif event.kind == "LipOut" then
			note("Lip")
		elseif event.kind == "CannonFire" or event.kind == "Portal" then
			note("Fly")
		end
	end
	table.clear(entry.events)
	if counts.Fly then
		-- A portal reports both of its ends.
		counts.Fly = math.max(counts.Fly // 2, 1)
	end
	local ball = entry.ball
	if track.from and (ball.state == BallSim.REST or ball.state == BallSim.SUNK) then
		local way = (ball.pos - track.from) * Vector3.new(1, 0, 1)
		if way.Magnitude >= ROLL then
			note("Roll")
		end
		counts.RollStuds = way.Magnitude
		if ball.state == BallSim.SUNK then
			counts.PuttStuds = way.Magnitude
			if track.power >= HARD then
				note("Hard")
			elseif track.power <= SOFT then
				note("Soft")
			end
			if way.Magnitude >= FAR then
				note("Far")
			end
			if track.bounces > 0 then
				note("Bank")
			end
		end
		track.from = nil
	end
	for what, amount in counts do
		report(player, what, amount)
	end
end

local function newCourse(racer: Racer, course: string): boolean
	local today = Missions.today()
	local seen = visited[racer.userId]
	if not seen or seen.day ~= today then
		seen = { day = today, courses = {} }
		visited[racer.userId] = seen
	end
	local new = not seen.courses[course]
	seen.courses[course] = true
	return new
end

-- Call it for every finished hole.
function Feats.finished(racer: Racer, score: Rules.HoleScore, par: number, report: Report)
	local player = racer.player
	if not player then
		return
	end
	hear(racer, report)
	local streak = streaks[racer] or { under = 0, par = 0 }
	streaks[racer] = streak
	if score.outcome ~= "Holed" then
		streak.under, streak.par = 0, 0
		return
	end
	local track = trackOf(racer)
	report(player, "Hole", 1)
	report(player, `{Match.mode().id}Hole`, 1)
	if newCourse(racer, Match.setup().course) then
		report(player, "NewCourse", 1)
	end
	if track.splashes == 0 then
		report(player, "Dry", 1)
	end
	if track.touched == 0 then
		report(player, "Clean", 1)
	end
	if score.strokes == 1 then
		report(player, "Ace", 1)
	elseif score.strokes == 2 then
		report(player, "Two", 1)
	end
	if score.strokes <= 4 then
		report(player, "Few", 1)
	end
	streak.par = if score.strokes <= par then streak.par + 1 else 0
	streak.under = if score.strokes < par then streak.under + 1 else 0
	if streak.par > 0 then
		report(player, "Par", 1)
		if streak.par % 3 == 0 then
			report(player, "TripleParRow", 1)
		end
	end
	if streak.under > 0 then
		report(player, "Birdie", 1)
		if streak.under % 2 == 0 then
			report(player, "DoubleBirdie", 1)
		end
	end
end

function Feats.start(report: Report)
	Match.holeStarted:connect(function()
		table.clear(tracks)
	end)
	Match.matchStarted:connect(function()
		table.clear(streaks)
	end)
	Racers.removed:connect(function(racer: Racer)
		tracks[racer] = nil
		streaks[racer] = nil
		if racer.player then
			lastCheer[racer.player] = nil
		end
	end)
	Balls.struck:connect(function(racer: Racer)
		local ball = Balls.of(racer)
		if racer.player and ball then
			local track = trackOf(racer)
			track.hits += 1
			track.bounces = 0
			track.from = ball.lastRest
			track.power = powerOf(racer)
			report(racer.player, "Putt", 1)
		end
	end)
	Balls.changed:connect(function(racer: Racer, state: number)
		if state ~= BallSim.MOVING then
			hear(racer, report)
		end
	end)

	local voted: { [Racer]: boolean } = {}
	Match.matchEnded:connect(function()
		table.clear(voted)
	end)
	Match.voteCast:connect(function(racer: Racer)
		if racer.player and not voted[racer] then
			voted[racer] = true
			report(racer.player, "Vote", 1)
		end
	end)

	Items.used:connect(function(racer: Racer)
		if racer.player then
			report(racer.player, "Item", 1)
		end
	end)
	Gallery.reacted:connect(function(racer: Racer)
		local player, now = racer.player, os.clock()
		if player and now - (lastCheer[player] or 0) >= CHEER_PAUSE then
			lastCheer[player] = now
			report(player, "Cheer", 1)
		end
	end)
end

return Feats
