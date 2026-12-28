--!strict
--[[
	Plain-data description of one hole: everything the physics needs and nothing visual.

	The server reads it from the hole model (HoleReader), packs it with encode() and sends the
	buffer to clients. Both sides then build their World from decode(), so they simulate with
	bit-identical numbers.

	All positions are relative to the hole's own origin, which keeps 32-bit vectors precise.
]]

export type ColliderData = {
	shape: number, -- HoleData.SHAPE_*
	surface: number, -- Surfaces id
	mover: number, -- index into movers, 0 = static
	pos: Vector3,
	right: Vector3,
	up: Vector3,
	half: Vector3,
	power: number, -- strength of boost pads, conveyors and bumpers; 1 = normal
}

export type MoverData = {
	kind: number, -- HoleData.MOVE_*
	pivot: Vector3,
	axis: Vector3, -- unit rotation axis, or the full travel offset for slides
	period: number, -- seconds for a full cycle, negative = other direction
	amount: number, -- swing angle in radians
	phase: number, -- 0..1
	dwell: number, -- slides: share of the cycle spent waiting at the ends, 0..0.95
}

export type ZoneData = {
	kind: number, -- HoleData.ZONE_*
	pos: Vector3,
	right: Vector3,
	up: Vector3,
	half: Vector3,
	power: number,
	link: number, -- portals and cannons: index of the zone where the ball comes out, 0 = none
}

export type HoleData = {
	par: number,
	gravity: number, -- multiplier
	tee: Vector3, -- point on the ground
	teeLook: Vector3, -- first aim direction
	cupPos: Vector3, -- centre of the lip
	cupUp: Vector3,
	cupRadius: number,
	killY: number,
	boundsMin: Vector3,
	boundsMax: Vector3,
	colliders: { ColliderData },
	movers: { MoverData },
	zones: { ZoneData },
}

local HoleData = {
	SHAPE_BOX = 1,
	SHAPE_WEDGE = 2,
	SHAPE_CYLINDER = 3,
	SHAPE_BALL = 4,

	MOVE_SPIN = 1,
	MOVE_SWING = 2,
	MOVE_SLIDE = 3,

	ZONE_WATER = 1,
	ZONE_WIND = 2,
	ZONE_PORTAL = 3,
	ZONE_PORTAL_EXIT = 4,
	ZONE_CANNON = 5,
	ZONE_MAGNET = 6,
	ZONE_GRAVITY = 7,
	ZONE_OUT = 8,
}

HoleData.moverKinds = {
	Spin = HoleData.MOVE_SPIN,
	Swing = HoleData.MOVE_SWING,
	Slide = HoleData.MOVE_SLIDE,
} :: { [string]: number }

HoleData.zoneKinds = {
	Water = HoleData.ZONE_WATER,
	Wind = HoleData.ZONE_WIND,
	Portal = HoleData.ZONE_PORTAL,
	PortalExit = HoleData.ZONE_PORTAL_EXIT,
	Cannon = HoleData.ZONE_CANNON,
	Magnet = HoleData.ZONE_MAGNET,
	Gravity = HoleData.ZONE_GRAVITY,
	Out = HoleData.ZONE_OUT,
} :: { [string]: number }

local FORMAT_VERSION = 1
local HEADER_BYTES = 1 + 1 + 2 + 2 + 2 + 4 * 21
local COLLIDER_BYTES = 3 + 12 * 4 + 4
local MOVER_BYTES = 1 + 6 * 4 + 4 * 4
local ZONE_BYTES = 2 + 12 * 4 + 4

