--!strict
--[[
	Every number that decides how the ball feels.

	Units are studs and seconds. The simulation runs at a fixed TICK_RATE on the server and on
	every client, so changing anything here changes both sides together.
	After changing values run the solver again (see docs/COURSES.md): it re-checks that every
	hole can still be finished.
]]

local PhysicsConfig = {
	TICK_RATE = 120,
	DT = 1 / 120,

	-- Ball -----------------------------------------------------------------
	BALL_RADIUS = 0.5,
	GRAVITY = 95,
	-- Launch speed for power p (0..1) is MIN + (MAX - MIN) * p ^ CURVE.
	-- The curve gives fine control for short putts and still lets full power fly.
	SHOT_MIN_SPEED = 2.5,
	SHOT_MAX_SPEED = 105,
	SHOT_CURVE = 1.4,
	-- Nothing (boosters, launch pads, bumpers) may push the ball faster than this.
	SPEED_LIMIT = 170,

	-- Collision ------------------------------------------------------------
	-- Longest distance the ball may travel in one sub-step. Must stay well below the radius:
	-- this is what prevents tunnelling through walls.
	MAX_SUBSTEP_TRAVEL = 0.2,
	MAX_SUBSTEPS = 16,
	CONTACT_ITERATIONS = 5,
	-- A surface whose normal points up at least this much counts as ground.
	GROUND_NORMAL_Y = 0.5,
	-- Impacts slower than this do not bounce.
	GROUND_BOUNCE_MIN = 5,
	WALL_BOUNCE_MIN = 0.6,
	-- Hitting a surface at a shallow angle follows it instead of bouncing (tan of the angle).
	GRAZE_RATIO = 0.21,
	-- Rolling from one floor onto a steeper one within this many ticks counts as a smooth ramp.
	RAMP_GRACE_TICKS = 6,
	RAMP_MAX_RATIO = 0.85,

	-- Coming to rest -------------------------------------------------------
	REST_SPEED = 0.45,
	REST_TICKS = 14,
	-- A shot that is still going after this long is stopped where it is.
	MAX_SHOT_TICKS = 120 * 22,

	-- Cup ------------------------------------------------------------------
	CUP_RADIUS = 1.15,
	CUP_DEPTH = 1.6,
	-- The cup brings its own flat ring of floor, so the visible floor may have a gap there.
	CUP_PLATE_RADIUS = 2.3,
	-- Extra gravity while the ball is over the hole: a firm putt still drops.
	CUP_GRAVITY = 2.4,
	-- Ball centre this far below the lip means the ball is in.
	CUP_SINK_DEPTH = 0.25,
	-- A slow ball that is about to miss is nudged towards the cup.
	CUP_ASSIST_RADIUS = 1.9,
	CUP_ASSIST_SPEED = 13,
	CUP_ASSIST_ACCEL = 16,

	-- Hazards and gadgets ---------------------------------------------------
	HAZARD_TICKS = 84,
	CANNON_HOLD_TICKS = 78,
	PORTAL_MIN_SPEED = 14,

	-- Ball against ball ------------------------------------------------------
	BALL_RESTITUTION = 0.92,

	-- Party extras -----------------------------------------------------------
	BUBBLE_SPEED = 34,
	BUBBLE_TICKS = 40,
	CUP_PULL_ACCEL = 34,
}

export type PhysicsConfig = typeof(PhysicsConfig)

return PhysicsConfig
