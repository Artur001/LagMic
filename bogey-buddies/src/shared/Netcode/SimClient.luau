--!native
--!strict
--[[
	A client's side of the balls on one hole: what the player sees.

	The own ball reacts at once: the shot is simulated right away and usually confirmed by the
	server without any change. Other balls start a moment late, because the news needs time to
	travel; they are shown slightly in the past and catch up smoothly. When the server corrects
	something, the picture glides to the right place instead of jumping.
]]

local BallSim = require(script.Parent.Parent.Physics.BallSim)
local Codec = require(script.Parent.Codec)
local HoleSim = require(script.Parent.HoleSim)
local World = require(script.Parent.Parent.Physics.World)

export type Track = {
	id: number,
	lag: number, -- ticks between now and what is shown
	offset: Vector3, -- still visible part of past corrections
	shown: number, -- the clock shown last
	pos: Vector3, -- where the ball is shown
	ball: BallSim.Ball?, -- its state there
	aim: Codec.Aim?,
	aimTime: number,
}

export type Client = {
	sim: HoleSim.Sim,
	serial: number,
	me: number?, -- the own ball
	time: number, -- clock with fraction
	tracks: { [number]: Track },
	early: { { clock: number, report: Codec.Report } }, -- states from a clock not reached yet
	nonce: number,
	ready: boolean, -- got the first full state
	corrections: number, -- how often the own ball had to be moved, for the debug display
}

local SimClient = {
	MAX_LAG = 160,
	-- Larger corrections are not worth hiding.
	SNAP_DISTANCE = 12,
	OFFSET_DECAY = 9,
	-- A ball that is further from its picture than this is played again from where the picture is.
	REPLAY_DISTANCE = 0.6,
	-- When the clock jumps further than this, ask the server for everything again.
	MAX_CATCH_UP = 360,
}

local ZERO = Vector3.zero
local MOVING = BallSim.MOVING
local TICK_RATE = HoleSim.TICK_RATE

function SimClient.new(world: World.World, serial: number, me: number?, collisions: boolean): Client
	return {
		sim = HoleSim.new(world, collisions, false),
		serial = serial,
		me = me,
		time = 0,
		tracks = {},
		early = {},
		nonce = 0,
		ready = false,
		corrections = 0,
	}
end

local function track(client: Client, id: number, pos: Vector3): Track
	local new: Track = {
		id = id,
		lag = 0,
		offset = ZERO,
		shown = client.time,
		pos = pos,
		ball = nil,
		aim = nil,
		aimTime = 0,
	}
	client.tracks[id] = new
	return new
end

--[[
	Runs something that may change the past from a clock on. The picture never jumps: a ball that
	took another way than the one shown (it was hit, by somebody or by another ball) is played from
	the moment it was where the picture is, and catches up. What is left becomes an offset that fades.
]]
local function disturb(client: Client, from: number, change: () -> ())
	change()
	local sim, time = client.sim, client.time
	for id, t in client.tracks do
		local now = HoleSim.sample(sim, id, time - t.lag)
		local gap = vector.magnitude(t.pos - now)
		if gap > SimClient.REPLAY_DISTANCE then
			local best, moment = gap * 0.7, nil
			for clock = math.max(from, math.ceil(time) - SimClient.MAX_LAG), math.floor(time) do
				local state = HoleSim.at(sim, id, clock)
				if state then
					local distance = vector.magnitude(t.pos - state.pos)
					if distance <= best then
						best, moment = distance, clock
					elseif moment and distance > best + 1 then
						break
					end
				end
			end
			if moment then
				t.lag = math.max(time - moment, 0)
				now = HoleSim.sample(sim, id, time - t.lag)
			end
		end
		local offset = t.pos - now
		t.offset = if vector.magnitude(offset) > SimClient.SNAP_DISTANCE then ZERO else offset
	end
end

local function applyReport(client: Client, clock: number, report: Codec.Report)
	if HoleSim.correct(client.sim, report.id, clock, report.seq, report.state) and report.id == client.me then
		client.corrections += 1
	end
end

local function applySync(client: Client, message: Codec.Message)
	local sim = client.sim
	if message.complete then
		-- Start from scratch at the server's clock.
		for _, entry in table.clone(sim.list) do
			HoleSim.remove(sim, entry.id)
		end
		table.clear(client.early)
		table.clear(client.tracks)
		sim.clock = message.clock
		client.ready = true
	elseif not client.ready then
		return
	end
	for _, report in message.reports do
		HoleSim.remove(sim, report.id)
		local entry = HoleSim.add(sim, report.id, report.state.pos)
		for key, value in report.state do
			(entry.ball :: any)[key] = value
		end
		entry.ball.prevPos = entry.ball.pos
		entry.oldSeq = report.seq
		track(client, report.id, report.state.pos)
	end
end

local function applyOp(client: Client, id: number, op: HoleSim.Op)
	local sim = client.sim
	local mine = HoleSim.findNonce(sim, id, op.nonce)
	if mine then
		-- Our own shot comes back. Nearly always it is exactly what we have shown already.
		local before = HoleSim.at(sim, id, mine.tick)
		if
			mine.tick == op.tick
			and mine.yaw == op.yaw
			and mine.power == op.power
			and mine.stance == op.stance
			and before
			and vector.magnitude(before.pos - op.pos) < 0.02
		then
			mine.seq = op.seq
			return
		end
		client.corrections += 1
		HoleSim.retract(sim, id, mine)
	end

	HoleSim.push(sim, id, op)
	local t = client.tracks[id]
	if t and op.kind == "Shot" then
		t.aim = nil
	end
