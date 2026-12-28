-- Physics tests. Run from the project root: rosim tests/physics.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local Modules = load("sim/lib/modules.luau")
local T = load("sim/lib/testkit.luau")
local shared = Modules.mount("src/shared", "Shared")
local Vector3 = Modules.Vector3

local HoleData = shared("Physics/HoleData")
local World = shared("Physics/World")
local BallSim = shared("Physics/BallSim")
local Surfaces = shared("Physics/Surfaces")
local Config = shared("Physics/PhysicsConfig")

local test, check, near, equal = T.test, T.check, T.near, T.equal
local v3 = Vector3.new
local RATE = Config.TICK_RATE

-- ------------------------------------------------------------ helpers

local function solid(props)
	local pitch, yaw = props.pitch or 0, props.yaw or 0
	-- yaw around Y, then pitch around the local X axis
	local cy, sy = math.cos(yaw), math.sin(yaw)
	local right = v3(cy, 0, -sy)
	local back = v3(sy, 0, cy)
	local cp, sp = math.cos(pitch), math.sin(pitch)
	local up = v3(0, 1, 0) * cp + back * sp
	return {
		shape = props.shape or HoleData.SHAPE_BOX,
		surface = Surfaces.idOf(props.surface or "Turf"),
		mover = props.mover or 0,
		pos = props.pos,
		right = right,
		up = up,
		half = props.size * 0.5,
		power = props.power or 1,
	}
end

local function hole(props)
	return HoleData.decode(HoleData.encode({
		par = 3,
		gravity = 1,
		tee = v3(0, 0, 0),
		teeLook = v3(0, 0, -1),
		cupPos = props.cup or v3(400, 0, 400),
		cupUp = v3(0, 1, 0),
		cupRadius = Config.CUP_RADIUS,
		killY = -20,
		boundsMin = v3(-450, -50, -450),
		boundsMax = v3(450, 200, 450),
		colliders = props.colliders,
		movers = props.movers or {},
		zones = props.zones or {},
	}))
end

local function floor(surface)
	return solid({ pos = v3(0, -1, 0), size = v3(400, 2, 400), surface = surface })
end

local function run(world, ball, ticks, events, startTick, each)
	for tick = startTick or 0, (startTick or 0) + ticks - 1 do
		BallSim.step(world, ball, tick, events)
		if each and each(tick, ball) == false then
			return tick
		end
	end
	return (startTick or 0) + ticks
end

local function count(events, kind)
	local n = 0
	for _, e in events do
		if e.kind == kind then
			n += 1
		end
	end
	return n
end

local START = v3(0, Config.BALL_RADIUS, 0)

-- ------------------------------------------------------------ tests

print("physics")

test("a ball left alone on flat ground stays put", function()
	local world = World.new(hole({ colliders = { floor() } }))
	local ball = BallSim.newBall(START)
	ball.state = BallSim.MOVING
	run(world, ball, RATE)
	equal(ball.state, BallSim.REST, "state")
	check((ball.pos - START).Magnitude < 1e-3, `moved to {ball.pos}`)
end)

test("rolling distance follows the friction formula", function()
	local world = World.new(hole({ colliders = { floor() } }))
	for _, power in { 0.1, 0.25, 0.5, 0.75, 1 } do
		local ball = BallSim.newBall(START)
		BallSim.strike(ball, v3(1, 0, 0), power)
		run(world, ball, RATE * 12)
		local v = BallSim.launchSpeed(power)
		local a, k = Surfaces.byName.Turf.roll, Surfaces.byName.Turf.drag
		local expected = v / k - (a / (k * k)) * math.log(1 + k * v / a)
		equal(ball.state, BallSim.REST, `state at {power}`)
		near(ball.pos.X, expected, expected * 0.01 + 0.1, `distance at power {power}`)
		near(ball.pos.Y, 0.5, 1e-3, "height")
		near(ball.pos.Z, 0, 1e-3, "drift")
	end
end)

