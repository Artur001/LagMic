--!strict
--[[
	The balls of the current hole on the server: receives shots, runs the simulation and sends the
	results to every client that has loaded the hole. Who may play and what a hit means is decided
	by Match through `mayShoot` and the signals.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local BallSim = require(Shared.Physics.BallSim)
local Codec = require(Shared.Netcode.Codec)
local Config = require(Shared.Config)
local Content = require(Shared.Content)
local HoleData = require(Shared.Physics.HoleData)
local HoleSim = require(Shared.Netcode.HoleSim)
local PhysicsConfig = require(Shared.Physics.PhysicsConfig)
local Racers = require(script.Parent.Racers)
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Signal)
local SimServer = require(Shared.Netcode.SimServer)
local World = require(Shared.Physics.World)

type Racer = Racers.Racer

export type Hole = {
	id: string,
	serial: number,
	epoch: number, -- server time at tick 0
	data: HoleData.HoleData,
	world: World.World,
	server: SimServer.Server,
}

local Balls = {
	struck = Signal.new(), -- (racer): a shot counted
	changed = Signal.new(), -- (racer, state): came to rest, sank, was lost, ...
	stepped = Signal.new(), -- (clock): after every step of the simulation
	hole = nil :: Hole?,
	-- (racer, server time at which the shot was made, nil = now)
	mayShoot = function(_racer: Racer, _time: number?): boolean
		return false
	end,
}

-- Which hole each client has loaded; only those get messages about it.
local loaded: { [Player]: number } = {}

local function flush(hole: Hole)
	for _, message in SimServer.flush(hole.server) do
		local remote: any = if message.reliable then Remotes.Ball else Remotes.Snapshot
		if message.to then
			local racer = Racers.byId(message.to)
			if racer and racer.player and loaded[racer.player] == hole.serial then
				remote:FireClient(racer.player, message.data)
			end
		else
			for player, serial in loaded do
				if serial == hole.serial then
					remote:FireClient(player, message.data)
				end
			end
		end
	end
end

function Balls.clockAt(hole: Hole, time: number): number
	return math.max(math.floor((time - hole.epoch) * PhysicsConfig.TICK_RATE), 0)
end

-- Seconds a racer has been on this hole's clock.
function Balls.seconds(hole: Hole): number
	return hole.server.sim.clock / PhysicsConfig.TICK_RATE
end

function Balls.open(id: string, serial: number, collisions: boolean): Hole
	local data = Content.physics(id)
	local world = World.new(data)
	local hole: Hole = {
		id = id,
		serial = serial,
		epoch = workspace:GetServerTimeNow(),
		data = data,
		world = world,
		server = SimServer.new(world, serial, collisions),
	}
	Balls.hole = hole
	return hole
end

function Balls.close()
	Balls.hole = nil
end

function Balls.teeSpot(hole: Hole): Vector3
	return hole.data.tee + Vector3.new(0, PhysicsConfig.BALL_RADIUS + 0.01, 0)
end

-- How much the cup helps on this hole. Party items go back to it.
local function decidePull(racer: Racer)
	racer.pull = if racer.record:GetAttribute("Help") == "big" then Config.BIG_HELP_PULL else 0
	local ball = Balls.of(racer)
	if ball and ball.cupPull ~= racer.pull then
		Balls.act(racer, "Set", { field = "cupPull", value = racer.pull })
	end
end

-- Puts a racer's ball on the tee, the place where the help for a hole is decided.
function Balls.tee(racer: Racer)
	local hole = Balls.hole
	if hole then
		if hole.server.seats[racer.id] then
			SimServer.place(hole.server, racer.id, Balls.teeSpot(hole))
		else
			SimServer.join(hole.server, racer.id, Balls.teeSpot(hole))
		end
	end
	decidePull(racer)
end

function Balls.remove(racer: Racer)
	if Balls.hole then
		SimServer.leave(Balls.hole.server, racer.id)
	end
end

function Balls.of(racer: Racer): BallSim.Ball?
	local hole = Balls.hole
	return if hole then SimServer.ball(hole.server, racer.id) else nil
end

-- Back to where the ball was hit from.
function Balls.putBack(racer: Racer)
	local hole, ball = Balls.hole, Balls.of(racer)
	if hole and ball and ball.state ~= BallSim.SUNK then
		SimServer.place(hole.server, racer.id, ball.lastRest)
	end
end

-- For bots and party items: does something to a ball now.
function Balls.act(racer: Racer, kind: HoleSim.OpKind, fields: { [string]: any }?)
	local hole = Balls.hole
	if hole then
		SimServer.act(hole.server, racer.id, HoleSim.op(kind, hole.server.sim.clock, fields))
	end
end

-- A bot's shot. Returns false when the ball cannot be hit now.
function Balls.shoot(racer: Racer, direction: Vector3, power: number): boolean
	local ball = Balls.of(racer)
	if not ball or not ball.ready or not Balls.mayShoot(racer) then
		return false
	end
	Balls.act(racer, "Shot", {
		yaw = HoleSim.packYaw(direction),
		power = HoleSim.packPower(power),
		pos = ball.pos,
		stance = ball.state,
	})
	Balls.struck:fire(racer)
	return true
end

local function receiveShot(player: Player, data: unknown)
	local racer, hole = Racers.of(player), Balls.hole
	local message = Codec.decode(data)
	if not racer or not hole or not message or message.type ~= Codec.SHOT then
		return
	end
	Racers.touch(racer)
	if message.serial ~= hole.serial % 256 then
		return
	elseif not Balls.mayShoot(racer, hole.epoch + message.clock / PhysicsConfig.TICK_RATE) then
		SimServer.reject(hole.server, racer.id, message.nonce)
	elseif SimServer.shoot(hole.server, racer.id, message) == "Hit" then
		Balls.struck:fire(racer)
	end
end

local function receiveAim(player: Player, data: unknown)
	local racer, hole = Racers.of(player), Balls.hole
	local message = Codec.decode(data)
	if racer and hole and message and message.type == Codec.AIM then
		SimServer.aim(hole.server, racer.id, message)
	end
end

-- A client has built the hole and wants to know where all balls are.
function Balls.ready(player: Player, serial: unknown)
	local hole = Balls.hole
	if hole and serial == hole.serial then
		loaded[player] = hole.serial
		Remotes.Ball:FireClient(player, SimServer.sync(hole.server))
	end
end

function Balls.init()
	-- The saved settings of a player arrive a moment after the first ball: whoever has not hit it yet still gets the help.
	-- Whoever hit the ball with this help once, does not go into the world lists with this match.
	Balls.struck:connect(function(racer: Racer)
		racer.helped = racer.helped or racer.pull > 0
	end)
	Racers.added:connect(function(racer: Racer)
		racer.record:GetAttributeChangedSignal("Help"):Connect(function()
			if racer.status == "Playing" and racer.strokes == 0 then
				decidePull(racer)
			end
		end)
	end)
	Racers.removed:connect(Balls.remove)
	Players.PlayerRemoving:Connect(function(player)
		loaded[player] = nil
	end)
	Remotes.Shot.OnServerEvent:Connect(receiveShot)
	Remotes.Snapshot.OnServerEvent:Connect(receiveAim)

	RunService.Heartbeat:Connect(function()
		local hole = Balls.hole
		if not hole then
			return
		end
		local changes, hits = SimServer.step(hole.server, Balls.clockAt(hole, workspace:GetServerTimeNow()))
		flush(hole)
		for _, id in hits do
			local racer = Racers.byId(id)
			if racer then
				Balls.struck:fire(racer)
			end
		end
		for _, change in changes do
			local racer = Racers.byId(change.id)
			if racer then
				Balls.changed:fire(racer, change.state)
			end
		end
		Balls.stepped:fire(hole.server.sim.clock)
	end)
end

return Balls
