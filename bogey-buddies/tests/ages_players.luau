--[[
	A child, a casual adult and an expert play the real rules on a hole, with every level of help. docs/AGES.md explains
	what they stand for. The table there comes from
		rosim tests/ages_players.luau <rounds> <hole id ...>
	which prints one line per hole: par, then strokes/share of holes finished for every person and level.
]]

local function run(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local Modules = run("sim/lib/modules.luau")
local shared = Modules.mount("src/shared", "Shared")
local solver = Modules.mount("tools/solver", "Solver", { shared = shared, host = host })
local BallSim = shared("Physics/BallSim")
local BotBrain = shared("Bot/BotBrain")
local Caddie = shared("Bot/Caddie")
local Config = shared("Config")
local Dice = solver("Dice")
local Hole = solver("Hole")
local Modes = shared("Modes")
local Personalities = shared("Bot/Personalities")
local PhysicsConfig = shared("Physics/PhysicsConfig")
local Route = shared("Bot/Route")

local RATE = PhysicsConfig.TICK_RATE
-- Whoever sees the line pulls back and forth and keeps the best of so many looks ...
local LOOKS = 3
-- ... and then this share of the usual error is left, from the hand that lets go.
local HAND = 0.3
local TICKS_BETWEEN_THOUGHTS = 6

local Players = {
	PEOPLE = { "child", "casual", "expert" },
	-- "blind": all the help, but this player never looks at the picture; only the cup pulls.
	LEVELS = { "none", "some", "big", "blind" },
}

local SKILLS = {
	child = { effort = 0, aimError = 8, powerError = 0.25, timingError = 0.4 },
	casual = Personalities.skills.casual,
	expert = Personalities.skills.good,
}

local function bell(random)
	return math.sqrt(-2 * math.log(math.max(random(), 1e-6))) * math.cos(2 * math.pi * random())
end

-- How good the end of the whole line looks, less is better.
local function ghost(hole, from, tick, heading, power)
	local ball, last, lost = table.clone(from), tick + PhysicsConfig.MAX_SHOT_TICKS, false
	BallSim.strike(ball, Caddie.direction(heading), power)
	repeat
		BallSim.step(hole.world, ball, tick)
		tick += 1
		lost = lost or ball.state == BallSim.HAZARD
	until lost or ball.ready or ball.state == BallSim.SUNK or tick > last
	return if ball.state == BallSim.SUNK
		then -1
		elseif lost then math.huge
		else Route.remaining(hole.route, ball.pos)
end

-- Where the ball really goes, for somebody who wanted to play `plan`.
local function pull(hole, skill, level, plan, ball, tick, random)
	local aim, force = math.rad(skill.aimError), skill.powerError
	local function off(share)
		return bell(random) * aim * share, 1 + bell(random) * force * share
	end
	local heading, power = plan.heading, plan.power
	local best = math.huge
	for _ = 1, LOOKS do
		local turn, factor = off(1)
		local tried = math.clamp(plan.power * factor, 0.01, 1)
		local worth = if level == "some"
			then math.abs(turn)
			else ghost(hole, ball, tick, plan.heading + turn, tried)
		if worth < best then
			best, heading, power = worth, plan.heading + turn, tried
		end
	end
	local turn, factor = off(HAND)
	if level == "some" then
		-- The short line shows the direction, but hardly how far the ball goes.
		_, factor = off(1)
		power = plan.power
	end
	return Caddie.direction(heading + turn), math.clamp(power * factor, 0.01, 1)
end

-- One round of one hole by the rules of Classic. Returns the strokes and whether the ball is in the cup.
function Players.round(hole, person, level, random)
	local rules, skill = Modes.Classic, SKILLS[person]
	local timeUp = (rules.baseSeconds + rules.parSeconds * hole.par) * RATE
	local who = { name = person, skill = skill, patience = 4, boldness = 0.5, mischief = 0 }
	local brain = BotBrain.new(hole.world, hole.file, who, random, hole.caddie)
	local ball, tick = table.clone(hole.tee), 0
	ball.cupPull = if level == "big" or level == "blind" then Config.BIG_HELP_PULL else 0
	for stroke = 1, rules.strokeLimit do
		local shot, plan
		while tick < timeUp do
			shot = brain:think(ball, tick, math.huge)
			if shot then
				break
			end
			plan = if ball.ready then brain.plan or plan else nil
			for _ = 1, TICKS_BETWEEN_THOUGHTS do
				BallSim.step(hole.world, ball, tick)
				tick += 1
			end
		end
		if not shot then
			break
		end
		local direction, power = shot.direction, shot.power
		if plan and (level == "some" or level == "big") then
			direction, power = pull(hole, skill, level, plan, ball, tick, random)
		end
		BallSim.strike(ball, direction, power)
		repeat
			BallSim.step(hole.world, ball, tick)
			tick += 1
		until ball.ready or ball.state == BallSim.SUNK or tick > timeUp + 60 * RATE
		if ball.state == BallSim.SUNK then
			return stroke, true
		end
	end
	return rules.strokeLimit, false
end

-- `file`: the table of a hole file.
function Players.load(file)
	return Hole.new(file)
end

-- Average strokes (the limit for a hole that is not finished) and the share of finished holes.
function Players.play(hole, person, level, rounds)
	local strokes, holed = 0, 0
	for round = 1, rounds do
		local count, done = Players.round(hole, person, level, Dice.new(round * 7919 + 13))
		strokes += count
		holed += if done then 1 else 0
	end
	return strokes / rounds, holed / rounds
end

local rounds = tonumber(host.args[1])
if rounds then
	for index = 2, #host.args do
		local id = host.args[index]
		local hole = Players.load(host.jsonDecode(host.readFile(`assets/holes/{id}.json`)))
		local line = { id, tostring(hole.par) }
		for _, person in Players.PEOPLE do
			for _, level in Players.LEVELS do
				table.insert(line, string.format("%.2f/%.2f", Players.play(hole, person, level, rounds)))
			end
		end
		print(table.concat(line, " "))
	end
end

return Players
