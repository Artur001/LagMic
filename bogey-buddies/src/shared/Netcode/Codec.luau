--!native
--!strict
--[[
	The messages about balls, packed into buffers.

	Everything a client sends is checked before use: decoding never throws, it returns nil for
	anything that is not exactly what the format says.
]]

local HoleSim = require(script.Parent.HoleSim)

type Op = HoleSim.Op

-- A ball state on its way over the network.
export type Report = {
	id: number,
	seq: number,
	state: { [string]: any },
}

export type Aim = { id: number, yaw: number, power: number }

export type Message = {
	type: number,
	serial: number, -- which hole it is about; anything about another hole is ignored
	id: number,
	nonce: number,
	clock: number,
	op: Op?,
	reports: { Report },
	aims: { Aim },
	complete: boolean, -- Sync: there are no other balls than these
	yaw: number,
	power: number,
}

local Codec = {
	-- server to client
	OP = 1, -- something was done to a ball
	STATE = 2, -- balls that stopped, sank or were lost (reliable)
	SNAPSHOT = 3, -- balls that move, and where others aim (unreliable)
	SYNC = 4, -- everything there is to know about some or all balls
	LEAVE = 5, -- a ball is gone
	REJECT = 6, -- a shot did not count
	-- client to server
	SHOT = 7,
	AIM = 8,
}

local OP_KINDS: { HoleSim.OpKind } = { "Shot", "Place", "Hop", "Push", "Freeze", "Set" }
local SET_FIELDS = { "radius", "grip", "bounce", "gravity", "wobble", "cupPull", "bubble", "immune" }

local SIZE = { u8 = 1, u16 = 2, u32 = 4, f32 = 4, v3 = 12 }

-- What a snapshot says about a ball ...
local BRIEF = {
	{ "pos", "v3" },
	{ "vel", "v3" },
	{ "state", "u8" },
	{ "flags", "u8" },
	{ "timer", "u8" },
	{ "still", "u8" },
	{ "airTicks", "u8" },
	{ "shotTicks", "u16" },
	{ "zoneLock", "u8" },
	{ "held", "u8" },
}
-- ... and what somebody needs who knows nothing about it yet.
local FULL = table.clone(BRIEF)
for _, field in
	{
		{ "groundNormal", "v3" },
		{ "groundSurface", "u8" },
		{ "lastRest", "v3" },
		{ "radius", "f32" },
		{ "grip", "f32" },
		{ "bounce", "f32" },
		{ "gravity", "f32" },
		{ "wobble", "f32" },
		{ "cupPull", "f32" },
		{ "bubble", "u8" },
		{ "immune", "u8" },
	}
do
	table.insert(FULL, field)
end
local FLAGS = { "ready", "overCup", "boosting", "riding" }

local function sizeOf(fields: { { string } }): number
	local size = 3 -- id and seq
	for _, field in fields do
		size += (SIZE :: any)[field[2]]
	end
	return size
end
local BRIEF_SIZE = sizeOf(BRIEF)
local FULL_SIZE = sizeOf(FULL)
local HEAD = 7 -- type, serial, clock, count
local AIM_SIZE = 4

local function put(b: buffer, at: number, kind: string, value: any): number
	if kind == "u8" then
		buffer.writeu8(b, at, math.clamp(value, 0, 255))
		return at + 1
	elseif kind == "u16" then
		buffer.writeu16(b, at, math.clamp(value, 0, 65535))
		return at + 2
	elseif kind == "u32" then
		buffer.writeu32(b, at, value)
		return at + 4
	elseif kind == "f32" then
		buffer.writef32(b, at, value)
		return at + 4
	end
	buffer.writef32(b, at, value.X)
	buffer.writef32(b, at + 4, value.Y)
	buffer.writef32(b, at + 8, value.Z)
	return at + 12
end

local function get(b: buffer, at: number, kind: string): (any, number)
	if kind == "u8" then
		return buffer.readu8(b, at), at + 1
	elseif kind == "u16" then
		return buffer.readu16(b, at), at + 2
	elseif kind == "u32" then
		return buffer.readu32(b, at), at + 4
	elseif kind == "f32" then
		return buffer.readf32(b, at), at + 4
	end
	return Vector3.new(buffer.readf32(b, at), buffer.readf32(b, at + 4), buffer.readf32(b, at + 8)), at + 12
end

local function putReport(
	b: buffer,
	at: number,
	fields: { { string } },
	id: number,
	seq: number,
	ball: any
): number
	at = put(b, at, "u8", id)
	at = put(b, at, "u16", seq)
	for _, field in fields do
		if field[1] == "flags" then
			local flags = 0
			for i, name in FLAGS do
				if ball[name] then
					flags += 2 ^ (i - 1)
				end
			end
			at = put(b, at, "u8", flags)
		else
			at = put(b, at, field[2], ball[field[1]])
		end
	end
	return at
end

local function getReport(b: buffer, at: number, fields: { { string } }): (Report, number)
	local id, seq
	id, at = get(b, at, "u8")
	seq, at = get(b, at, "u16")
	local state: { [string]: any } = {}
	for _, field in fields do
		local value
		value, at = get(b, at, field[2])
		if field[1] == "flags" then
			for i, name in FLAGS do
				state[name] = bit32.extract(value, i - 1) == 1
			end
		else
			state[field[1]] = value
		end
	end
	return { id = id, seq = seq, state = state }, at
end

local function head(b: buffer, messageType: number, serial: number, clock: number, count: number): number
	buffer.writeu8(b, 0, messageType)
	buffer.writeu8(b, 1, serial % 256)
	buffer.writeu32(b, 2, clock)
	buffer.writeu8(b, 6, count)
	return HEAD
