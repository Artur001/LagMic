--!native
--!strict
--!optimize 2
--[[
	The ball simulation. Pure maths on a World: no Instances, no services, no randomness.

	BallSim.step(world, ball, tick, events) advances one ball by one fixed tick. The server runs
	it as the authority; a client runs the same code to show its own ball without waiting for the
	network, and to draw the aim preview.

	Pass an `events` table to hear about bounces, splashes, the cup and so on. Pass nil when
	re-simulating the past, so sounds and effects do not play twice.
]]

local HoleData = require(script.Parent.HoleData)
local PhysicsConfig = require(script.Parent.PhysicsConfig)
local Surfaces = require(script.Parent.Surfaces)
local World = require(script.Parent.World)

type World = World.World
type Face = World.Face
type Collider = World.Collider
type Mover = World.Mover
type Zone = World.Zone

export type EventKind =
	"Bounce" -- hit something like a wall
	| "Land" -- hit the ground from the air
	| "Kick" -- thrown off by a bumper or trampoline
	| "Boost" -- rolled onto a boost pad
	| "Portal"
	| "CannonLoad"
	| "CannonFire"
	| "Splash" -- water, lava
	| "Out" -- out of bounds
	| "Respawn"
	| "LipOut" -- crossed the hole without dropping
	| "Sink"
	| "Rest"
	| "BallHit" -- hit another ball
	| "BubblePop" -- a bubble saved the ball from being lost

export type Event = {
	kind: EventKind,
	tick: number,
	pos: Vector3,
	normal: Vector3,
	speed: number,
	surface: number,
}

export type Ball = {
	pos: Vector3,
	vel: Vector3,
	prevPos: Vector3,
	state: number, -- BallSim.REST ...
	ready: boolean, -- may be hit right now
	timer: number, -- ticks left in HAZARD and HELD
	still: number, -- ticks spent (almost) not moving
	shotTicks: number, -- ticks since the ball was last set in motion
	airTicks: number, -- ticks since it last touched the ground
	groundNormal: Vector3,
	groundSurface: number,
	lastRest: Vector3, -- where a hazard sends it back to
	zoneLock: number, -- portal/cannon exit the ball has to leave before zones work again
	held: number, -- cannon zone it sits in
	overCup: boolean,
	boosting: boolean,
	riding: boolean, -- stands on something that moves
	-- Modifiers. Multipliers, 1 = normal:
	radius: number,
	grip: number,
	bounce: number,
	gravity: number,
	-- Party extras, 0 = off:
	wobble: number, -- sideways swerving while rolling, studs/s^2
	cupPull: number, -- the cup attracts the ball from this far away
	bubble: number, -- 1 = the next splash or fall bounces instead of losing the ball
	immune: number, -- ticks during which nothing can lose the ball
}

local BallSim = {
	REST = 0,
	MOVING = 1,
	HAZARD = 2,
	HELD = 3,
	SUNK = 4,
	FROZEN = 5, -- stopped in place, even in the air, until it is hit
}

local REST, MOVING, HAZARD, HELD, SUNK =
	BallSim.REST, BallSim.MOVING, BallSim.HAZARD, BallSim.HELD, BallSim.SUNK

local DT = PhysicsConfig.DT
local ZERO = Vector3.zero
local UP = Vector3.yAxis
local FAR = 1e9

local BOX, WEDGE, CYLINDER = HoleData.SHAPE_BOX, HoleData.SHAPE_WEDGE, HoleData.SHAPE_CYLINDER

local MAX_SUBSTEP_TRAVEL = PhysicsConfig.MAX_SUBSTEP_TRAVEL
local MAX_SUBSTEPS = PhysicsConfig.MAX_SUBSTEPS
local ITERATIONS = PhysicsConfig.CONTACT_ITERATIONS
local GROUND_Y = PhysicsConfig.GROUND_NORMAL_Y
local GROUND_BOUNCE_MIN = PhysicsConfig.GROUND_BOUNCE_MIN
local WALL_BOUNCE_MIN = PhysicsConfig.WALL_BOUNCE_MIN
local GRAZE = PhysicsConfig.GRAZE_RATIO
local RAMP_GRACE = PhysicsConfig.RAMP_GRACE_TICKS
local RAMP_MAX = PhysicsConfig.RAMP_MAX_RATIO
local SPEED_LIMIT = PhysicsConfig.SPEED_LIMIT
local CUP_PLATE = PhysicsConfig.CUP_PLATE_RADIUS
local CUP_DEPTH = PhysicsConfig.CUP_DEPTH
local CUP_SINK = PhysicsConfig.CUP_SINK_DEPTH
-- Almost straight above an edge still counts as the face, so joins that are a hair out of line
-- do not make the ball hop.
local FACE_COS = 0.94
-- A ball pushed this far through a face is still pushed back out of the front.
local BEHIND = -0.5

