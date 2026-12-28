--!native
--!strict
--!optimize 2
--[[
	All balls of one hole on a shared clock.

	The clock counts ticks since the hole began. The server and every client run their own HoleSim
	and feed it the same operations ("ball 3 was hit at tick 812, this way, this hard"). The physics
	gives the same answer everywhere, so positions hardly ever have to be sent.

	Operations may arrive late. The sim then goes back to that tick, applies the operation and
	catches up, so everybody ends up with the same story no matter when they heard about it.
]]

local BallSim = require(script.Parent.Parent.Physics.BallSim)
local PhysicsConfig = require(script.Parent.Parent.Physics.PhysicsConfig)
local World = require(script.Parent.Parent.Physics.World)

export type Ball = BallSim.Ball
export type Event = BallSim.Event

export type OpKind =
	"Shot" -- yaw, power, pos, stance
	| "Place" -- pos: put down somewhere, ready to be hit
	| "Hop" -- power: upward speed
	| "Push" -- yaw, power: sideways speed
	| "Freeze"
	| "Set" -- field, value: one of the ball's modifiers

export type Op = {
	kind: OpKind,
	tick: number, -- applied right before this tick is simulated
	seq: number, -- the server numbers the operations of each ball; PENDING while only predicted
	nonce: number, -- the client's own number for a shot, 0 for everything else
	yaw: number, -- 0..65535 is a full turn, 0 looks along -Z
	power: number, -- Shot: 0..65535, otherwise studs/s
	pos: Vector3,
	stance: number, -- the state the ball was hit in: resting, riding on something, frozen
	field: string,
	value: number,
}

export type Entry = {
	id: number,
	ball: Ball, -- at sim.clock
	born: number, -- the first clock it existed at
	states: { Ball }, -- ring buffer: at clock n, before the operations of tick n
	ops: { Op }, -- recent ones, by tick
	oldSeq: number, -- number of the last operation that is no longer in `ops`
	events: { Event }, -- waiting to be drained
	heard: { [string]: number }, -- tick of the last drained event of each kind
}

export type Sim = {
	world: World.World,
	clock: number, -- ticks completed
	entries: { [number]: Entry },
	list: { Entry }, -- by id, so that collisions are resolved in the same order everywhere
	collisions: boolean,
	keepSunk: boolean, -- the server never takes back a finished ball
	replaying: boolean,
}

local HoleSim = {
	-- How far back the past is known, in ticks.
	HISTORY = 192,
	PENDING = math.huge,
	-- Balls this close to the tee pass through each other.
	TEE_RADIUS = 3,
}

local HISTORY = HoleSim.HISTORY
local PENDING = HoleSim.PENDING
local TAU = 2 * math.pi
-- The same event a few ticks earlier or later in a corrected past is not played twice.
local ECHO_TICKS = 10
-- Events discovered this long after they happened are not worth playing any more.
local STALE_TICKS = 48

local SUNK, MOVING, REST = BallSim.SUNK, BallSim.MOVING, BallSim.REST
local assign, step, collide = BallSim.assign, BallSim.step, BallSim.collide

function HoleSim.new(world: World.World, collisions: boolean?, keepSunk: boolean?): Sim
	return {
		world = world,
		clock = 0,
		entries = {},
		list = {},
		collisions = collisions == true,
		keepSunk = keepSunk == true,
		replaying = false,
	}
end

function HoleSim.op(kind: OpKind, tick: number, fields: { [string]: any }?): Op
	local op: Op = {
		kind = kind,
		tick = tick,
		seq = PENDING,
		nonce = 0,
		yaw = 0,
		power = 0,
		pos = Vector3.zero,
		stance = REST,
		field = "",
		value = 0,
	}
	for key, value in fields or {} :: any do
		(op :: any)[key] = value
	end
	return op
end

function HoleSim.packYaw(direction: Vector3): number
	return math.floor(math.atan2(-direction.X, -direction.Z) / TAU * 65536 + 0.5) % 65536
end

function HoleSim.direction(yaw: number): Vector3
	local angle = yaw * (TAU / 65536)
	return Vector3.new(-math.sin(angle), 0, -math.cos(angle))
end

function HoleSim.packPower(power: number): number
	return math.floor(math.clamp(power, 0, 1) * 65535 + 0.5)
end