end

function Codec.op(serial: number, id: number, op: Op): buffer
	local b = buffer.create(HEAD + 30)
	local at = head(b, Codec.OP, serial, op.tick, table.find(OP_KINDS, op.kind) :: number)
	at = put(b, at, "u8", id)
	at = put(b, at, "u16", op.seq)
	at = put(b, at, "u8", op.nonce)
	at = put(b, at, "u16", op.yaw)
	at = put(b, at, "f32", op.power)
	at = put(b, at, "v3", op.pos)
	at = put(b, at, "u8", op.stance)
	at = put(b, at, "u8", table.find(SET_FIELDS, op.field) or 0)
	put(b, at, "f32", op.value)
	return b
end

type Item = { id: number, seq: number, ball: HoleSim.Ball }

function Codec.states(
	messageType: number,
	serial: number,
	clock: number,
	items: { Item },
	aims: { Aim }?
): buffer
	local aimList = aims or {}
	local b = buffer.create(HEAD + #items * BRIEF_SIZE + 1 + #aimList * AIM_SIZE)
	local at = head(b, messageType, serial, clock, #items)
	for _, item in items do
		at = putReport(b, at, BRIEF, item.id, item.seq, item.ball)
	end
	at = put(b, at, "u8", #aimList)
	for _, aim in aimList do
		at = put(b, at, "u8", aim.id)
		at = put(b, at, "u16", aim.yaw)
		at = put(b, at, "u8", aim.power)
	end
	return b
end

function Codec.sync(serial: number, clock: number, items: { Item }, complete: boolean): buffer
	local b = buffer.create(HEAD + 1 + #items * FULL_SIZE)
	local at = head(b, Codec.SYNC, serial, clock, #items)
	at = put(b, at, "u8", if complete then 1 else 0)
	for _, item in items do
		at = putReport(b, at, FULL, item.id, item.seq, item.ball)
	end
	return b
end

function Codec.leave(serial: number, clock: number, id: number): buffer
	local b = buffer.create(HEAD)
	head(b, Codec.LEAVE, serial, clock, id)
	return b
end

function Codec.reject(serial: number, clock: number, nonce: number, item: Item): buffer
	local b = buffer.create(HEAD + BRIEF_SIZE)
	local at = head(b, Codec.REJECT, serial, clock, nonce)
	putReport(b, at, BRIEF, item.id, item.seq, item.ball)
	return b
end

function Codec.shot(serial: number, nonce: number, tick: number, yaw: number, power: number): buffer
	local b = buffer.create(HEAD + 4)
	head(b, Codec.SHOT, serial, tick, nonce)
	buffer.writeu16(b, HEAD, yaw)
	buffer.writeu16(b, HEAD + 2, power)
	return b
end

-- Power 0 to 255; 0 means "not aiming any more".
function Codec.aim(serial: number, yaw: number, power: number): buffer
	local b = buffer.create(HEAD + 2)
	head(b, Codec.AIM, serial, 0, power)
	buffer.writeu16(b, HEAD, yaw)
	return b
end

local function decode(b: buffer): Message?
	local messageType = buffer.readu8(b, 0)
	local count = buffer.readu8(b, 6)
	local message: Message = {
		type = messageType,
		serial = buffer.readu8(b, 1),
		clock = buffer.readu32(b, 2),
		id = 0,
		nonce = 0,
		op = nil,
		reports = {},
		aims = {},
		complete = false,
		yaw = 0,
		power = 0,
	}
	local at = HEAD

	if messageType == Codec.SHOT then
		message.nonce = count
		message.yaw = buffer.readu16(b, at)
		message.power = buffer.readu16(b, at + 2)
	elseif messageType == Codec.AIM then
		message.power = count
		message.yaw = buffer.readu16(b, at)
	elseif messageType == Codec.OP then
		local op = HoleSim.op(OP_KINDS[count], message.clock)
		local field
		message.id, at = get(b, at, "u8")
		op.seq, at = get(b, at, "u16")
		op.nonce, at = get(b, at, "u8")
		op.yaw, at = get(b, at, "u16")
		op.power, at = get(b, at, "f32")
		op.pos, at = get(b, at, "v3")
		op.stance, at = get(b, at, "u8")
		field, at = get(b, at, "u8")
		op.value = get(b, at, "f32")
		op.field = SET_FIELDS[field] or ""
		message.op = op
	elseif messageType == Codec.STATE or messageType == Codec.SNAPSHOT then
		for i = 1, count do
			message.reports[i], at = getReport(b, at, BRIEF)
		end
		local aims
		aims, at = get(b, at, "u8")
		for i = 1, aims do
			local id, yaw, power
			id, at = get(b, at, "u8")
			yaw, at = get(b, at, "u16")
			power, at = get(b, at, "u8")
			message.aims[i] = { id = id, yaw = yaw, power = power }
		end
	elseif messageType == Codec.SYNC then
		local complete
		complete, at = get(b, at, "u8")
		message.complete = complete == 1
		for i = 1, count do
			message.reports[i], at = getReport(b, at, FULL)
		end
	elseif messageType == Codec.LEAVE then
		message.id = count
	elseif messageType == Codec.REJECT then
		message.nonce = count
		message.reports[1] = getReport(b, at, BRIEF)
	else
		return nil
	end
	return message
end

-- Reads any message. Returns nil for garbage.
function Codec.decode(data: unknown): Message?
	if typeof(data) ~= "buffer" or buffer.len(data) < HEAD then
		return nil
	end
	local ok, message = pcall(decode, data)
	return if ok then message else nil
end

return Codec