end

-- Handles a message from the server. Returns it when it was about this hole.
function SimClient.receive(client: Client, data: unknown): Codec.Message?
	local message = Codec.decode(data)
	if not message or message.serial ~= client.serial % 256 then
		return nil
	end
	local kind = message.type
	if kind == Codec.SYNC then
		applySync(client, message)
		return message
	elseif not client.ready then
		return nil
	end

	if kind == Codec.OP then
		local op = message.op :: HoleSim.Op
		local mine = HoleSim.findNonce(client.sim, message.id, op.nonce)
		disturb(client, if mine then math.min(mine.tick, op.tick) else op.tick, function()
			applyOp(client, message.id, op)
		end)
	elseif kind == Codec.STATE or kind == Codec.SNAPSHOT then
		disturb(client, message.clock, function()
			for _, report in message.reports do
				if message.clock <= client.sim.clock then
					applyReport(client, message.clock, report)
				else
					table.insert(client.early, { clock = message.clock, report = report })
				end
			end
		end)
		for _, aim in message.aims do
			local t = client.tracks[aim.id]
			if t and aim.id ~= client.me then
				t.aim = if aim.power > 0 then aim else nil
				t.aimTime = client.time
			end
		end
	elseif kind == Codec.LEAVE then
		HoleSim.remove(client.sim, message.id)
		client.tracks[message.id] = nil
	elseif kind == Codec.REJECT then
		local report = message.reports[1]
		local op = HoleSim.findNonce(client.sim, report.id, message.nonce)
		disturb(client, if op then op.tick else message.clock, function()
			if op then
				HoleSim.retract(client.sim, report.id, op)
			end
			if message.clock <= client.sim.clock then
				applyReport(client, message.clock, report)
			end
		end)
	end
	return message
end

-- The own ball may be hit right now.
function SimClient.canShoot(client: Client): boolean
	local me = client.me
	if not me or not client.ready then
		return false
	end
	local entry, t = client.sim.entries[me], client.tracks[me]
	if not entry then
		return false
	end
	-- A shot that starts with the next tick. (Changing `ready` here instead would also change the remembered past.)
	local last = entry.ops[#entry.ops]
	if last and last.kind == "Shot" and last.tick >= client.sim.clock then
		return false
	end
	-- Not while the picture still shows it rolling.
	return entry.ball.ready and t.lag < 4 and vector.magnitude(t.offset) < 0.5
end

-- Hits the own ball. Returns the message for the server, or nil when it cannot be hit now.
function SimClient.shoot(client: Client, direction: Vector3, power: number): buffer?
	if not SimClient.canShoot(client) then
		return nil
	end
	local sim = client.sim
	local id = client.me :: number
	local ball = sim.entries[id].ball
	client.nonce = client.nonce % 255 + 1
	local op = HoleSim.op("Shot", sim.clock, {
		nonce = client.nonce,
		yaw = HoleSim.packYaw(direction),
		power = HoleSim.packPower(power),
		pos = ball.pos,
		stance = ball.state,
	})
	HoleSim.push(sim, id, op)
	return Codec.shot(client.serial, op.nonce, op.tick, op.yaw, op.power)
end

--[[
	Moves everything to a moment: `time` in ticks since the hole began, with fraction. Returns
	false when a full state is needed: it has not come yet, or the clock jumped too far.
]]
function SimClient.update(client: Client, time: number, dt: number): boolean
	if not client.ready then
		return false
	end
	local sim = client.sim
	time = math.max(time, client.time)
	if time - sim.clock > SimClient.MAX_CATCH_UP then
		return false
	end
	client.time = time
	HoleSim.advance(sim, math.floor(time) + 1)

	local early = client.early
	if early[1] and early[1].clock <= sim.clock then
		disturb(client, early[1].clock, function()
			while early[1] and early[1].clock <= sim.clock do
				local first = table.remove(early, 1)
				if first then
					applyReport(client, first.clock, first.report)
				end
			end
		end)
	end

	local keep = math.exp(-SimClient.OFFSET_DECAY * dt)
	for id, t in client.tracks do
		if t.lag > 0 then
			local behind = t.lag / TICK_RATE
			t.lag = math.max(0, t.lag - dt * TICK_RATE * math.clamp(behind * 1.6, 0.08, 0.5))
		end
		t.offset *= keep
		if vector.magnitude(t.offset) < 0.002 then
			t.offset = ZERO
		end
		t.shown = math.max(client.time - t.lag, 0)
		local pos, ball = HoleSim.sample(sim, id, t.shown)
		t.pos = pos + t.offset
		t.ball = ball
		if t.aim and client.time - t.aimTime > TICK_RATE then
			t.aim = nil
		end
	end
	return true
end

-- Hands over what happened to a ball up to the moment that is shown.
function SimClient.drain(client: Client, id: number, callback: (BallSim.Event) -> ())
	local t = client.tracks[id]
	if t then
		HoleSim.drain(client.sim, id, t.shown, callback)
	end
end

SimClient.MOVING = MOVING

return SimClient
