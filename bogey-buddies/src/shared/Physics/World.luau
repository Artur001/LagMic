--!native
--!strict
--!optimize 2
--[[
	Collision world for one hole, built from HoleData.

	Static solids go into a flat grid (cells on the X/Z plane) so a query touches only the few
	pieces near the ball. Moving solids are posed on demand for the tick being simulated.
]]

local HoleData = require(script.Parent.HoleData)
local Motion = require(script.Parent.Motion)
local PhysicsConfig = require(script.Parent.PhysicsConfig)

export type Collider = {
	shape: number,
	surface: number,
	power: number,
	-- current pose
	pos: Vector3,
	rx: Vector3,
	ry: Vector3,
	rz: Vector3,
	front: Vector3,
	-- half extents
	hx: number,
	hy: number,
	hz: number,
	-- pose at rest relative to the mover's pivot (movers only)
	restPos: Vector3,
	restX: Vector3,
	restY: Vector3,
	restZ: Vector3,
	mover: Mover?,
}

export type Mover = {
	index: number,
	data: HoleData.MoverData,
	colliders: { Collider },
	-- sphere that contains the mover during its whole cycle
	sweepCenter: Vector3,
	sweepRadius: number,
	-- pose cache
	tick: number,
	pivot: Vector3,
	linear: Vector3,
	angular: Vector3,
	-- set by the simulation while it handles one ball
	near: boolean,
}

export type Zone = {
	index: number,
	kind: number,
	pos: Vector3,
	rx: Vector3,
	ry: Vector3,
	rz: Vector3,
	front: Vector3,
	hx: number,
	hy: number,
	hz: number,
	power: number,
	link: number,
}

export type World = {
	data: HoleData.HoleData,
	gravity: number,
	grid: { [number]: { Collider } },
	movers: { Mover },
	zones: { Zone },
	cupPos: Vector3,
	cupUp: Vector3,
	cupRadius: number,
}

local CELL = 5
local INV_CELL = 1 / CELL
local OFFSET = 512
local STRIDE = 1024
-- How far outside a solid its grid entries reach: ball radius (up to a giant ball) plus slack.
local MARGIN = 1.6

local DT = PhysicsConfig.DT

local World = {
	CELL = CELL,
}

local function makeCollider(c: HoleData.ColliderData, pivot: Vector3?): Collider
	local rx = c.right
	local ry = c.up
	local rz = vector.cross(rx, ry)
	local rest = if pivot then c.pos - pivot else Vector3.zero
	return {
		shape = c.shape,
		surface = c.surface,
		power = c.power,
		pos = c.pos,
		rx = rx,
		ry = ry,
		rz = rz,
		front = -rz,
		hx = c.half.X,
		hy = c.half.Y,
		hz = c.half.Z,
		restPos = rest,
		restX = rx,
		restY = ry,
		restZ = rz,
		mover = nil,
	}
end

local function addToGrid(grid: { [number]: { Collider } }, c: Collider)
	local ex = math.abs(c.rx.X) * c.hx + math.abs(c.ry.X) * c.hy + math.abs(c.rz.X) * c.hz + MARGIN
	local ez = math.abs(c.rx.Z) * c.hx + math.abs(c.ry.Z) * c.hy + math.abs(c.rz.Z) * c.hz + MARGIN
	local x0 = math.floor((c.pos.X - ex) * INV_CELL)
	local x1 = math.floor((c.pos.X + ex) * INV_CELL)
	local z0 = math.floor((c.pos.Z - ez) * INV_CELL)
	local z1 = math.floor((c.pos.Z + ez) * INV_CELL)
	for x = x0, x1 do
		for z = z0, z1 do
			local key = (x + OFFSET) * STRIDE + (z + OFFSET)
			local cell = grid[key]
			if cell then
				table.insert(cell, c)
			else
				grid[key] = { c }
			end
		end
	end
end

function World.new(data: HoleData.HoleData): World
	local grid: { [number]: { Collider } } = {}

	local movers: { Mover } = {}
	for i, m in data.movers do
		movers[i] = {
			index = i,
			data = m,
			colliders = {},
			sweepCenter = m.pivot,
			sweepRadius = 0,
			tick = -1,
			pivot = m.pivot,
			linear = Vector3.zero,
			angular = Vector3.zero,
			near = false,
		}
	end

	for _, c in data.colliders do
		if c.mover == 0 then
			addToGrid(grid, makeCollider(c, nil))
		else
			local mover = movers[c.mover]
			local collider = makeCollider(c, mover.data.pivot)
			collider.mover = mover
			table.insert(mover.colliders, collider)
			local reach = vector.magnitude(collider.restPos) + vector.magnitude(c.half)
			mover.sweepRadius = math.max(mover.sweepRadius, reach)
		end
	end
	for _, mover in movers do
		if mover.data.kind == HoleData.MOVE_SLIDE then
			mover.sweepCenter += mover.data.axis * 0.5
			mover.sweepRadius += vector.magnitude(mover.data.axis) * 0.5
		end
	end

	local zones: { Zone } = {}
	for i, z in data.zones do
		local rz = vector.cross(z.right, z.up)
		zones[i] = {
			index = i,
			kind = z.kind,
			pos = z.pos,
			rx = z.right,
			ry = z.up,
			rz = rz,
			front = -rz,
			hx = z.half.X,
			hy = z.half.Y,
			hz = z.half.Z,
			power = z.power,
			link = z.link,
		}
	end

	return {
		data = data,
		gravity = PhysicsConfig.GRAVITY * data.gravity,
		grid = grid,
		movers = movers,
		zones = zones,
		cupPos = data.cupPos,
		cupUp = data.cupUp,
		cupRadius = data.cupRadius,
	}
end

-- Solids that may touch a ball centred here (nil when there are none).
function World.nearby(world: World, x: number, z: number): { Collider }?
	return world.grid[(math.floor(x * INV_CELL) + OFFSET) * STRIDE + (math.floor(z * INV_CELL) + OFFSET)]
end

-- Moves a mover's solids to where they are at the end of the given tick.
function World.pose(mover: Mover, tick: number)
	if mover.tick == tick then
		return
	end
	mover.tick = tick

	local offset, angle, linear, angular = Motion.sample(mover.data, tick * DT)
	local pivot = mover.data.pivot + offset
	mover.pivot = pivot
	mover.linear = linear
	mover.angular = angular

	if mover.data.kind == HoleData.MOVE_SLIDE then
		for _, c in mover.colliders do
			c.pos = pivot + c.restPos
		end
		return
	end

	local k = mover.data.axis
	local cos, sin = math.cos(angle), math.sin(angle)
	local versine = 1 - cos
	local cross, dot = vector.cross, vector.dot
	for _, c in mover.colliders do
		local p, x, y, z = c.restPos, c.restX, c.restY, c.restZ
		c.pos = pivot + p * cos + cross(k, p) * sin + k * (dot(k, p) * versine)
		c.rx = x * cos + cross(k, x) * sin + k * (dot(k, x) * versine)
		c.ry = y * cos + cross(k, y) * sin + k * (dot(k, y) * versine)
		local rz = z * cos + cross(k, z) * sin + k * (dot(k, z) * versine)
		c.rz = rz
		c.front = -rz
	end
end

return World