local GROUND_CELL, NO_LAND = HoleData.GROUND_CELL, HoleData.NO_LAND

local surfaceList = Surfaces.list
local WATER = Surfaces.byName.Water.id
local dot, cross, magnitude = vector.dot, vector.cross, vector.magnitude
local abs, sqrt, max, min, clamp, ceil, floor =
	math.abs, math.sqrt, math.max, math.min, math.clamp, math.ceil, math.floor

function BallSim.newBall(pos: Vector3): Ball
	return {
		pos = pos,
		vel = ZERO,
		prevPos = pos,
		state = REST,
		ready = true,
		timer = 0,
		still = 0,
		shotTicks = 0,
		airTicks = 0,
		groundNormal = UP,
		groundSurface = 1,
		lastRest = pos,
		zoneLock = 0,
		held = 0,
		overCup = false,
		boosting = false,
		riding = false,
		radius = PhysicsConfig.BALL_RADIUS,
		grip = 1,
		bounce = 1,
		gravity = 1,
		wobble = 0,
		cupPull = 0,
		bubble = 0,
		immune = 0,
	}
end

function BallSim.copy(ball: Ball): Ball
	return table.clone(ball)
end

-- Overwrites one ball with another without creating a table.
function BallSim.assign(target: Ball, source: Ball)
	for key, value in source :: any do
		(target :: any)[key] = value
	end
end

local function emit(
	events: { Event }?,
	kind: EventKind,
	tick: number,
	pos: Vector3,
	normal: Vector3,
	speed: number,
	surface: number
)
	if events then
		table.insert(events, {
			kind = kind,
			tick = tick,
			pos = pos,
			normal = normal,
			speed = speed,
			surface = surface,
		})
	end
end

--[[
	Distance from point p to the surface of a solid (negative when p is inside) and the direction
	that leads out of the solid. Every shape is a product of an interval and a flat outline, so
	the nearest point can be found for the two parts separately.
]]
local function probe(c: Collider, p: Vector3, reach: number): (number, Vector3)
	local d = p - c.pos
	local rx, ry, rz = c.rx, c.ry, c.rz
	local x, y, z = dot(d, rx), dot(d, ry), dot(d, rz)
	local hx, hy, hz = c.hx, c.hy, c.hz
	local shape = c.shape

	local ax = abs(x) - hx
	if ax > reach then
		return FAR, UP
	end

	if shape == BOX then
		local ay, az = abs(y) - hy, abs(z) - hz
		if ay > reach or az > reach then
			return FAR, UP
		end
		if ax <= 0 and ay <= 0 and az <= 0 then
			-- Centre inside: leave through the nearest face, upwards when in doubt.
			if ay >= ax - 0.02 and ay >= az - 0.02 then
				return ay, if y >= 0 then ry else -ry
			elseif ax >= az then
				return ax, if x >= 0 then rx else -rx
			end
			return az, if z >= 0 then rz else -rz
		end
		local ox = if ax > 0 then (if x > 0 then ax else -ax) else 0
		local oy = if ay > 0 then (if y > 0 then ay else -ay) else 0
		local oz = if az > 0 then (if z > 0 then az else -az) else 0
		local dist = sqrt(ox * ox + oy * oy + oz * oz)
		if abs(oy) > dist * FACE_COS then
			return abs(oy), if oy > 0 then ry else -ry
		end
		return dist, (rx * ox + ry * oy + rz * oz) / dist
	end

	-- Outline part: signed distance and direction in the local y/z plane.
	local flat, ny, nz
	if shape == CYLINDER then
		local rho = sqrt(y * y + z * z)
		flat = rho - min(hy, hz)
		if rho > 1e-6 then
			ny, nz = y / rho, z / rho
		else
			ny, nz = 1, 0
		end
	elseif shape == WEDGE then
		-- Right triangle: flat bottom, vertical back (+z), slope from front bottom to back top.
		if abs(y) - hy > reach or abs(z) - hz > reach then
			return FAR, UP
		end
		local len = sqrt(hy * hy + hz * hz)
		local sy, sz = hz / len, -hy / len
		local slope = (y + hy) * sy + (z + hz) * sz
		local below, behind = -hy - y, z - hz
		if slope <= 0 and below <= 0 and behind <= 0 then
			if slope >= below and slope >= behind then
				flat, ny, nz = slope, sy, sz
			elseif behind >= below then
				flat, ny, nz = behind, 0, 1
			else
				flat, ny, nz = below, -1, 0
			end
		else
			-- Nearest point on each of the three edges.
			local t = clamp(((y + hy) * hy + (z + hz) * hz) / (2 * (hy * hy + hz * hz)), 0, 1)
			local dy, dz = y - (-hy + 2 * hy * t), z - (-hz + 2 * hz * t)
			local best = dy * dy + dz * dz
			local by, bz = y + hy, z - clamp(z, -hz, hz)
			local d2 = by * by + bz * bz
			if d2 < best then
				best, dy, dz = d2, by, bz
			end
			by, bz = y - clamp(y, -hy, hy), z - hz
			d2 = by * by + bz * bz
			if d2 < best then
				best, dy, dz = d2, by, bz
			end
			flat = sqrt(best)
			if flat > 1e-6 then
				ny, nz = dy / flat, dz / flat
			else
				ny, nz = sy, sz
			end
		end
	else
		-- Ball
		local r = min(hx, hy, hz)
		local dist = magnitude(d)
		if dist < 1e-6 then
			return -r, UP
		end
		return dist - r, d / dist
	end

	if flat > reach then
		return FAR, UP
	end
	if ax <= 0 then
		if flat <= 0 and ax > flat then
			return ax, if x >= 0 then rx else -rx
		end
		return flat, ry * ny + rz * nz
	elseif flat <= 0 then
		return ax, if x >= 0 then rx else -rx
	end
	local dist = sqrt(ax * ax + flat * flat)
	local ox = if x >= 0 then ax else -ax
	return dist, (rx * ox + (ry * ny + rz * nz) * flat) / dist