test("a rolling ball never gains speed on level ground", function()
	local world = World.new(hole({ colliders = { floor("Ice") } }))
	for _, power in { 0.05, 0.1, 0.3, 1 } do
		local ball = BallSim.newBall(START)
		BallSim.strike(ball, v3(1, 0, 0.4), power)
		local last = ball.vel.Magnitude
		run(world, ball, RATE * 4, nil, 0, function(_, b)
			if b.pos.X > 190 then
				return false -- about to roll off the edge of the test floor
			end
			local speed = b.vel.Magnitude
			check(speed <= last + 1e-3, `sped up from {last} to {speed}`)
			last = speed
			return nil
		end)
	end
end)

test("seams between level tiles are invisible at every speed", function()
	local tiles = {}
	for x = -30, 30 do
		for z = -2, 2 do
			table.insert(tiles, solid({ pos = v3(x * 4, -0.5, z * 4), size = v3(4, 1, 4) }))
		end
	end
	local world = World.new(hole({ colliders = tiles }))
	for _, power in { 0.15, 0.4, 0.7, 1 } do
		for _, angle in { 0, 0.03, 0.21 } do
			local ball = BallSim.newBall(v3(-110, 0.5, 0.3))
			BallSim.strike(ball, v3(math.cos(angle), 0, math.sin(angle)), power)
			run(world, ball, RATE * 3, nil, 0, function(_, b)
				if math.abs(b.pos.Z) > 9 or b.pos.X > 118 then
					return false
				end
				check(
					math.abs(b.pos.Y - 0.5) < 0.004,
					`bumped to height {b.pos.Y} at x={b.pos.X}, power {power}`
				)
				return nil
			end)
		end
	end
end)

test("nothing tunnels out of a thin-walled box at top speed", function()
	local wall = 0.6
	local world = World.new(hole({
		colliders = {
			floor(),
			solid({ pos = v3(10, 5, 0), size = v3(wall, 10, 21), surface = "Wall" }),
			solid({ pos = v3(-10, 5, 0), size = v3(wall, 10, 21), surface = "Wall" }),
			solid({ pos = v3(0, 5, 10), size = v3(21, 10, wall), surface = "Wall" }),
			solid({ pos = v3(0, 5, -10), size = v3(21, 10, wall), surface = "Wall" }),
			solid({ pos = v3(3, 5, 2), size = v3(wall, 10, 6), surface = "Wall", yaw = 0.7 }),
			solid({
				pos = v3(-4, 2, -3),
				size = v3(4, 4, 4),
				surface = "Bumper",
				shape = HoleData.SHAPE_CYLINDER,
			}),
			solid({ pos = v3(-3, 2, 5), size = v3(3, 4, 5), surface = "Stone", shape = HoleData.SHAPE_WEDGE }),
			solid({ pos = v3(0, 10.3, 0), size = v3(21, wall, 21), surface = "Wall" }),
		},
	}))
	local rng = 12345
	local function random()
		rng = (rng * 1103515245 + 12345) % 2147483648
		return rng / 2147483648
	end
	for _ = 1, 300 do
		local ball = BallSim.newBall(v3(0, 0.5, 0))
		local angle = random() * math.pi * 2
		BallSim.strike(ball, v3(math.cos(angle), 0, math.sin(angle)), 1)
		ball.vel = ball.vel.Unit * Config.SPEED_LIMIT + v3(0, random() * 60, 0)
		run(world, ball, 240, nil, 0, function(_, b)
			check(
				math.abs(b.pos.X) < 9.8 and math.abs(b.pos.Z) < 9.8 and b.pos.Y > 0.3 and b.pos.Y < 10.2,
				`escaped to {b.pos}`
			)
			return nil
		end)
	end
end)

test("walls give back most of the speed and mirror the angle", function()
	local world = World.new(hole({
		colliders = { floor("Ice"), solid({ pos = v3(20, 1, 0), size = v3(1, 2, 80), surface = "Wall" }) },
	}))
	local ball = BallSim.newBall(START)
	BallSim.strike(ball, v3(1, 0, 1), 0.6)
	local events = {}
	local before
	run(world, ball, RATE * 2, events, 0, function(_, b)
		if #events == 0 then
			before = b.vel
		end
		return if #events > 0 then false else nil
	end)
	equal(count(events, "Bounce"), 1, "bounces")
	check(ball.vel.X < 0, "should come back")
	near(-ball.vel.X / before.X, Surfaces.byName.Wall.bounce, 0.03, "restitution")
	near(ball.vel.Z / before.Z, 1, 0.02, "sideways speed kept")
end)