function HoleData.encode(data: HoleData): buffer
	local size = HEADER_BYTES
		+ #data.colliders * COLLIDER_BYTES
		+ #data.movers * MOVER_BYTES
		+ #data.zones * ZONE_BYTES
	local b = buffer.create(size)
	local at = 0

	local function u8(value: number)
		buffer.writeu8(b, at, value)
		at += 1
	end
	local function u16(value: number)
		buffer.writeu16(b, at, value)
		at += 2
	end
	local function f32(value: number)
		buffer.writef32(b, at, value)
		at += 4
	end
	local function v3(value: Vector3)
		buffer.writef32(b, at, value.X)
		buffer.writef32(b, at + 4, value.Y)
		buffer.writef32(b, at + 8, value.Z)
		at += 12
	end

	u8(FORMAT_VERSION)
	u8(data.par)
	u16(#data.colliders)
	u16(#data.movers)
	u16(#data.zones)
	f32(data.gravity)
	f32(data.cupRadius)
	f32(data.killY)
	v3(data.tee)
	v3(data.teeLook)
	v3(data.cupPos)
	v3(data.cupUp)
	v3(data.boundsMin)
	v3(data.boundsMax)

	for _, c in data.colliders do
		u8(c.shape)
		u8(c.surface)
		u8(c.mover)
		v3(c.pos)
		v3(c.right)
		v3(c.up)
		v3(c.half)
		f32(c.power)
	end
	for _, m in data.movers do
		u8(m.kind)
		v3(m.pivot)
		v3(m.axis)
		f32(m.period)
		f32(m.amount)
		f32(m.phase)
		f32(m.dwell)
	end
	for _, z in data.zones do
		u8(z.kind)
		u8(z.link)
		v3(z.pos)
		v3(z.right)
		v3(z.up)
		v3(z.half)
		f32(z.power)
	end
	return b
end

function HoleData.decode(b: buffer): HoleData
	local at = 0

	local function u8(): number
		at += 1
		return buffer.readu8(b, at - 1)
	end
	local function u16(): number
		at += 2
		return buffer.readu16(b, at - 2)
	end
	local function f32(): number
		at += 4
		return buffer.readf32(b, at - 4)
	end
	local function v3(): Vector3
		at += 12
		return Vector3.new(buffer.readf32(b, at - 12), buffer.readf32(b, at - 8), buffer.readf32(b, at - 4))
	end

	local version = u8()
	if version ~= FORMAT_VERSION then
		error(`HoleData: unsupported format {version}`)
	end
	local par = u8()
	local colliderCount, moverCount, zoneCount = u16(), u16(), u16()
	local gravity, cupRadius, killY = f32(), f32(), f32()
	local tee, teeLook, cupPos, cupUp = v3(), v3(), v3(), v3()
	local boundsMin, boundsMax = v3(), v3()

	local colliders: { ColliderData } = {}
	for i = 1, colliderCount do
		local shape, surface, mover = u8(), u8(), u8()
		local pos, right, up, half = v3(), v3(), v3(), v3()
		colliders[i] = {
			shape = shape,
			surface = surface,
			mover = mover,
			pos = pos,
			right = right,
			up = up,
			half = half,
			power = f32(),
		}
	end

	local movers: { MoverData } = {}
	for i = 1, moverCount do
		local kind = u8()
		local pivot, axis = v3(), v3()
		local period, amount, phase, dwell = f32(), f32(), f32(), f32()
		movers[i] = {
			kind = kind,
			pivot = pivot,
			axis = axis,
			period = period,
			amount = amount,
			phase = phase,
			dwell = dwell,
		}
	end

	local zones: { ZoneData } = {}
	for i = 1, zoneCount do
		local kind, link = u8(), u8()
		local pos, right, up, half = v3(), v3(), v3(), v3()
		zones[i] = {
			kind = kind,
			link = link,
			pos = pos,
			right = right,
			up = up,
			half = half,
			power = f32(),
		}
	end

	return {
		par = par,
		gravity = gravity,
		tee = tee,
		teeLook = teeLook,
		cupPos = cupPos,
		cupUp = cupUp,
		cupRadius = cupRadius,
		killY = killY,
		boundsMin = boundsMin,
		boundsMax = boundsMax,
		colliders = colliders,
		movers = movers,
		zones = zones,
	}
end

return HoleData
