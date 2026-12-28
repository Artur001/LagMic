--!strict
--[[
	Looks for the power that brings the ball from here to the cup in the direction the player aims at, for the glow on the
	power ring. It tries shots with the real simulation, a few ticks per frame. Moving obstacles are left out: the glow
	answers "how hard", not "when".

	When no shot in this direction can reach the cup, the answer is the power that leads furthest along the way.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local BallSim = require(Shared.Physics.BallSim)
local PhysicsConfig = require(Shared.Physics.PhysicsConfig)
local Preview = require(script.Parent.Preview)
local Route = require(Shared.Bot.Route)
local World = require(Shared.Physics.World)

type Data = {
	power: number?, -- the answer, nil while there is none for this spot
	drops: boolean, -- the ball would go in with it
	_world: World.World?,
	_still: World.World, -- the same without moving obstacles
	_route: Route.Route,
	_spot: Vector3,
	_yaw: number, -- what the answer, or the search that is running, is for
	_ball: BallSim.Ball,
	_tick: number,
	_queue: { number }, -- powers to try
	_next: number,
	_refined: boolean,
	_best: number,
	_bestValue: number,
	_busy: boolean,
}

local PreviewPower = {}
PreviewPower.__index = PreviewPower

export type PreviewPower = typeof(setmetatable({} :: Data, PreviewPower))

-- First guesses, as multiples of the power that would do on level turf, the most likely first; then finer steps.
local GUESSES = { 1, 1.18, 0.85, 1.4, 0.7, 1.75, 0.5 }
local FINER = { 0.94, 1.06, 0.89, 1.11 }
local ARRIVE = 4 -- studs a good putt would roll on behind the cup
local NEW_AIM = math.rad(2.5) -- a new search when the player turned this far
local TICKS_PER_LOOK = 6
local SUNK, LOST = 1, -1e6

local events: { BallSim.Event } = {}

function PreviewPower.new(): PreviewPower
	return setmetatable(
		{
			power = nil,
			drops = false,
			_world = nil,
			_still = nil :: any,
			_route = nil :: any,
			_spot = Vector3.zero,
			_yaw = 0,
			_ball = BallSim.newBall(Vector3.zero),
			_tick = 0,
			_queue = {},
			_next = 1,
			_refined = false,
			_best = 0,
			_bestValue = 0,
			_busy = false,
		} :: Data,
		PreviewPower
	)
end

function PreviewPower.clear(self: PreviewPower)
	self._world, self._busy, self.power = nil, false, nil
end

-- The power that rolls this far on level turf.
local function powerFor(distance: number): number
	local low, high = 0, 1
	for _ = 1, 12 do
		local middle = (low + high) / 2
		if Preview.reach(middle) < distance then
			low = middle
		else
			high = middle
		end
	end
	return high
end

local function fill(self: PreviewPower, middle: number, factors: { number })
	table.clear(self._queue)
	self._next = 1
	for _, factor in factors do
		local power = math.clamp(middle * factor, 0.02, 1)
		if not table.find(self._queue, power) then
			table.insert(self._queue, power)
		end
	end
end

local function strike(self: PreviewPower, ball: BallSim.Ball)
	BallSim.assign(self._ball, ball)
	local yaw = self._yaw
	BallSim.strike(self._ball, Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)), self._queue[self._next])
	self._tick = 0
end

local function begin(
	self: PreviewPower,
	world: World.World,
	ball: BallSim.Ball,
	yaw: number,
	path: { { number } }?
)
	if self._world ~= world then
		self._world = world
		self._still = table.clone(world)
		self._still.movers = {}
		self._route = Route.new(world, path)
	end
	self._spot, self._yaw, self._busy = ball.pos, yaw, true
	self._refined, self._best, self._bestValue = false, 0, -math.huge
	fill(self, powerFor(Route.remaining(self._route, ball.pos) + ARRIVE), GUESSES)
	strike(self, ball)
end

-- Goes on with the shot that is being tried. Returns what it is worth once that is known.
local function try(self: PreviewPower): number?
	local ball, value = self._ball, nil :: number?
	BallSim.step(self._still, ball, self._tick, events)
	self._tick += 1
	for _, event in events do
		if event.kind == "Sink" then
			value = SUNK
		elseif event.kind == "Splash" or event.kind == "Out" then
			value = LOST
		end
	end
	table.clear(events)
	if value then
		return value
	elseif ball.ready or self._tick > PhysicsConfig.MAX_SHOT_TICKS then
		return -Route.remaining(self._route, ball.pos)
	end
	return nil
end

--[[
	Call every frame while somebody aims who wants the glow. Works for at most `budget` seconds. The old answer stays until
	the new one is ready, as long as the ball has not moved.
]]
function PreviewPower.update(
	self: PreviewPower,
	world: World.World,
	ball: BallSim.Ball,
	yaw: number,
	path: { { number } }?,
	budget: number
)
	local stop = os.clock() + budget
	if self._world ~= world or vector.magnitude(self._spot - ball.pos) > 0.05 then
		self.power = nil
		begin(self, world, ball, yaw, path)
	elseif not self._busy then
		local turned = (yaw - self._yaw + math.pi) % (2 * math.pi) - math.pi
		if math.abs(turned) < NEW_AIM then
			return
		end
		begin(self, world, ball, yaw, path)
	end
	repeat
		for _ = 1, TICKS_PER_LOOK do
			local value = try(self)
			if not value then
				continue
			end
			if value > self._bestValue then
				self._best, self._bestValue = self._queue[self._next], value
			end
			-- A ball that drops is all we want to know; the glow is wider than the difference.
			if value ~= SUNK and self._next < #self._queue then
				self._next += 1
			elseif value ~= SUNK and not self._refined then
				self._refined = true
				fill(self, self._best, FINER)
			else
				self._busy = false
				self.power, self.drops = self._best, self._bestValue == SUNK
				return
			end
			strike(self, ball)
		end
	until os.clock() > stop
end

return PreviewPower