test("gentle slopes hold the ball, steep ones let it roll", function()
	for _, case in { { 0.05, true }, { 0.16, false } } do
		local pitch, holds = case[1], case[2]
		local world = World.new(
			hole({ colliders = { solid({ pos = v3(0, 0, 0), size = v3(20, 1, 300), pitch = pitch }) } })
		)
		local up = v3(0, math.cos(pitch), math.sin(pitch))
		local start = up * (0.5 + 0.5)
		local ball = BallSim.newBall(start)
		ball.state = BallSim.MOVING
		run(world, ball, RATE)
		local moved = (ball.pos - start).Magnitude
		if holds then
			check(moved < 0.02, `rolled {moved} on a gentle slope`)
			equal(ball.state, BallSim.REST, "state")
		else
			check(moved > 2, `stuck on a steep slope, moved {moved}`)
		end
	end
end)

test("a ramp is climbed smoothly and does not make the ball hop", function()
	local pitch = math.rad(20)
	local len = 20
	local colliders = {
		solid({ pos = v3(0, -1, 40), size = v3(20, 2, 80) }),
		-- wedge: front (-z) is the low edge, so turn it to rise towards -z
		{
			shape = HoleData.SHAPE_WEDGE,
			surface = 1,
			mover = 0,
			pos = v3(0, math.tan(pitch) * len / 2, -len / 2),
			right = v3(-1, 0, 0),
			up = v3(0, 1, 0),
			half = v3(10, math.tan(pitch) * len / 2, len / 2),
			power = 1,
		},
	}
	local world = World.new(hole({ colliders = colliders }))
	local ball = BallSim.newBall(v3(0, 0.5, 10))
	BallSim.strike(ball, v3(0, 0, -1), 0.7)
	local events = {}
	local speedAtFoot
	run(world, ball, RATE, events, 0, function(_, b)
		if b.pos.Z > 0.4 then
			speedAtFoot = b.vel.Magnitude
		elseif b.pos.Z < -1 and b.pos.Z > -18 then
			local surface = math.tan(pitch) * -b.pos.Z + 0.5 / math.cos(pitch)
			check(math.abs(b.pos.Y - surface) < 0.05, `left the ramp: {b.pos.Y} vs {surface}`)
			if b.pos.Z > -2 then
				check(
					b.vel.Magnitude > speedAtFoot * 0.9,
					`lost too much speed: {b.vel.Magnitude} of {speedAtFoot}`
				)
			end
		end
		return if b.pos.Z < -19 then false else nil
	end)
	check(ball.pos.Z < -18, `never got up: {ball.pos}`)
	equal(count(events, "Land"), 0, "hops")
end)

test("sand stops the ball much sooner than turf, ice much later", function()
	local distance = {}
	for _, name in { "Sand", "Turf", "Ice" } do
		local world = World.new(hole({ colliders = { floor(name) } }))
		local ball = BallSim.newBall(START)
		BallSim.strike(ball, v3(1, 0, 0), 0.35)
		run(world, ball, RATE * 6)
		distance[name] = ball.pos.X
	end
	check(distance.Sand < distance.Turf * 0.35, `sand {distance.Sand}, turf {distance.Turf}`)
	check(distance.Ice > distance.Turf * 3, `ice {distance.Ice}, turf {distance.Turf}`)
end)

