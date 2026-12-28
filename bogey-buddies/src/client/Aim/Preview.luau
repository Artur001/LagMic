--!strict
--[[
	Works out where the ball would roll, with the real ball simulation and the obstacles where they will be.

	That takes more time than one frame of a phone can spare, so it is done in small slices. A finished path stays valid
	until the next one is ready; whoever draws it turns it to the newest direction meanwhile (`yaw` says what it was made
	for).

	How far it looks is `share`, and that depends on how much help the player wants (PreviewLevel): 0 is only a short arrow,
	a number up to 1 is that share of the way on level turf and ends soon after the first wall, Preview.WHOLE goes on until
	the ball stops and tells how it ends.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local BallSim = require(Shared.Physics.BallSim)
local HoleSim = require(Shared.Netcode.HoleSim)
local PhysicsConfig = require(Shared.Physics.PhysicsConfig)
local World = require(Shared.Physics.World)

-- How the shot ends: "Cut" when the path stops before the ball does.
export type Ending = "Sink" | "Lost" | "Rest" | "Cut"

export type Path = {
	points: { Vector3 }, -- on the floor, in the space of the hole
	normals: { Vector3 },
	lengths: { number }, -- way from the ball to each point
	count: number,
	total: number,
	yaw: number,
	power: number,
	ending: Ending,
	stop: Vector3, -- the middle of the ball at the end
}

type Data = {
	path: Path, -- the last finished one, count 0 = none
	_next: Path, -- being worked on
	_world: World.World?,
	_ball: BallSim.Ball,
	_busy: boolean,
	_tick: number,
	_limit: number,
	_whole: boolean,
	_jumped: boolean, -- went through a portal or a cannon: the line ends there, the ball does not
	_last: Vector3,
	_bounces: number,
	_madeAt: number, -- the clock and place the finished path starts from
	_madeFrom: Vector3,
}

local Preview = {
	WHOLE = math.huge, -- a `share`: until the ball stops
}
Preview.__index = Preview

export type Preview = typeof(setmetatable({} :: Data, Preview))

local ROLL, DRAG = 7, 0.55 -- level turf
local SHORTEST, ARROW = 2.6, 5.5
local POINT_EVERY = 0.4
local MAX_TICKS = 420
local HOVER = 0.07
local AFTER_BOUNCE = 4
-- A ball that a wall throws up into the air may fly out of the hole: after so many ticks nobody needs its line.
local HOP = 16
-- With moving obstacles the path is out of date after this many ticks.
local FRESH = 5
local TICKS_PER_LOOK = 6 -- how often to look at the clock

local magnitude = vector.magnitude

local LOSES = { Splash = true, Out = true }
local JUMPS = { Portal = true, CannonLoad = true, BubblePop = true }

local events: { BallSim.Event } = {}

local function newPath(): Path
	return {
		points = {},
		normals = {},
		lengths = {},
		count = 0,
		total = 0,
		yaw = 0,
		power = 0,
		ending = "Cut",
		stop = Vector3.zero,
	}
end

function Preview.new(): Preview
	return setmetatable(
		{
			path = newPath(),
			_next = newPath(),
			_world = nil,
			_ball = BallSim.newBall(Vector3.zero),
			_busy = false,
			_tick = 0,
			_limit = 0,
			_whole = false,
			_jumped = false,
			_last = Vector3.zero,
			_bounces = 0,
			_madeAt = -1,
			_madeFrom = Vector3.zero,
		} :: Data,
		Preview
	)
end

-- How far a ball rolls on level turf after a shot with this power.
function Preview.reach(power: number): number
	local v = BallSim.launchSpeed(power)
	return v / DRAG - ROLL / DRAG ^ 2 * math.log(1 + DRAG * v / ROLL)
end

function Preview.clear(self: Preview)
	self.path.count, self._next.count = 0, 0
	self._busy = false
	self._madeAt = -1
	self._world = nil
end

local function add(path: Path, ball: BallSim.Ball, length: number)
	local count = path.count + 1
	local normal = if ball.airTicks == 0 then ball.groundNormal else Vector3.yAxis
	path.count = count
	path.points[count] = ball.pos - normal * (ball.radius - HOVER)
	path.normals[count] = normal
	path.lengths[count] = length
	path.total = length
end

local function begin(
	self: Preview,
	world: World.World,
	ball: BallSim.Ball,
	clock: number,
	yaw: number,
	power: number,
	share: number
)
	BallSim.assign(self._ball, ball)
	-- Exactly what the shot will be: the network rounds direction and power.
	local direction = HoleSim.direction(HoleSim.packYaw(Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))))
	BallSim.strike(self._ball, direction, HoleSim.packPower(power) / 65535)
	local path = self._next
	path.count, path.total, path.yaw, path.power, path.ending = 0, 0, yaw, power, "Cut"
	self._world, self._busy = world, true
	self._tick, self._madeAt, self._madeFrom = clock, clock, ball.pos
	self._whole, self._jumped = share == Preview.WHOLE, false
	self._limit = if share > 0 then math.max(Preview.reach(power) * share, SHORTEST) else ARROW
	self._last, self._bounces = ball.pos, 0
	add(path, ball, 0)