end
BallSim.probe = probe

-- Same question for one triangle of the mesh. Faces are solid from the front only.
local function probeFace(f: Face, p: Vector3, reach: number): (number, Vector3)
	local fromA = p - f.a
	local normal = f.normal
	local height = dot(fromA, normal)
	if height > reach or height < BEHIND then
		return FAR, UP
	end
	local overAB = dot(fromA, f.outAB)
	local overBC = dot(fromA, f.outBC) - f.reachBC
	local overCA = dot(fromA, f.outCA)
	if overAB <= 0 and overBC <= 0 and overCA <= 0 then
		return height, normal
	end
	if height < 0 or overAB > reach or overBC > reach or overCA > reach then
		return FAR, UP
	end

	-- Beside the triangle: the nearest point lies on one of the edges the ball is beyond. A ball on
	-- the lip counts as standing on the face, so the search goes a little further than `reach`: otherwise it would lose its
	-- footing for a moment, drop back, and hang there trembling without ever coming to rest.
	local best = reach * reach / (FACE_COS * FACE_COS)
	local offset = ZERO
	if overAB > 0 then
		local d = fromA - f.ab * clamp(dot(fromA, f.ab) * f.invAB, 0, 1)
		local sq = dot(d, d)
		if sq < best then
			best, offset = sq, d
		end
	end
	if overBC > 0 then
		local fromB = p - f.b
		local d = fromB - f.bc * clamp(dot(fromB, f.bc) * f.invBC, 0, 1)
		local sq = dot(d, d)
		if sq < best then
			best, offset = sq, d
		end
	end
	if overCA > 0 then
		local fromC = p - f.c
		local d = fromC - f.ca * clamp(dot(fromC, f.ca) * f.invCA, 0, 1)
		local sq = dot(d, d)
		if sq < best then
			best, offset = sq, d
		end
	end
	if offset == ZERO then
		return FAR, UP
	end
	local dist = sqrt(best)
	if height > dist * FACE_COS then
		return height, normal
	elseif dist > reach then
		return FAR, UP
	end
	return dist, offset / dist
end

-- Same question for the cup: a flat ring of floor with a round shaft in the middle.
local function probeCup(world: World, p: Vector3): (number, Vector3)
	local up = world.cupUp
	local rel = p - world.cupPos
	local h = dot(rel, up)
	local flat = rel - up * h
	local rho = magnitude(flat)
	local radius = world.cupRadius
	if rho >= radius then
		if rho > CUP_PLATE or h < -0.45 then
			return FAR, UP
		end
		return h, up
	end

	local out = if rho > 1e-5 then flat / rho else ZERO
	local gap = radius - rho
	if h >= 0 then
		-- Nearest solid point is on the rim.
		local dist = sqrt(gap * gap + h * h)
		return dist, (up * h - out * gap) / dist
	end
	local bottom = h + CUP_DEPTH
	if bottom < gap or rho <= 1e-5 then
		return bottom, up
	end
	return gap, -out
end

local function insideZone(z: Zone, p: Vector3): boolean
	local d = p - z.pos
	return abs(dot(d, z.rx)) <= z.hx and abs(dot(d, z.ry)) <= z.hy and abs(dot(d, z.rz)) <= z.hz
end