test("the cup takes putts up to a firm pace and rejects blasts", function()
	local world = World.new(hole({ colliders = { floor() }, cup = v3(12, 0, 0) }))
	local function putt(speed, offset)
		local ball = BallSim.newBall(v3(0, 0.5, offset))
		BallSim.strike(ball, v3(1, 0, 0), 0.5)
		ball.vel = v3(speed, 0, 0)
		local events = {}
		run(world, ball, RATE * 8, events)
		return ball.state == BallSim.SUNK, events, ball
	end
	for _, speed in { 17, 20, 25, 30 } do
		check((putt(speed, 0)), `centre putt at launch speed {speed} should drop`)
	end
	for _, speed in { 17, 20 } do
		check((putt(speed, 0.6)), `off-centre putt at {speed} should drop`)
	end
	check(not (putt(100, 0)), "a 100 studs/s blast must not drop")
	check(not (putt(20, 2.6)), "a wide miss must not drop")
	local _, events = putt(100, 0)
	check(count(events, "LipOut") >= 1, "a blast over the hole should report a lip-out")
	-- the exact pace limit matters for how the game feels, so print it
	local limit = 0
	for speed = 10, 100 do
		if putt(speed, 0) then
			limit = speed
		end
	end
	local v = limit
	print(`        fastest centre putt from 12 studs that drops: {v} studs/s at launch`)
end)

test("a ball that dies at the edge of the cup falls in", function()
	local world = World.new(hole({ colliders = { floor() }, cup = v3(12, 0, 0) }))
	local ball = BallSim.newBall(v3(12 + 1.15 + 0.3, 0.5, 0))
	ball.state = BallSim.MOVING
	run(world, ball, RATE * 3)
	equal(ball.state, BallSim.SUNK, "state")
	local still = BallSim.newBall(v3(12 + 1.15 + 1.2, 0.5, 0))
	still.state = BallSim.MOVING
	run(world, still, RATE * 3)
	equal(still.state, BallSim.REST, "a ball further out must stay")
end)

test("a spinning arm knocks a resting ball away", function()
	local world = World.new(hole({
		colliders = {
			floor(),
			solid({ pos = v3(0, 0.75, 0), size = v3(16, 1.5, 1), surface = "Wood", mover = 1 }),
		},
		movers = {
			{
				kind = HoleData.MOVE_SPIN,
				pivot = v3(0, 0.75, 0),
				axis = v3(0, 1, 0),
				period = 4,
				amount = 0,
				phase = 0,
				dwell = 0,
			},
		},
	}))
	local ball = BallSim.newBall(v3(5, 0.5, 5))
	run(world, ball, RATE * 6)
	check((ball.pos - v3(5, 0.5, 5)).Magnitude > 2, `not pushed: {ball.pos}`)
	check(ball.pos.Y > 0.45 and ball.pos.Y < 3, `height {ball.pos.Y}`)
end)

test("a ball rides a sliding platform and may be hit while riding", function()
	local world = World.new(hole({
		colliders = { solid({ pos = v3(0, -0.5, 0), size = v3(8, 1, 8), mover = 1 }) },
		movers = {
			{
				kind = HoleData.MOVE_SLIDE,
				pivot = v3(0, -0.5, 0),
				axis = v3(30, 0, 0),
				period = 12,
				amount = 0,
				phase = 0,
				dwell = 0.2,
			},
		},
	}))
	local ball = BallSim.newBall(START)
	ball.state = BallSim.MOVING
	run(world, ball, RATE * 6)
	near(ball.pos.X, 30, 1.5, "carried to the far end")
	check(ball.ready, "should be ready for a shot")
	run(world, ball, RATE * 6, nil, RATE * 6)
	near(ball.pos.X, 0, 1.5, "carried back")
end)

test("water sends the ball back to where it was hit from", function()
	local world = World.new(hole({
		colliders = { floor() },
		zones = {
			{
				kind = HoleData.ZONE_WATER,
				pos = v3(20, 0, 0),
				right = v3(1, 0, 0),
				up = v3(0, 1, 0),
				half = v3(4, 2, 10),
				power = 1,
				link = 0,
			},
		},
	}))
	local ball = BallSim.newBall(START)
	local events = {}
	BallSim.strike(ball, v3(1, 0, 0), 0.8)
	run(world, ball, RATE * 4, events)
	equal(count(events, "Splash"), 1, "splashes")
	equal(count(events, "Respawn"), 1, "respawns")
	equal(ball.state, BallSim.REST, "state")
	check((ball.pos - START).Magnitude < 0.01, `at {ball.pos}`)
end)