end

local function finish(self: Preview)
	self._busy = false
	self._next.stop = self._ball.pos
	self.path, self._next = self._next, self.path
end

-- One tick of the simulation. Returns false when the path is complete.
local function advance(self: Preview, world: World.World): boolean
	local ball, path, whole = self._ball, self._next, self._whole
	BallSim.step(world, ball, self._tick, events)
	self._tick += 1
	local corner, over = false, false
	for _, event in events do
		if event.kind == "Sink" then
			path.ending, over = "Sink", true
		elseif LOSES[event.kind] then
			path.ending, over = "Lost", true
		elseif JUMPS[event.kind] then
			self._jumped = true
			over = over or not whole
		elseif event.kind == "Kick" or (event.kind == "Bounce" and event.speed > 2) then
			self._bounces += 1
			corner = true
			if self._bounces == 1 then
				self._limit = math.min(self._limit, path.total + AFTER_BOUNCE)
			end
			over = over or (self._bounces > 1 and not whole)
		end
	end
	table.clear(events)
	if over then
		if path.ending == "Lost" and not self._jumped then
			add(path, ball, path.total + magnitude(ball.pos - self._last))
		end
		return false
	elseif self._jumped then
		return not ball.ready and self._tick - self._madeAt < PhysicsConfig.MAX_SHOT_TICKS
	elseif not whole and self._bounces > 0 and ball.airTicks > HOP then
		return false
	end
	local moved = magnitude(ball.pos - self._last)
	local stopped = ball.ready or ball.state ~= BallSim.MOVING
	if moved >= POINT_EVERY or corner or (stopped and moved > 0.05) then
		add(path, ball, path.total + moved)
		self._last = ball.pos
	end
	if stopped then
		path.ending = "Rest"
		return false
	elseif whole then
		return self._tick - self._madeAt < PhysicsConfig.MAX_SHOT_TICKS
	end
	return path.total < self._limit and self._tick - self._madeAt < MAX_TICKS
end

--[[
	Call every frame while aiming. Starts over when something changed and works for at most `budget` seconds.
	`share`: 0, a share of the way of a level shot, or Preview.WHOLE.
]]
function Preview.update(
	self: Preview,
	world: World.World,
	ball: BallSim.Ball,
	clock: number,
	yaw: number,
	power: number,
	share: number,
	budget: number
)
	local stop = os.clock() + budget
	if self._world ~= world then
		self:clear()
	end
	if not self._busy then
		local path = self.path
		local fresh = path.count > 0
			and math.abs(path.yaw - yaw) < 1e-5
			and math.abs(path.power - power) < 1e-4
			and magnitude(self._madeFrom - ball.pos) < 0.01
			and (#world.movers == 0 or clock - self._madeAt < FRESH)
		if fresh then
			return
		end
		begin(self, world, ball, clock, yaw, power, share)
	end
	while true do
		for _ = 1, TICKS_PER_LOOK do
			if not advance(self, world) then
				finish(self)
				return
			end
		end
		if os.clock() > stop then
			return
		end
	end
end

return Preview