-- Speed of the solid itself where the ball touches it.
local function surfaceVelocity(c: Collider, point: Vector3): Vector3
	local mover = c.mover
	if mover then
		return mover.linear + cross(mover.angular, point - mover.pivot)
	end
	return ZERO
end

-- The ball is lost: it waits a moment and returns to where it was hit from.
-- Returns false when a bubble (or its after-effect) saves it.
local function toHazard(
	ball: Ball,
	kind: EventKind,
	tick: number,
	events: { Event }?,
	surface: number
): boolean
	if ball.immune > 0 then
		return false
	end
	if ball.bubble > 0 then
		ball.bubble = 0
		ball.immune = PhysicsConfig.BUBBLE_TICKS
		ball.vel = Vector3.new(ball.vel.X, max(ball.vel.Y, 0) + PhysicsConfig.BUBBLE_SPEED, ball.vel.Z)
		ball.airTicks = RAMP_GRACE + 1
		emit(events, "BubblePop", tick, ball.pos, UP, PhysicsConfig.BUBBLE_SPEED, surface)
		return false
	end
	emit(events, kind, tick, ball.pos, UP, magnitude(ball.vel), surface)
	ball.state = HAZARD
	ball.timer = PhysicsConfig.HAZARD_TICKS
	ball.vel = ZERO
	ball.ready = false
	ball.overCup = false
	ball.boosting = false
	return true
end

local function comeToRest(ball: Ball, tick: number, events: { Event }?)
	ball.state = REST
	ball.vel = ZERO
	ball.ready = true
	ball.still = 0
	ball.shotTicks = 0
	ball.boosting = false
	emit(events, "Rest", tick, ball.pos, ball.groundNormal, 0, ball.groundSurface)
end

-- Height of the land below a point, NO_LAND where there is none.
local function groundHeight(ground: HoleData.GroundData, x: number, z: number): number
	local u = (x - ground.x0) / GROUND_CELL
	local v = (z - ground.z0) / GROUND_CELL
	local i, j = floor(u), floor(v)
	local nx = ground.nx
	if i < 0 or j < 0 or i >= nx - 1 or j >= ground.nz - 1 then
		return NO_LAND
	end
	local heights = ground.heights
	local k = j * nx + i + 1
	local a, b, c, d = heights[k], heights[k + 1], heights[k + nx], heights[k + nx + 1]
	if min(a, b, c, d) == NO_LAND then
		return NO_LAND
	end
	u -= i
	v -= j
	return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v
end

-- Did the ball fall onto the land or into the water around the hole?
local function fellOff(ground: HoleData.GroundData, pos: Vector3): EventKind?
	if pos.Y > ground.highest + 1 then
		return nil
	end
	local land = groundHeight(ground, pos.X, pos.Z)
	if pos.Y < ground.water and land < ground.water and (land ~= NO_LAND or ground.sea) then
		return "Splash"
	end
	return if pos.Y < land + 0.3 then "Out" else nil
end

-- Portals, cannons, water, bounds. Returns true when the ball left the MOVING state.
local function applyZones(world: World, ball: Ball, tick: number, events: { Event }?): boolean
	local pos = ball.pos
	local data = world.data
	local lo, hi = data.boundsMin, data.boundsMax
	if pos.Y < data.killY or pos.X < lo.X or pos.X > hi.X or pos.Z < lo.Z or pos.Z > hi.Z or pos.Y > hi.Y then
		return toHazard(ball, "Out", tick, events, 1)
	end
	if data.ground and ball.airTicks > 0 then
		local fell = fellOff(data.ground, pos)
		if fell then
			return toHazard(ball, fell, tick, events, if fell == "Splash" then WATER else 1)
		end
	end

	local lock = ball.zoneLock
	if lock ~= 0 and not insideZone(world.zones[lock], pos) then
		ball.zoneLock = 0
		lock = 0
	end

	for _, z in world.zones do
		local kind = z.kind
		if kind == HoleData.ZONE_WATER then
			if insideZone(z, pos) then
				return toHazard(ball, "Splash", tick, events, WATER)
			end
		elseif kind == HoleData.ZONE_OUT then
			if insideZone(z, pos) then
				return toHazard(ball, "Out", tick, events, 1)
			end
		elseif kind == HoleData.ZONE_PORTAL then
			if z.link ~= 0 and lock ~= z.index and insideZone(z, pos) then
				local exit = world.zones[z.link]
				local speed = max(magnitude(ball.vel), PhysicsConfig.PORTAL_MIN_SPEED)
				emit(events, "Portal", tick, pos, exit.front, speed, 1)
				ball.pos = exit.pos
				ball.prevPos = exit.pos
				ball.vel = exit.front * speed
				ball.zoneLock = z.link
				ball.airTicks = RAMP_GRACE + 1
				emit(events, "Portal", tick, exit.pos, exit.front, speed, 1)
				return false
			end
		elseif kind == HoleData.ZONE_CANNON then
			if lock ~= z.index and insideZone(z, pos) then
				ball.state = HELD
				ball.timer = PhysicsConfig.CANNON_HOLD_TICKS
				ball.held = z.index
				ball.vel = ZERO
				ball.boosting = false
				emit(events, "CannonLoad", tick, pos, z.front, 0, 1)
				return true
			end
		end
	end
	return false
