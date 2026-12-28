--!native
--!strict
--[[
	The server's side of the balls on one hole: it owns the truth.

	Clients say "I hit my ball at tick N". The server goes back to that tick, checks that the ball
	could be hit there, applies the shot and tells everybody. So a player with a slow connection
	still hits exactly what they saw. While balls move, snapshots keep small differences between
	machines from growing; when one stops, its exact place is sent reliably.
]]

local BallSim = require(script.Parent.Parent.Physics.BallSim)
local Codec = require(script.Parent.Codec)
local HoleSim = require(script.Parent.HoleSim)
local World = require(script.Parent.Parent.Physics.World)

type Entry = HoleSim.Entry

export type Outgoing = {
	data: buffer,
	reliable: boolean,
	to: number?, -- a ball's owner, nil for everybody
}

-- Something the rules of the game care about: a ball changed its state.
export type Change = { id: number, state: number, clock: number }

type Seat = {
	entry: Entry,
	seq: number,
	lastTick: number, -- of the latest operation; nothing may be inserted before it
	sentState: number,
	sentPos: Vector3,
	state: number,
	waiting: { Codec.Message }, -- shots that can only be judged after the next tick
	aim: Codec.Aim?,
	aimClock: number,
}

export type Server = {
	sim: HoleSim.Sim,
	serial: number,
	seats: { [number]: Seat },
	outbox: { Outgoing },
	nextSnapshot: number,
	aimsChanged: boolean,
}

local SimServer = {
	-- How late (in ticks) a shot may arrive and still count at the moment it was made.
	MAX_REWIND = 100,
	-- How far a client's clock may run ahead.
	MAX_LEAD = 14,
	SNAPSHOT_TICKS = 8,
	-- A ball that rolls this slowly may be hit too: on the player's screen it lies still already.
	ALMOST_RESTING = 2.5,
	AIM_TICKS = 60,
}

local MOVING, REST, FROZEN, SUNK = BallSim.MOVING, BallSim.REST, BallSim.FROZEN, BallSim.SUNK

function SimServer.new(world: World.World, serial: number, collisions: boolean): Server
	return {
		sim = HoleSim.new(world, collisions, true),
		serial = serial,
		seats = {},
		outbox = {},
		nextSnapshot = 0,
		aimsChanged = false,
	}
end

local function send(server: Server, data: buffer, reliable: boolean, to: number?)
	table.insert(server.outbox, { data = data, reliable = reliable, to = to })
end

local function item(seat: Seat)
	return { id = seat.entry.id, seq = seat.seq, ball = seat.entry.ball }
end

function SimServer.join(server: Server, id: number, pos: Vector3)
	local entry = HoleSim.add(server.sim, id, pos)
	local seat: Seat = {
		entry = entry,
		seq = 0,
		lastTick = server.sim.clock - 1,
		sentState = REST,
		sentPos = pos,
		state = REST,
		waiting = {},
		aim = nil,
		aimClock = 0,
	}
	server.seats[id] = seat
	send(server, Codec.sync(server.serial, server.sim.clock, { item(seat) }, false), true)
end

function SimServer.leave(server: Server, id: number)
	if server.seats[id] then
		server.seats[id] = nil
		HoleSim.remove(server.sim, id)
		send(server, Codec.leave(server.serial, server.sim.clock, id), true)
	end
end

function SimServer.ball(server: Server, id: number): BallSim.Ball?
	local seat = server.seats[id]
	return if seat then seat.entry.ball else nil
end

-- Everything a client needs that starts watching this hole now. Send it reliably.
function SimServer.sync(server: Server): buffer
	local items = {}
	for _, entry in server.sim.list do
		table.insert(items, item(server.seats[entry.id]))
	end
	return Codec.sync(server.serial, server.sim.clock, items, true)
end

-- Does something to a ball right now and tells everybody.
function SimServer.act(server: Server, id: number, op: HoleSim.Op)
	local seat = server.seats[id]
	if not seat then
		return
	end
	seat.seq += 1
	op.seq = seat.seq
	op.tick = math.max(op.tick, seat.lastTick)
	seat.lastTick = op.tick
	HoleSim.push(server.sim, id, op)
	send(server, Codec.op(server.serial, id, op), true)
end

function SimServer.place(server: Server, id: number, pos: Vector3)
	SimServer.act(server, id, HoleSim.op("Place", server.sim.clock, { pos = pos }))
end

function SimServer.reject(server: Server, id: number, nonce: number)
	local seat = server.seats[id]
	if seat then
		send(server, Codec.reject(server.serial, server.sim.clock, nonce, item(seat)), true, id)
	end
end

-- The tick at or after the wished one at which the ball could be hit, and how it lay there.
local function findMoment(server: Server, seat: Seat, tick: number): (number?, HoleSim.Ball?, number)
	local sim, id = server.sim, seat.entry.id
	for clock = tick, sim.clock do
		local ball = HoleSim.at(sim, id, clock)
		if ball and ball.ready then
			return clock, ball, ball.state
		end
	end
	local ball = HoleSim.at(sim, id, tick)
	if
		ball
		and ball.state == MOVING
		and ball.airTicks == 0
		and vector.magnitude(ball.vel) < SimServer.ALMOST_RESTING
	then
		return tick, ball, REST
	end
	return nil, nil, 0