function HoleSim.add(sim: Sim, id: number, pos: Vector3): Entry
	assert(not sim.entries[id], "this ball is already in play")
	local entry: Entry = {
		id = id,
		ball = BallSim.newBall(pos),
		born = sim.clock,
		states = {},
		ops = {},
		oldSeq = 0,
		events = {},
		heard = {},
	}
	sim.entries[id] = entry
	table.insert(sim.list, entry)
	table.sort(sim.list, function(a: Entry, b: Entry)
		return a.id < b.id
	end)
	return entry
end

function HoleSim.remove(sim: Sim, id: number)
	local entry = sim.entries[id]
	if entry then
		sim.entries[id] = nil
		table.remove(sim.list, table.find(sim.list, entry))
	end
end

local function apply(ball: Ball, op: Op)
	local kind = op.kind
	if kind == "Shot" then
		-- Everybody hits the ball from where the server saw it.
		ball.pos = op.pos
		ball.state = op.stance
		if op.stance ~= MOVING then
			ball.vel = Vector3.zero
		end
		BallSim.strike(ball, HoleSim.direction(op.yaw), op.power / 65535)
	elseif kind == "Place" then
		BallSim.place(ball, op.pos)
	elseif kind == "Hop" then
		BallSim.shove(ball, Vector3.new(0, op.power, 0))
	elseif kind == "Push" then
		BallSim.shove(ball, HoleSim.direction(op.yaw) * op.power)
	elseif kind == "Freeze" then
		BallSim.freeze(ball)
	elseif kind == "Set" then
		if op.field == "radius" and ball.state ~= SUNK then
			ball.pos += ball.groundNormal * (op.value - ball.radius)
		end
		(ball :: any)[op.field] = op.value
	end
end

local scratch: { Event } = {}

local function note(sim: Sim, entry: Entry)
	for _, event in scratch do
		local last = entry.heard[event.kind]
		if not (sim.replaying and last and math.abs(event.tick - last) <= ECHO_TICKS) then
			table.insert(entry.events, event)
		end
	end
	table.clear(scratch)
end

local function runTick(sim: Sim, group: { Entry }, tick: number)
	local world = sim.world
	local slot = tick % HISTORY + 1
	for _, entry in group do
		if tick >= entry.born then
			local ball = entry.ball
			local before = entry.states[slot]
			if before then
				assign(before, ball)
			else
				entry.states[slot] = BallSim.copy(ball)
			end
			for _, op in entry.ops do
				if op.tick == tick then
					apply(ball, op)
				end
			end
			step(world, ball, tick, scratch)
			if #scratch > 0 then
				note(sim, entry)
			end
		end
	end

	if sim.collisions and #group > 1 then
		local tee, reach = world.data.tee, HoleSim.TEE_RADIUS
		for i, first in group do
			local a = first.ball
			if a.state <= MOVING and tick >= first.born and vector.magnitude(a.pos - tee) > reach then
				for j = i + 1, #group do
					local second = group[j]
					local b = second.ball
					if
						b.state <= MOVING
						and tick >= second.born
						and vector.magnitude(b.pos - tee) > reach
						and collide(a, b, tick, scratch)
					then
						note(sim, first)
					end
				end
			end
		end
	end
end

-- The state at a clock that is not longer ago than HISTORY.
function HoleSim.at(sim: Sim, id: number, clock: number): Ball?
	local entry = sim.entries[id]
	if not entry or clock > sim.clock or clock < entry.born or clock < sim.clock - HISTORY then
		return nil
	end
	return if clock == sim.clock then entry.ball else entry.states[clock % HISTORY + 1]
end

function HoleSim.advance(sim: Sim, clock: number)
	for tick = sim.clock, clock - 1 do
		runTick(sim, sim.list, tick)
		sim.clock = tick + 1
	end
	local forgotten = sim.clock - HISTORY
	for _, entry in sim.list do
		local ops = entry.ops
		while ops[1] and ops[1].tick < forgotten do
			if ops[1].seq ~= PENDING then
				entry.oldSeq = ops[1].seq
			end
			table.remove(ops, 1)
		end
	end
end