end

local function stepMoving(world: World, ball: Ball, tick: number, events: { Event }?)
	local pos, vel = ball.pos, ball.vel
	local radius = ball.radius
	ball.prevPos = pos

	local substeps = clamp(ceil(magnitude(vel) * DT / MAX_SUBSTEP_TRAVEL), 1, MAX_SUBSTEPS)
	local dt = DT / substeps

	-- Forces that are the same for the whole tick.
	local gravity = world.gravity * ball.gravity
	local push = ZERO
	for _, z in world.zones do
		local kind = z.kind
		if kind == HoleData.ZONE_WIND then
			if insideZone(z, pos) then
				push += z.front * z.power
			end
		elseif kind == HoleData.ZONE_MAGNET then
			if insideZone(z, pos) then
				local to = z.pos - pos
				local dist = magnitude(to)
				if dist > 0.05 then
					push += to * (z.power / dist)
				end
			end
		elseif kind == HoleData.ZONE_GRAVITY then
			if insideZone(z, pos) then
				gravity *= z.power
			end
		end
	end
	if ball.airTicks == 0 then
		if ball.cupPull > 0 then
			local to = world.cupPos - pos
			local dist = magnitude(to)
			if dist < ball.cupPull and dist > world.cupRadius then
				push += to * (PhysicsConfig.CUP_PULL_ACCEL / dist)
			end
		end
		if ball.wobble > 0 then
			local side = cross(vel, UP)
			local length = magnitude(side)
			if length > 1 then
				push += side * (ball.wobble * math.sin(ball.shotTicks * 0.09) / length)
			end
		end
	end
	local accel = push - UP * gravity

	-- Moving obstacles that could be touched during this tick.
	local movers = world.movers
	local travel = magnitude(vel) * DT + radius + 0.5
	local anyMover = false
	for _, mover in movers do
		local near = magnitude(pos - mover.sweepCenter) < mover.sweepRadius + travel
		mover.near = near
		if near then
			World.pose(mover, tick + 1)
			anyMover = true
		end
	end

	local cupPos, cupUp, cupRadius = world.cupPos, world.cupUp, world.cupRadius
	local rolling = ball.airTicks <= RAMP_GRACE
	local grounded = ball.airTicks == 0
	local groundNormal, groundSurface = ball.groundNormal, ball.groundSurface
	local groundSpeed = ZERO
	local groundIsMover = false
	local boosting = false
	local drawnIn = false -- the cup's pull is winning against friction
	local hazard: EventKind? = nil
	local hazardSurface = 1

	for _ = 1, substeps do
		-- Over the hole?
		local rel = pos - cupPos
		local h = dot(rel, cupUp)
		local overCup = false
		if h < radius + 0.15 and h > -CUP_DEPTH - 1 then
			local flat = rel - cupUp * h
			local rho = magnitude(flat)
			if rho < cupRadius then
				overCup = true
			elseif grounded and rho < PhysicsConfig.CUP_ASSIST_RADIUS then
				local speed = magnitude(vel)
				if speed < PhysicsConfig.CUP_ASSIST_SPEED then
					local share = 1 - (rho - cupRadius) / (PhysicsConfig.CUP_ASSIST_RADIUS - cupRadius)
					local assist = PhysicsConfig.CUP_ASSIST_ACCEL * share
					vel -= flat * (assist * dt / rho)
					drawnIn = assist > surfaceList[groundSurface].roll * ball.grip * 1.05
				end
			end
		end
		if ball.overCup and not overCup then
			emit(events, "LipOut", tick, pos, cupUp, magnitude(vel), 1)
		end
		ball.overCup = overCup

		local pull = if overCup then push - UP * (gravity * PhysicsConfig.CUP_GRAVITY) else accel
		vel += pull * dt
		pos += vel * dt
		grounded = false

		local ground: Collider? = nil
		-- Over the cup only the cup counts, so the floor needs no hole in the physics.
		local statics = if overCup then nil else World.nearby(world, pos.X, pos.Z)
		local faces = if overCup then nil else World.nearbyFaces(world, pos.X, pos.Z)

		for _ = 1, ITERATIONS do
			-- Deepest contact first: once the ball stands on one tile, the edge of the next,
			-- level tile no longer touches it. That is what makes seams between parts invisible.
			local bestDist, bestNormal = probeCup(world, pos)
			local best: Collider? = nil
			local bestSurface = 1
			if faces then
				for _, face in faces do
					local dist, normal = probeFace(face, pos, radius)
					if dist < bestDist then
						bestDist, bestNormal, bestSurface = dist, normal, face.surface
					end
				end
			end
			if statics then
				for _, c in statics do
					local dist, normal = probe(c, pos, radius)
					if dist < bestDist then
						bestDist, bestNormal, best = dist, normal, c
					end
				end
			end
			if anyMover then
				for _, mover in movers do
					if mover.near then
						for _, c in mover.colliders do
							local dist, normal = probe(c, pos, radius)
							if dist < bestDist then
								bestDist, bestNormal, best = dist, normal, c
							end
						end
					end
				end
			end
			if bestDist >= radius then
				break
			end

			local normal = bestNormal
			local contact = pos - normal * bestDist
			pos += normal * (radius - bestDist)

			local surface = surfaceList[if best then best.surface else bestSurface]
			local isGround = normal.Y > GROUND_Y
			if surface.hazard then
				hazard = if surface.name == "OutOfBounds" then "Out" :: EventKind else "Splash" :: EventKind
				hazardSurface = surface.id
			end

			local moving = if best then surfaceVelocity(best, contact) else ZERO
			if best and surface.carry > 0 and isGround then
				moving += best.front * best.power
			end

			local relative = vel - moving
			local vn = dot(relative, normal)
			if vn < 0 then
				local impact = -vn
				local tangent = relative - normal * vn
				local along = magnitude(tangent)
				-- The part of the impact that is a real change of direction, not just this
				-- sub-step's gravity pressing the ball onto the floor it already rolls on.
				local turn = max(impact + dot(pull, normal) * dt, 0)
				local out = 0
				local quiet = true
				if isGround then
					if rolling and impact < along * RAMP_MAX then
						-- Rolling on, possibly onto a ramp: follow it. Gentle ramps cost no speed.
						local ratio = turn / along
						local full = sqrt(1 + ratio * ratio)
						tangent *= full + (1 - full) * clamp((ratio - 0.3) / (RAMP_MAX - 0.3), 0, 1)
					elseif impact > GROUND_BOUNCE_MIN then
						out = impact * surface.hop * ball.bounce
						quiet = false
					end
				elseif impact < along * GRAZE then
					local ratio = turn / along
					tangent *= sqrt(1 + ratio * ratio)
				elseif impact > WALL_BOUNCE_MIN then
					out = min(impact * surface.bounce * ball.bounce, impact * 1.05)
					quiet = impact < 2
				end

				if surface.kick > 0 and impact > 1.5 and best then
					out = max(out, surface.kick * best.power)
					emit(events, "Kick", tick, contact, normal, out, surface.id)
				elseif not quiet then
					emit(
						events,
						if isGround then "Land" else "Bounce",
						tick,
						contact,
						normal,
						impact,
						surface.id
					)
				end
				vel = moving + tangent + normal * out
			end

			if isGround then
				grounded = true
				ground = best
				groundNormal = normal
				groundSurface = surface.id
				groundSpeed = moving
				groundIsMover = best ~= nil and best.mover ~= nil
				rolling = true
			end
		end

		if ball.overCup or overCup then
			local inside = pos - cupPos
			local depth = dot(inside, cupUp)
			if depth < -CUP_SINK and magnitude(inside - cupUp * depth) < cupRadius then
				ball.pos = pos
				ball.vel = vel
				ball.state = SUNK
				ball.timer = 120
				ball.ready = false
				ball.still = 0
				ball.boosting = false
				emit(events, "Sink", tick, cupPos, cupUp, magnitude(vel), 1)
				return
			end
		end

		if hazard then
			ball.pos = pos
			ball.vel = vel
			if toHazard(ball, hazard, tick, events, hazardSurface) then
				return
			end
			vel = ball.vel
			hazard = nil
		end

		if grounded then
			local surface = surfaceList[groundSurface]
			local relative = vel - groundSpeed
			local vn = dot(relative, groundNormal)
			local tangent = relative - groundNormal * vn
			if surface.drive > 0 and ground then
				local along = ground.front - groundNormal * dot(ground.front, groundNormal)
				tangent += along * (surface.drive * ground.power * dt)
				boosting = true
			end
			local speed = magnitude(tangent)
			local loss = (surface.roll + surface.drag * speed) * ball.grip * dt
			if loss >= speed then
				tangent = ZERO
			else
				tangent *= (speed - loss) / speed
			end
			vel = groundSpeed + tangent + groundNormal * vn
		end
	end

	local speed = magnitude(vel)
	if speed > SPEED_LIMIT then
		vel *= SPEED_LIMIT / speed
	end

	ball.pos = pos
	ball.vel = vel
	ball.groundNormal = groundNormal
	ball.groundSurface = groundSurface
	ball.airTicks = if grounded then 0 else ball.airTicks + 1
	ball.shotTicks += 1
	ball.riding = grounded and groundIsMover
	ball.immune = max(ball.immune - 1, 0)
	if boosting and not ball.boosting then
		emit(events, "Boost", tick, pos, groundNormal, magnitude(vel), groundSurface)
	end
	ball.boosting = boosting

	if applyZones(world, ball, tick, events) then
		return
	end

	-- Coming to rest. On a moving platform the ball keeps being simulated (it rides along) but may be hit.
	if grounded and not drawnIn and magnitude(ball.vel - groundSpeed) < PhysicsConfig.REST_SPEED then
		ball.still += 1
	else
		ball.still = 0
		ball.ready = false
	end
	if ball.still >= PhysicsConfig.REST_TICKS then
		if groundIsMover then
			ball.ready = true
			ball.shotTicks = 0
		elseif magnitude(groundSpeed) < 0.01 then
			comeToRest(ball, tick, events)
			return
		end
	end
	if ball.shotTicks >= PhysicsConfig.MAX_SHOT_TICKS then
		if ball.airTicks < 30 and not groundIsMover then
			comeToRest(ball, tick, events)
		else
			toHazard(ball, "Out", tick, events, 1)
		end
	end
