--[[
	Lets simulated players play a hole many times, by the rules and with the clock of the game's Classic mode. They think
	with the same brain as the bots in the game, and their errors are those of real beginners, casual and good players.
]]

local BallSim = shared("Physics/BallSim")
local BotBrain = shared("Bot/BotBrain")
local Clusters = require(script.Parent.Clusters)
local Dice = require(script.Parent.Dice)
local Modes = shared("Modes")
local Personalities = shared("Bot/Personalities")
local PhysicsConfig = shared("Physics/PhysicsConfig")
local Route = shared("Bot/Route")

local RATE = PhysicsConfig.TICK_RATE
local THINKING_SECONDS = 4
-- A stroke that brings the ball less than this many studs forward was wasted.
local NO_GAIN = 3
-- A brain is asked for its shot this often, in ticks.
local ASK = 6

local Rounds = {
	LEVELS = { "new", "casual", "good" },
}

local function nearObstacle(hole, pos)
	for _, mover in hole.world.movers do
		if (pos - mover.sweepCenter).Magnitude < mover.sweepRadius + 1 then
			return true
		end
	end
	return false
end

-- Lets the ball lie until its player hits it. Returns the shot and the tick, or nil when the time is up.
local function waitForShot(hole, brain, ball, tick, timeUp)
	while tick < timeUp do
		local shot = brain:think(ball, tick, math.huge)
		if shot then
			return shot, tick
		end
		if ball.ready and ball.state == BallSim.REST and not nearObstacle(hole, ball.pos) then
			tick = if brain.plan then math.max(tick + 1, math.ceil(brain.plan.tick)) else tick + ASK
		else
			for _ = 1, ASK do
				BallSim.step(hole.world, ball, tick)
				tick += 1
			end
		end
	end
	return nil, tick
end

local function playRound(hole, who, random, stats)
	local rules = Modes.Classic
	local timeUp = (rules.baseSeconds + rules.parSeconds * hole.par) * RATE
	local brain = BotBrain.new(hole.world, hole.file, who, random, hole.caddie)
	local ball, tick, strokes = table.clone(hole.tee), 0, 0
	while strokes < rules.strokeLimit do
		local shot
		shot, tick = waitForShot(hole, brain, ball, tick, timeUp)
		if not shot then
			break
		end
		local from = ball.pos
		BallSim.strike(ball, shot.direction, shot.power)
		strokes += 1
		local lost = false
		repeat
			BallSim.step(hole.world, ball, tick)
			tick += 1
			lost = lost or ball.state == BallSim.HAZARD
		until ball.ready or ball.state == BallSim.SUNK or tick > timeUp + 60 * RATE

		stats.strokes += 1
		stats.lost += if lost then 1 else 0
		if ball.state == BallSim.SUNK then
			break
		elseif Route.remaining(hole.route, from) - Route.remaining(hole.route, ball.pos) < NO_GAIN then
			Clusters.add(stats.stuck, from)
		end
	end

	local holed = ball.state == BallSim.SUNK
	stats.rounds += 1
	stats.holed += if holed then 1 else 0
	stats.aces += if holed and strokes == 1 then 1 else 0
	stats.score += if holed then strokes else rules.strokeLimit
	stats.ticks += math.min(tick, timeUp)
end

--[[
	Plays `count` rounds on one level ("new", "casual" or "good"). Returns { average (strokes, the limit for unfinished
	rounds), finished, aces, lost (shares), seconds (per round), stuck (spots where strokes were wasted, with the share
	of all strokes) }.
]]
function Rounds.play(hole, level, count, seed)
	local who = {
		name = level,
		skill = Personalities.skills[level],
		patience = THINKING_SECONDS,
		boldness = 0.5,
		mischief = 0,
	}
	local stats = {
		rounds = 0,
		strokes = 0,
		score = 0,
		holed = 0,
		aces = 0,
		lost = 0,
		ticks = 0,
		stuck = Clusters.new(4),
	}
	for round = 1, count do
		playRound(hole, who, Dice.new(seed * 100003 + round), stats)
	end

	local stuck = {}
	for i, cluster in Clusters.sorted(stats.stuck) do
		if i > 3 then
			break
		end
		stuck[i] = { pos = cluster.pos, share = cluster.count / stats.strokes }
	end
	return {
		average = stats.score / count,
		finished = stats.holed / count,
		aces = stats.aces / count,
		lost = stats.lost / stats.strokes,
		wasted = stats.stuck.total / stats.strokes,
		seconds = stats.ticks / count / RATE,
		stuck = stuck,
	}
end

return Rounds