-- Simulates the past again from a tick on, after something about it changed.
local function replay(sim: Sim, entry: Entry, from: number)
	local clock = sim.clock
	from = math.max(from, clock - HISTORY)
	if from >= clock then
		return
	end

	local group = { entry }
	if sim.collisions then
		group = {}
		for _, other in sim.list do
			if other == entry or not (sim.keepSunk and other.ball.state == SUNK) then
				table.insert(group, other)
			end
		end
	end
	for _, member in group do
		local start = math.max(from, member.born)
		if start < clock then
			assign(member.ball, member.states[start % HISTORY + 1])
		end
		local events = member.events
		for i = #events, 1, -1 do
			if events[i].tick >= from then
				table.remove(events, i)
			end
		end
	end

	sim.replaying = true
	for tick = from, clock - 1 do
		runTick(sim, group, tick)
	end
	sim.replaying = false
end

-- Adds an operation, at its tick or as close to it as the known past allows.
function HoleSim.push(sim: Sim, id: number, op: Op)
	local entry = sim.entries[id]
	if not entry then
		return
	end
	op = table.clone(op)
	op.tick = math.max(op.tick, entry.born, sim.clock - HISTORY)
	local ops = entry.ops
	local index = #ops + 1
	while
		index > 1
		and (
			ops[index - 1].tick > op.tick or (ops[index - 1].tick == op.tick and ops[index - 1].seq > op.seq)
		)
	do
		index -= 1
	end
	table.insert(ops, index, op)
	replay(sim, entry, op.tick)
end

-- Takes back an operation that turned out not to have happened.
function HoleSim.retract(sim: Sim, id: number, op: Op)
	local entry = sim.entries[id]
	local index = entry and table.find(entry.ops, op)
	if index then
		table.remove(entry.ops, index)
		replay(sim, entry, op.tick)
	end
end

function HoleSim.findNonce(sim: Sim, id: number, nonce: number): Op?
	local entry = sim.entries[id]
	if entry and nonce ~= 0 then
		for _, op in entry.ops do
			if op.nonce == nonce and op.seq == PENDING then
				return op
			end
		end
	end
	return nil
end

-- Number of the last operation contained in the state at a clock; nil if a predicted one is in it.
function HoleSim.seqAt(entry: Entry, clock: number): number?
	local seq = entry.oldSeq
	for _, op in entry.ops do
		if op.tick >= clock then
			break
		elseif op.seq == PENDING then
			return nil
		end
		seq = op.seq
	end
	return seq
end

--[[
	Compares the past with what the server says it was and corrects it if necessary. `state` holds
	the known fields of the ball at that clock. Returns true when the ball had to be moved.
	States that include other operations than ours cannot be compared and are ignored.
]]
function HoleSim.correct(sim: Sim, id: number, clock: number, seq: number, state: { [string]: any }): boolean
	local mine = HoleSim.at(sim, id, clock)
	if not mine then
		return false
	end
	local entry = sim.entries[id]
	if HoleSim.seqAt(entry, clock) ~= seq then
		return false
	end
	local tolerance = if state.state == MOVING then 0.03 else 0.002
	if mine.state == state.state and vector.magnitude(mine.pos - state.pos) <= tolerance then
		return false
	end
	for key, value in state do
		(mine :: any)[key] = value
	end
	mine.prevPos = mine.pos
	replay(sim, entry, clock)
	return true
end

-- Where the ball is at a moment between two ticks, and its state after that tick.
function HoleSim.sample(sim: Sim, id: number, time: number): (Vector3, Ball?)
	local entry = sim.entries[id]
	if not entry then
		return Vector3.zero, nil
	end
	local tick = math.clamp(
		math.floor(time),
		math.max(entry.born, sim.clock - HISTORY + 1),
		math.max(sim.clock - 1, entry.born)
	)
	local after = HoleSim.at(sim, id, tick + 1)
	if not after then
		return entry.ball.pos, entry.ball
	end
	return after.prevPos:Lerp(after.pos, math.clamp(time - tick, 0, 1)), after
end

-- Hands over the events of one ball that happened before a moment, in order, each once.
function HoleSim.drain(sim: Sim, id: number, time: number, callback: (Event) -> ())
	local entry = sim.entries[id]
	if not entry then
		return
	end
	local events = entry.events
	while events[1] and events[1].tick < time do
		local event = table.remove(events, 1) :: Event
		entry.heard[event.kind] = event.tick
		if event.tick >= time - STALE_TICKS then
			callback(event)
		end
	end
end

HoleSim.TICK_RATE = PhysicsConfig.TICK_RATE

return HoleSim
