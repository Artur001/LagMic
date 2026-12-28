--!strict
--[[
	The best round of one's own as a faint ball to play against (setting "ghost"). Only when nobody else is here, because
	more balls than people would confuse everybody.

	What is kept are the hits: the simulation is exact, so it can roll them again. The ghost starts together with the first
	own hit and does not wait between its hits as long as the player did. On holes with moving obstacles it rolls through
	them as they stood in its own round, which looks right for a ghost.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent.Parent
local Shared = ReplicatedStorage.Shared
local BallSim = require(Shared.Physics.BallSim)
local Frame = require(Client.Frame)
local HoleSim = require(Shared.Netcode.HoleSim)
local Holes = require(script.Parent.Parent.Holes)
local Mastery = require(Shared.Mastery)
local Modes = require(Shared.Modes)
local PhysicsConfig = require(Shared.Physics.PhysicsConfig)
local Settings = require(script.Parent.Parent.Settings)
local State = require(script.Parent.Parent.State)
local Store = require(Client.UI.Pages.Store)

local Ghost = {}

local PAUSE = 0.7 * PhysicsConfig.TICK_RATE -- ticks between two hits
local HIDDEN = CFrame.new(0, 9000, 0)
local SHOWN = 0.62 -- transparency

local best: { [string]: Mastery.Run } = {} -- by hole, of this session
local hits: { Mastery.Hit } = {} -- of the round that is played
local pull = 0

local part: Part? = nil
local ball = BallSim.newBall(Vector3.zero)
local run: Mastery.Run? = nil -- that is shown right now
local index, tick, waiting = 0, 0, 0
local saved = 0 -- time that is not simulated yet, in ticks

local function bestOf(id: string): Mastery.Run?
	local kept = best[id]
	local profile: any = Store.profile
	local old = if profile and profile.runs then Mastery.unpack(profile.runs[id]) else nil
	return if old and (not kept or Mastery.better(old, kept)) then old else kept
end

local function hide()
	run = nil
	if part then
		part.Transparency = 1
		part.CFrame = HIDDEN
	end
end

local function hit(of: Mastery.Run)
	local next = of.hits[index]
	ball.pos, ball.prevPos, ball.lastRest = next.pos, next.pos, next.pos
	ball.vel = Vector3.zero
	ball.state = next.stance
	ball.ready = true
	ball.cupPull = of.pull
	tick, waiting = next.tick, PAUSE
	BallSim.strike(ball, HoleSim.direction(next.yaw), next.power / 65535)
end

-- Whether a round played now may become a best round: with the same balls and rules as next time.
local function fair(): boolean
	local mode = Modes[State.get("Mode") or ""]
	return mode ~= nil and not mode.items and State.get("Collisions") ~= true
end

local function begin(hole: Holes.Hole)
	local shown = if Settings.get("ghost") == true and State.alone() then bestOf(hole.id) else nil
	if not shown then
		return
	end
	run, index, saved = shown, 1, 0
	ball = BallSim.newBall(shown.hits[1].pos)
	hit(shown)
	if not part then
		local new = Instance.new("Part")
		new.Name = "GhostOfBestRound"
		new.Shape = Enum.PartType.Ball
		new.Size = Vector3.one * 2 * PhysicsConfig.BALL_RADIUS
		new.Material = Enum.Material.Neon
		new.Color = Color3.fromHex("CFE8FF")
		new.Anchored = true
		new.CanCollide, new.CanTouch, new.CanQuery, new.CastShadow = false, false, false, false
		new.Parent = workspace
		part = new
	end
	(part :: Part).Transparency = SHOWN
end

local function remember(_: number, hole: Holes.Hole)
	local entry = if hole.sim.me then hole.sim.sim.entries[hole.sim.me] else nil
	local op = if entry then entry.ops[#entry.ops] else nil
	if not entry or not op or op.kind ~= "Shot" then
		return
	end
	if #hits == 0 then
		pull = entry.ball.cupPull
		begin(hole)
	end
	table.insert(hits, { tick = op.tick, yaw = op.yaw, power = op.power, pos = op.pos, stance = op.stance })
end

local function finished(strokes: number)
	local hole = Holes.current
	if hole and fair() and #hits == strokes and strokes > 0 then
		local new: Mastery.Run = { pull = pull, hits = table.clone(hits) }
		if Mastery.better(new, best[hole.id]) then
			best[hole.id] = new
		end
	end
end

local function update(dt: number)
	local hole, shown, body = Holes.current, run, part
	if not hole or not shown or not body then
		return
	end
	saved = math.min(saved + dt * PhysicsConfig.TICK_RATE, 12)
	while saved >= 1 do
		saved -= 1
		if ball.state == BallSim.SUNK then
			hide()
			return
		elseif ball.ready and ball.state ~= BallSim.MOVING then
			waiting -= 1
			if waiting <= 0 then
				index += 1
				if not shown.hits[index] then
					hide()
					return
				end
				hit(shown)
			end
		else
			BallSim.step(hole.world, ball, tick)
			tick += 1
		end
	end
	body.CFrame = CFrame.new(hole.origin + ball.pos)
end

function Ghost.start()
	Holes.shot:connect(remember)
	Holes.closed:connect(function()
		hide()
		table.clear(hits)
	end)
	State.racerChanged:connect(function(record: State.Record, attribute: string)
		if record ~= State.me() then
			return
		elseif attribute == "Strokes" and record:GetAttribute("Strokes") == 0 then
			-- "Restart": the same hole once more.
			hide()
			table.clear(hits)
		elseif attribute == "Status" and record:GetAttribute("Status") == "Holed" then
			finished(record:GetAttribute("Strokes") :: number? or 0)
		end
	end)
	Settings.watch("ghost", function(on)
		if on ~= true then
			hide()
		end
	end)
	Frame.on("Balls", update)
end

return Ghost