end

local function shoot(server: Server, seat: Seat, message: Codec.Message): boolean
	local clock = server.sim.clock
	local id = seat.entry.id
	if seat.entry.ball.state == SUNK then
		SimServer.reject(server, id, message.nonce)
		return false
	end
	local wish = math.clamp(message.clock, clock - SimServer.MAX_REWIND, clock)
	local tick, ball, stance = findMoment(server, seat, math.max(wish, seat.lastTick + 1, seat.entry.born))
	if not tick or not ball then
		SimServer.reject(server, id, message.nonce)
		return false
	end
	seat.aim = nil
	SimServer.act(
		server,
		id,
		HoleSim.op("Shot", tick, {
			nonce = message.nonce,
			yaw = message.yaw,
			power = message.power,
			pos = ball.pos,
			stance = stance,
		})
	)
	-- A small tap from far away may be over already when it arrives. Its end must be noticed all the same. With the tick that
	-- is just beginning the ball has not moved yet: step() will see it go, and must not take that for the end.
	if tick < server.sim.clock then
		seat.state = MOVING
	end
	return true
end

--[[
	A client's shot, already decoded. Returns "Hit" when it counts, "No" when it does not, and "Wait" when it will be
	decided in a moment (see SimServer.step): it comes from a clock ahead of ours, or the ball was touched just now.
]]
function SimServer.shoot(server: Server, id: number, message: Codec.Message): "Hit" | "Wait" | "No"
	local seat = server.seats[id]
	if not seat or message.serial ~= server.serial % 256 then
		return "No"
	end
	local lead = message.clock - server.sim.clock
	-- Something that was done to the ball in this very moment (a party item) counts only from the next tick on.
	local busy = lead <= 0 and seat.lastTick >= server.sim.clock
	if busy or (lead > 0 and lead <= SimServer.MAX_LEAD) then
		if #seat.waiting == 0 then
			table.insert(seat.waiting, message)
			return "Wait"
		end
		return "No"
	end
	return if shoot(server, seat, message) then "Hit" else "No"
end

function SimServer.aim(server: Server, id: number, message: Codec.Message)
	local seat = server.seats[id]
	if seat and message.serial == server.serial % 256 and seat.entry.ball.ready then
		seat.aim = { id = id, yaw = message.yaw, power = message.power }
		seat.aimClock = server.sim.clock
		server.aimsChanged = true
	end
end

--[[
	Simulates up to the given clock. Returns the balls whose state changed and the owners whose
	waiting shots were accepted. The messages for the clients pile up in server.outbox.
]]
function SimServer.step(server: Server, clock: number): ({ Change }, { number })
	local sim = server.sim
	HoleSim.advance(sim, clock)

	local hits: { number } = {}
	for _, entry in sim.list do
		local seat = server.seats[entry.id]
		local message = seat.waiting[1]
		if message and message.clock <= sim.clock and seat.lastTick < sim.clock then
			table.remove(seat.waiting, 1)
			if shoot(server, seat, message) then
				table.insert(hits, entry.id)
			end
		end
	end

	local changes: { Change } = {}
	local settled = {}
	for _, entry in sim.list do
		local seat = server.seats[entry.id]
		local ball = entry.ball
		local state = ball.state
		if state ~= seat.state then
			seat.state = state
			table.insert(changes, { id = entry.id, state = state, clock = sim.clock })
		end
		local moved = (state == REST or state == FROZEN) and ball.pos ~= seat.sentPos
		if state ~= seat.sentState or moved then
			seat.sentState = state
			seat.sentPos = ball.pos
			if state ~= MOVING then
				table.insert(settled, item(seat))
			end
		end
	end
	if #settled > 0 then
		send(server, Codec.states(Codec.STATE, server.serial, sim.clock, settled), true)
	end

	if sim.clock >= server.nextSnapshot then
		server.nextSnapshot = sim.clock + SimServer.SNAPSHOT_TICKS
		local moving, aims = {}, {}
		for _, entry in sim.list do
			local seat = server.seats[entry.id]
			if entry.ball.state == MOVING then
				table.insert(moving, item(seat))
			end
			if server.aimsChanged and seat.aim and sim.clock - seat.aimClock < SimServer.AIM_TICKS then
				table.insert(aims, seat.aim)
			end
		end
		server.aimsChanged = false
		if #moving > 0 or #aims > 0 then
			send(server, Codec.states(Codec.SNAPSHOT, server.serial, sim.clock, moving, aims), false)
		end
	end
	return changes, hits
end

-- Takes the messages that have to go out.
function SimServer.flush(server: Server): { Outgoing }
	local out = server.outbox
	server.outbox = {}
	return out
end

return SimServer