end

-- A resting ball only moves again when an obstacle runs into it.
local function stepResting(world: World, ball: Ball, tick: number)
	local pos, radius = ball.pos, ball.radius
	ball.prevPos = pos
	for _, mover in world.movers do
		if magnitude(pos - mover.sweepCenter) < mover.sweepRadius + radius then
			World.pose(mover, tick + 1)
			for _, c in mover.colliders do
				if probe(c, pos, radius) < radius - 0.002 then
					-- lastRest stays where the ball was hit from: here it could be swept away forever.
					ball.state = MOVING
					ball.ready = false
					ball.still = 0
					ball.shotTicks = 0
					ball.airTicks = 0
					return
				end
			end
		end
	end
end

local function stepSunk(world: World, ball: Ball)
	if ball.timer <= 0 then
		ball.vel = ZERO
		ball.prevPos = ball.pos
		return
	end
	ball.timer -= 1
	ball.prevPos = ball.pos
	local vel = ball.vel - world.cupUp * (world.gravity * DT)
	local pos = ball.pos + vel * DT
	for _ = 1, 3 do
		local dist, normal = probeCup(world, pos)
		if dist >= ball.radius then
			break
		end
		pos += normal * (ball.radius - dist)
		local vn = dot(vel, normal)
		if vn < 0 then
			vel -= normal * (vn * 1.35)
			vel *= 0.9
		end
	end
	ball.pos = pos
	ball.vel = vel