test("portals keep the speed and do not loop", function()
	local z = function(kind, pos, right, link)
		return {
			kind = kind,
			pos = pos,
			right = right,
			up = v3(0, 1, 0),
			half = v3(2, 2, 0.8),
			power = 1,
			link = link,
		}
	end
	local world = World.new(hole({
		colliders = { floor("Ice") },
		zones = {
			z(HoleData.ZONE_PORTAL, v3(0, 1, -10), v3(1, 0, 0), 2),
			z(HoleData.ZONE_PORTAL, v3(50, 1, 0), v3(0, 0, 1), 1), -- front = +x? checked below
		},
	}))
	local front = world.zones[2].front
	local ball = BallSim.newBall(START)
	local events = {}
	BallSim.strike(ball, v3(0, 0, -1), 0.5)
	local entry
	run(world, ball, RATE, events, 0, function(_, b)
		if count(events, "Portal") == 0 then
			entry = b.vel.Magnitude
		end
		return nil
	end)
	equal(count(events, "Portal"), 2, "one trip = two events")
	check((ball.pos - v3(50, 0.5, 0)):Dot(front) > 5, `should leave along the exit, at {ball.pos}`)
	near(ball.vel.Magnitude, entry, entry * 0.2, "speed")
end)

test("a cannon holds the ball, then fires it", function()
	local world = World.new(hole({
		colliders = { floor() },
		zones = {
			{
				kind = HoleData.ZONE_CANNON,
				pos = v3(0, 1, -10),
				right = v3(1, 0, 0),
				up = v3(0, 1, 0),
				half = v3(2, 2, 1),
				power = 1,
				link = 2,
			},
			{
				kind = HoleData.ZONE_PORTAL_EXIT,
				pos = v3(0, 3, -12),
				right = v3(1, 0, 0),
				up = v3(0, 0.707107, 0.707107),
				half = v3(1, 1, 1),
				power = 80,
				link = 0,
			},
		},
	}))
	local ball = BallSim.newBall(START)
	local events = {}
	BallSim.strike(ball, v3(0, 0, -1), 0.5)
	local top = 0
	run(world, ball, RATE * 6, events, 0, function(_, b)
		top = math.max(top, b.pos.Y)
		return nil
	end)
	equal(count(events, "CannonLoad"), 1, "loads")
	equal(count(events, "CannonFire"), 1, "shots")
	check(top > 10, `only flew {top} high`)
	check(ball.pos.Z < -40, `only got to {ball.pos}`)
end)

test("boost pads speed the ball up, wind pushes it", function()
	local world = World.new(hole({
		colliders = {
			solid({ pos = v3(0, -1, 0), size = v3(40, 2, 10) }),
			solid({ pos = v3(0, -1, -9), size = v3(40, 2, 8), surface = "Boost" }),
			solid({ pos = v3(0, -1, -113), size = v3(40, 2, 200) }),
		},
	}))
	local ball = BallSim.newBall(START)
	local events = {}
	BallSim.strike(ball, v3(0, 0, -1), 0.4)
	local before = ball.vel.Magnitude
	local top = 0
	run(world, ball, RATE * 2, events, 0, function(_, b)
		top = math.max(top, b.vel.Magnitude)
		return nil
	end)
	check(top > before * 1.3, `boost gave {top} from {before}`)
	equal(count(events, "Boost"), 1, "boost events")

	local windy = World.new(hole({
		colliders = { floor() },
		zones = {
			{
				kind = HoleData.ZONE_WIND,
				pos = v3(0, 1, -15),
				right = v3(0, 0, 1),
				up = v3(0, 1, 0),
				half = v3(10, 3, 10),
				power = 60,
				link = 0,
			},
		},
	}))
	local blown = BallSim.newBall(START)
	BallSim.strike(blown, v3(0, 0, -1), 0.5)
	run(windy, blown, RATE * 5)
	check(blown.pos:Dot(windy.zones[1].front) > 3, `wind did nothing: {blown.pos}`)
end)

