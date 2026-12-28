--!native
--!strict
--!optimize 2
--[[
	Collision world for one hole, built from HoleData.

	Faces (the triangle mesh) and static solids go into flat grids, cells on the X/Z plane, so a
	query touches only the few pieces near the ball. Rounded rails still put a hundred triangles
	into one cell; where that happens the cell is split into small ones the first time a ball gets
	there. Moving solids are posed on demand for the tick being simulated.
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

-- One triangle, with everything the ball test needs worked out in advance.
export type Face = {
	surface: number,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	normal: Vector3,
	-- edges, and for each edge the direction in the plane that leads out of the triangle
	ab: Vector3,
	bc: Vector3,
	ca: Vector3,
	outAB: Vector3,
	outBC: Vector3,
	outCA: Vector3,
	reachBC: number, -- distance from corner a to edge bc
	invAB: number, -- 1 / length squared of the edges
	invBC: number,
	invCA: number,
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
	faces: { [number]: { Face } },
	fineFaces: { [number]: { Face } }, -- filled while balls roll around
	grid: { [number]: { Collider } },
	movers: { Mover },
	zones: { Zone },
	cupPos: Vector3,
	cupUp: Vector3,
	cupRadius: number,
}

local CELL = 5
local INV_CELL = 1 / CELL
local FACE_CELL = 2
local INV_FACE_CELL = 1 / FACE_CELL
local OFFSET = 512
local STRIDE = 1024
-- Cells with more faces than this are split.
local CROWDED = 12
local FINE_CELL = 0.25
local INV_FINE_CELL = 1 / FINE_CELL
local FINE_OFFSET = 4096
local FINE_STRIDE = 8192
-- How far outside a piece its grid entries reach: ball radius plus slack. No ball may be bigger.
local MARGIN = 1.1

local DT = PhysicsConfig.DT

local World = {
	MAX_BALL_RADIUS = 0.9,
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

-- Slides and flows only shift, spins and swings only turn.
local function travels(mover: Mover): boolean
	local kind = mover.data.kind
	return kind == HoleData.MOVE_SLIDE or kind == HoleData.MOVE_FLOW
end

-- Lists `item` in every cell its box (grown by MARGIN) touches.
local function addToGrid<T>(
	grid: { [number]: { T } },
	perStud: number,
	item: T,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number
)
	for x = math.floor((minX - MARGIN) * perStud), math.floor((maxX + MARGIN) * perStud) do
		for z = math.floor((minZ - MARGIN) * perStud), math.floor((maxZ + MARGIN) * perStud) do
			local key = (x + OFFSET) * STRIDE + (z + OFFSET)
			local cell = grid[key]
			if cell then
				table.insert(cell, item)
			else
				grid[key] = { item }
			end
		end
	end
end

local function addSolid(grid: { [number]: { Collider } }, c: Collider)
	local ex = math.abs(c.rx.X) * c.hx + math.abs(c.ry.X) * c.hy + math.abs(c.rz.X) * c.hz
	local ez = math.abs(c.rx.Z) * c.hx + math.abs(c.ry.Z) * c.hy + math.abs(c.rz.Z) * c.hz
	local x, z = c.pos.X, c.pos.Z
	addToGrid(grid, INV_CELL, c, x - ex, x + ex, z - ez, z + ez)
end

-- Corners in counter-clockwise order seen from the solid side. Returns nil for slivers.
local function makeFace(a: Vector3, b: Vector3, c: Vector3, surface: number): Face?
	local ab, bc, ca = b - a, c - b, a - c
	local across = vector.cross(ab, c - a)
	local area = vector.magnitude(across)
	if area < 1e-5 then
		return nil
	end
	local normal = across / area
	local outBC = vector.normalize(vector.cross(bc, normal))
	return {
		surface = surface,
		a = a,
		b = b,
		c = c,
		normal = normal,
		ab = ab,
		bc = bc,
		ca = ca,
		outAB = vector.normalize(vector.cross(ab, normal)),
		outBC = outBC,
		outCA = vector.normalize(vector.cross(ca, normal)),
		reachBC = vector.dot(ab, outBC),
		invAB = 1 / vector.dot(ab, ab),
		invBC = 1 / vector.dot(bc, bc),
		invCA = 1 / vector.dot(ca, ca),
	}
end

local function buildFaces(data: HoleData.HoleData): { [number]: { Face } }
	local faces: { [number]: { Face } } = {}
	local vertices, triangles = data.vertices, data.triangles
	for i = 1, #triangles, 4 do
		local a, b, c = vertices[triangles[i]], vertices[triangles[i + 1]], vertices[triangles[i + 2]]
		local face = makeFace(a, b, c, triangles[i + 3])
		if face then
			addToGrid(
				faces,
				INV_FACE_CELL,
				face,
				math.min(a.X, b.X, c.X),
				math.max(a.X, b.X, c.X),
				math.min(a.Z, b.Z, c.Z),
				math.max(a.Z, b.Z, c.Z)
			)
		end
	end
	return faces
end

-- Is there a line on the ground, along one side of the triangle, that keeps it away from the small cell around x, z?
local function apart(from: Vector3, to: Vector3, third: Vector3, x: number, z: number): boolean
	local nx, nz = from.Z - to.Z, to.X - from.X
	local length = math.sqrt(nx * nx + nz * nz)
	if length < 1e-4 then
		return false
	end
	nx /= length
	nz /= length
	local middle = nx * (x - from.X) + nz * (z - from.Z)
	local other = nx * (third.X - from.X) + nz * (third.Z - from.Z)
	local wide = FINE_CELL * 0.5 * (math.abs(nx) + math.abs(nz)) + MARGIN
	return middle - wide > math.max(other, 0) or middle + wide < math.min(other, 0)
end

-- The faces a ball in the small cell around x, z may touch. They stay in order: of two faces that
-- are equally close the first one counts, everywhere and always.
local function sift(crowd: { Face }, x: number, z: number): { Face }
	local list = {}
	local far = FINE_CELL * 0.5 + MARGIN
	for _, face in crowd do
		local a, b, c = face.a, face.b, face.c
		if
			math.min(a.X, b.X, c.X) <= x + far
			and math.max(a.X, b.X, c.X) >= x - far
			and math.min(a.Z, b.Z, c.Z) <= z + far
			and math.max(a.Z, b.Z, c.Z) >= z - far
			and not apart(a, b, c, x, z)
			and not apart(b, c, a, x, z)
			and not apart(c, a, b, x, z)
		then
			table.insert(list, face)
		end
	end
	return list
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
			addSolid(grid, makeCollider(c, nil))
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
		if travels(mover) then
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
		faces = buildFaces(data),
		fineFaces = {},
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

-- Triangles that may touch a ball centred here (nil when there are none).
function World.nearbyFaces(world: World, x: number, z: number): { Face }?
	local crowd = world.faces[(math.floor(x * INV_FACE_CELL) + OFFSET) * STRIDE + (math.floor(
		z * INV_FACE_CELL
	) + OFFSET)]
	if not crowd or #crowd <= CROWDED then
		return crowd
	end
	local column, row = math.floor(x * INV_FINE_CELL), math.floor(z * INV_FINE_CELL)
	local key = (column + FINE_OFFSET) * FINE_STRIDE + (row + FINE_OFFSET)
	local list = world.fineFaces[key]
	if not list then
		list = sift(crowd, (column + 0.5) * FINE_CELL, (row + 0.5) * FINE_CELL)
		world.fineFaces[key] = list
	end
	return list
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

	if travels(mover) then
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