end

function BallSim.step(world: World, ball: Ball, tick: number, events: { Event }?)
	local state = ball.state
	if state == MOVING then
		stepMoving(world, ball, tick, events)
	elseif state == REST then
		if #world.movers > 0 then
			stepResting(world, ball, tick)
		else
			ball.prevPos = ball.pos
		end
	elseif state == HAZARD then
		ball.prevPos = ball.pos
		ball.timer -= 1
		if ball.timer <= 0 then
			ball.pos = ball.lastRest
			ball.prevPos = ball.lastRest
			ball.vel = ZERO
			ball.state = REST
			ball.ready = true
			ball.still = 0
			ball.shotTicks = 0
			ball.airTicks = 0
			ball.zoneLock = 0
			ball.groundNormal = UP
			emit(events, "Respawn", tick, ball.pos, UP, 0, 1)
		end
	elseif state == HELD then
		ball.timer -= 1
		local zone = world.zones[ball.held]
		local exit = if zone.link ~= 0 then world.zones[zone.link] else zone
		ball.pos = exit.pos
		ball.prevPos = exit.pos
		if ball.timer <= 0 then
			ball.vel = exit.front * exit.power
			ball.state = MOVING
			ball.zoneLock = exit.index
			ball.held = 0
			ball.airTicks = RAMP_GRACE + 1
			ball.shotTicks = 0
			emit(events, "CannonFire", tick, exit.pos, exit.front, exit.power, 1)
		end
	elseif state == SUNK then
		stepSunk(world, ball)
	else
		ball.prevPos = ball.pos
	end
end

function BallSim.launchSpeed(power: number): number
	local p = clamp(power, 0, 1)
	return PhysicsConfig.SHOT_MIN_SPEED
		+ (PhysicsConfig.SHOT_MAX_SPEED - PhysicsConfig.SHOT_MIN_SPEED) * p ^ PhysicsConfig.SHOT_CURVE
