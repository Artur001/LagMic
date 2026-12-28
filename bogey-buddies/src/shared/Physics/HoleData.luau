--!strict
--[[
	Plain-data description of one hole: everything the physics needs and nothing visual.

	Every hole ships as a JSON file made by the course tools in content/. The server and all
	clients read the same file with parse(), so they simulate with identical numbers.
	The file format is explained in docs/CONTENT_FORMAT.md.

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
	axis: Vector3, -- unit rotation axis, or the full travel offset for slides and flows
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

-- The land around the hole as a height map. A ball that lands on it is out of bounds.
export type GroundData = {
	x0: number, -- centre of the first column
	z0: number,
	nx: number,
	nz: number,
	heights: { number }, -- x runs fastest; NO_LAND where there is nothing
	highest: number,
	water: number, -- height of the water surface, NO_LAND without water
	sea: boolean, -- the water goes on beyond the map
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
	-- Floors, rails and everything curved: a triangle mesh, solid on its front side.
	vertices: { Vector3 },
	triangles: { number }, -- four numbers each: three vertex indices (from 1) and a surface id
	-- Obstacles made of simple shapes, and everything that moves.
	colliders: { ColliderData },
	movers: { MoverData },
	zones: { ZoneData },
	ground: GroundData?,
}

local PhysicsConfig = require(script.Parent.PhysicsConfig)
local Surfaces = require(script.Parent.Surfaces)

local HoleData = {
	SHAPE_BOX = 1,
	SHAPE_WEDGE = 2,
	SHAPE_CYLINDER = 3,
	SHAPE_BALL = 4,

	MOVE_SPIN = 1,
	MOVE_SWING = 2,
	MOVE_SLIDE = 3,
	MOVE_FLOW = 4,

	ZONE_WATER = 1,
	ZONE_WIND = 2,
	ZONE_PORTAL = 3,
	ZONE_PORTAL_EXIT = 4,
	ZONE_CANNON = 5,
	ZONE_MAGNET = 6,
	ZONE_GRAVITY = 7,
	ZONE_OUT = 8,

	GROUND_CELL = 4,
	NO_LAND = -1e6,
}

HoleData.moverKinds = {
	Spin = HoleData.MOVE_SPIN,
	Swing = HoleData.MOVE_SWING,
	Slide = HoleData.MOVE_SLIDE,
	Flow = HoleData.MOVE_FLOW,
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

HoleData.shapes = {
	Box = HoleData.SHAPE_BOX,
	Wedge = HoleData.SHAPE_WEDGE,
	Cylinder = HoleData.SHAPE_CYLINDER,
	Ball = HoleData.SHAPE_BALL,
} :: { [string]: number }

local function vec(list: { number }): Vector3
	return Vector3.new(list[1], list[2], list[3])
end

local function lookup(map: { [string]: number }, name: string, what: string): number
	local id = map[name]
	if not id then
		error(`HoleData: unknown {what} "{name}"`)
	end
	return id
end

local function surfaceId(name: string): number
	local surface = Surfaces.byName[name]
	if not surface then
		error(`HoleData: unknown surface "{name}"`)
	end
	return surface.id
end

local function parseGround(terrain: any): GroundData
	local heights: { number } = {}
	local highest = HoleData.NO_LAND
	for i, tenths in terrain.top do
		local height = if tenths == -9999 then HoleData.NO_LAND else tenths / 10
		heights[i] = height
		highest = math.max(highest, height)
	end
	local water = terrain.water or HoleData.NO_LAND
	return {
		x0 = terrain.x0,
		z0 = terrain.z0,
		nx = terrain.nx,
		nz = terrain.nz,
		heights = heights,
		highest = math.max(highest, water),
		water = water,
		sea = terrain.sea or false,
	}
end

-- Long lists are written as text, to keep the files short: whole numbers, each the difference to the one `step` places
-- earlier (content/golfkit/packed.py). Holes made by hand just have the list.
local function unpackNumbers(packed: any, step: number, scale: number): { number }
	if type(packed) == "table" then
		return packed
	end
	local whole: { number }, list: { number } = {}, {}
	local count = 0
	for word in string.gmatch(packed, "%S+") do
		count += 1
		local number = (tonumber(word) :: number) + (whole[count - step] or 0)
		whole[count] = number
		list[count] = number / scale
	end
	return list
end

function HoleData.parse(hole: any): HoleData
	local doc = hole.physics
	local corners = unpackNumbers(doc.verts, 3, 1000)
	local vertices: { Vector3 } = {}
	for i = 1, #corners, 3 do
		table.insert(vertices, Vector3.new(corners[i], corners[i + 1], corners[i + 2]))
	end

	local ids: { number } = {}
	for i, name in doc.surfaces do
		ids[i] = surfaceId(name)
	end
	local triangles: { number } = table.clone(unpackNumbers(doc.tris, 4, 1))
	for i = 4, #triangles, 4 do
		triangles[i] = ids[triangles[i]]
	end

	local colliders: { ColliderData } = {}
	for i, c in doc.solids do
		colliders[i] = {
			shape = lookup(HoleData.shapes, c.shape, "shape"),
			surface = surfaceId(c.surface),
			mover = c.mover or 0,
			pos = vec(c.pos),
			right = vec(c.right),
			up = vec(c.up),
			half = vec(c.half),
			power = c.power or 1,
		}
	end

	local movers: { MoverData } = {}
	for i, m in doc.movers do
		movers[i] = {
			kind = lookup(HoleData.moverKinds, m.kind, "mover"),
			pivot = vec(m.pivot),
			axis = vec(m.axis),
			period = m.period,
			amount = m.amount or 0,
			phase = m.phase or 0,
			dwell = m.dwell or 0,
		}
	end

	local zones: { ZoneData } = {}
	for i, z in doc.zones do
		zones[i] = {
			kind = lookup(HoleData.zoneKinds, z.kind, "zone"),
			pos = vec(z.pos),
			right = vec(z.right),
			up = vec(z.up),
			half = vec(z.half),
			power = z.power or 1,
			link = z.link or 0,
		}
	end

	return {
		par = hole.par,
		gravity = doc.gravity or 1,
		tee = vec(doc.tee),
		teeLook = vec(doc.look),
		cupPos = vec(doc.cup),
		cupUp = vec(doc.cupUp or { 0, 1, 0 }),
		cupRadius = doc.cupRadius or PhysicsConfig.CUP_RADIUS,
		killY = doc.killY,
		boundsMin = vec(doc.boundsMin),
		boundsMax = vec(doc.boundsMax),
		vertices = vertices,
		triangles = triangles,
		colliders = colliders,
		movers = movers,
		zones = zones,
		ground = if hole.terrain then parseGround(hole.terrain) else nil,
	}
end

return HoleData