test("balls trade speed when they meet, also at full speed", function()
	local world = World.new(hole({ colliders = { floor("Ice") } }))
	for _, power in { 0.2, 1 } do
		local a = BallSim.newBall(START)
		local b = BallSim.newBall(v3(15.3, 0.5, 0.1))
		BallSim.strike(a, v3(1, 0, 0), power)
		local events = {}
		for tick = 0, RATE * 2 do
			BallSim.step(world, a, tick)
			BallSim.step(world, b, tick)
			BallSim.collide(a, b, tick, events)
		end
		equal(count(events, "BallHit"), 1, `hits at power {power}`)
		check(b.vel.X > a.vel.X, "the hit ball should lead")
		check(b.pos.X > a.pos.X + 0.9, `passed through: {a.pos} / {b.pos}`)
	end
end)

test("the same shot gives bit-identical results every time", function()
	local data = hole({
		colliders = {
			floor(),
			solid({ pos = v3(20, 1, 0), size = v3(1, 2, 80), surface = "Wall", yaw = 0.2 }),
			solid({ pos = v3(-20, 1, 0), size = v3(1, 2, 80), surface = "Wall", yaw = 0.1 }),
			solid({ pos = v3(0, 0.75, 6), size = v3(30, 1.5, 1), surface = "Wood", mover = 1 }),
		},
		movers = {
			{
				kind = HoleData.MOVE_SPIN,
				pivot = v3(0, 0.75, 6),
				axis = v3(0, 1, 0),
				period = 3,
				amount = 0,
				phase = 0.3,
				dwell = 0,
			},
		},
	})
	local function play()
		local world = World.new(data)
		local ball = BallSim.newBall(START)
		local trace = {}
		BallSim.strike(ball, v3(0.9, 0, 0.3), 0.9)
		run(world, ball, RATE * 6, nil, 500, function(_, b)
			table.insert(trace, `{b.pos.X},{b.pos.Y},{b.pos.Z}`)
			return nil
		end)
		return table.concat(trace, ";")
	end
	local first = play()
	for _ = 1, 3 do
		check(play() == first, "results differ")
	end
end)

test("encode/decode keeps every field", function()
	local data = hole({
		colliders = {
			floor(),
			solid({
				pos = v3(1, 2, 3),
				size = v3(4, 5, 6),
				surface = "Boost",
				yaw = 1,
				pitch = 0.5,
				power = 2.5,
				mover = 1,
				shape = HoleData.SHAPE_WEDGE,
			}),
		},
		movers = {
			{
				kind = HoleData.MOVE_SLIDE,
				pivot = v3(1, 2, 3),
				axis = v3(0, 5, 0),
				period = -7,
				amount = 0.25,
				phase = 0.5,
				dwell = 0.125,
			},
		},
		zones = {
			{
				kind = HoleData.ZONE_PORTAL,
				pos = v3(9, 8, 7),
				right = v3(1, 0, 0),
				up = v3(0, 1, 0),
				half = v3(1, 2, 3),
				power = 4,
				link = 1,
			},
		},
	})
	equal(host.jsonEncode(HoleData.decode(HoleData.encode(data))), host.jsonEncode(data), "round trip")
end)

test("speed: one ball is cheap enough for a full server", function()
	local colliders = {}
	for x = -10, 10 do
		for z = -10, 10 do
			table.insert(colliders, solid({ pos = v3(x * 6, -0.5, z * 6), size = v3(6, 1, 6) }))
			if (x + z) % 3 == 0 then
				table.insert(
					colliders,
					solid({ pos = v3(x * 6, 1, z * 6), size = v3(4, 2, 0.6), surface = "Wall", yaw = x * 0.4 })
				)
			end
		end
	end
	local world = World.new(hole({ colliders = colliders }))
	local ticks, start = 0, os.clock()
	for i = 1, 40 do
		local ball = BallSim.newBall(v3(0, 0.5, 3))
		BallSim.strike(ball, v3(math.cos(i), 0, math.sin(i)), 1)
		while ball.state == BallSim.MOVING and ticks < 1e6 do
			BallSim.step(world, ball, ticks)
			ticks += 1
		end
	end
	local elapsed = os.clock() - start
	local perTick = elapsed / ticks * 1e6
	print(
		`        {ticks} ticks, {string.format("%.2f", perTick)} us per tick, {math.floor(
			ticks / RATE / elapsed
		)}x real time`
	)
	check(perTick < 60, `{perTick} us per tick is too slow`)
end)

T.finish()