end

-- Hits the ball. `direction` is flattened onto the ground the ball lies on.
function BallSim.strike(ball: Ball, direction: Vector3, power: number)
	local normal = if ball.state == BallSim.FROZEN then UP else ball.groundNormal
	local flat = Vector3.new(direction.X, 0, direction.Z)
	local along = flat - normal * dot(flat, normal)
	local length = magnitude(along)
	if length < 1e-4 then
		return
	end
	if ball.state == REST then
		-- Only firm ground is a place to come back to: not a raft, not mid-air.
		ball.lastRest = ball.pos
	end
	ball.vel += along * (BallSim.launchSpeed(power) / length)
	ball.state = MOVING
	ball.ready = false
	ball.still = 0
	ball.shotTicks = 0
	ball.airTicks = 0
	ball.zoneLock = 0
end

-- Puts the ball down somewhere, ready to be hit.
function BallSim.place(ball: Ball, pos: Vector3)
	ball.pos = pos
	ball.prevPos = pos
	ball.lastRest = pos
	ball.vel = ZERO
	ball.state = REST
	ball.ready = true
	ball.timer = 0
	ball.still = 0
	ball.shotTicks = 0
	ball.airTicks = 0
	ball.groundNormal = UP
	ball.zoneLock = 0
	ball.held = 0
	ball.overCup = false
	ball.boosting = false
	ball.riding = false
	ball.immune = 0
end

-- Adds speed to a ball that lies or moves, without counting as a hit (party extras).
function BallSim.shove(ball: Ball, change: Vector3)
	if ball.state == REST then
		ball.lastRest = ball.pos
	elseif ball.state ~= MOVING then
		return
	end
	if change.Y > 0 then
		ball.vel = Vector3.new(ball.vel.X, max(ball.vel.Y, 0), ball.vel.Z)
		ball.airTicks = RAMP_GRACE + 1
	end
	ball.vel += change
	ball.state = MOVING
	ball.ready = false
	ball.still = 0
	ball.shotTicks = 0
end

-- Stops the ball where it is, even in the air, until it is hit again.
function BallSim.freeze(ball: Ball)
	if ball.state ~= MOVING then
		return
	end
	ball.state = BallSim.FROZEN
	ball.vel = ZERO
	ball.prevPos = ball.pos
	ball.ready = true
	ball.still = 0
	ball.shotTicks = 0
	ball.riding = false
end

--[[
	Two balls hitting each other during the tick that was just simulated for both.
	Equal masses, so they trade speed along the line between them. Uses the path travelled
	during the tick, not just the end points: fast balls must not jump through each other.
	Returns true when they touched.
]]
function BallSim.collide(a: Ball, b: Ball, tick: number, events: { Event }?): boolean
	if a.state > MOVING or b.state > MOVING or (a.state == REST and b.state == REST) then
		return false
	end
	local reach = a.radius + b.radius
	local start = a.prevPos - b.prevPos
	local move = (a.pos - a.prevPos) - (b.pos - b.prevPos)
	local moveSq = dot(move, move)
	local t = if moveSq > 1e-9 then clamp(-dot(start, move) / moveSq, 0, 1) else 1
	local closest = start + move * t
	if dot(closest, closest) >= reach * reach then
		return false
	end

	-- Back up to the first moment of contact.
	local along = dot(start, move)
	local c = dot(start, start) - reach * reach
	local hit = 0
	if c > 0 and moveSq > 1e-9 then
		hit = clamp((-along - sqrt(max(along * along - moveSq * c, 0))) / moveSq, 0, 1)
	end
	local pa = a.prevPos + (a.pos - a.prevPos) * hit
	local pb = b.prevPos + (b.pos - b.prevPos) * hit
	local between = pa - pb
	local dist = magnitude(between)
	local normal = if dist > 1e-4 then between / dist else Vector3.xAxis
	local closing = -dot(a.vel - b.vel, normal)

	-- Separate, half each.
	local overlap = max(reach - dist, 0) * 0.5 + 0.001
	a.pos = pa + normal * overlap
	b.pos = pb - normal * overlap
	if closing <= 0 then
		return false
	end

	local impulse = normal * (closing * (1 + PhysicsConfig.BALL_RESTITUTION) * 0.5)
	a.vel += impulse
	b.vel -= impulse
	for _, ball in { a, b } do
		if ball.state == REST then
			ball.lastRest = ball.pos
			ball.airTicks = 0
		end
		ball.state = MOVING
		ball.ready = false
		ball.still = 0
		ball.shotTicks = 0
	end
	emit(events, "BallHit", tick, pb + normal * b.radius, normal, closing, 1)
	return true
end

return BallSim
