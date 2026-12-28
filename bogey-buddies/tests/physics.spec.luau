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

local TestHole = load("sim/lib/testhole.luau")(shared, Vector3)
local solid, hole, floor = TestHole.solid, TestHole.hole, TestHole.floor

-- Collects triangles. Corners counter-clockwise seen from the side the ball is on.
local function meshBuilder()
	local mesh = { verts = {}, tris = {}, surfaces = { "Turf", "Wall", "Ice" } }
	local ids = { Turf = 1, Wall = 2, Ice = 3 }
	local function vertex(p)
		table.insert(mesh.verts, p.X)
		table.insert(mesh.verts, p.Y)
		table.insert(mesh.verts, p.Z)
		return #mesh.verts / 3
	end
	function mesh.quad(a, b, c, d, surface)
		local i, j, k, l = vertex(a), vertex(b), vertex(c), vertex(d)
		for _, t in { { i, j, k }, { i, k, l } } do
			for _, index in t do
				table.insert(mesh.tris, index)
			end
			table.insert(mesh.tris, ids[surface or "Turf"])
		end
	end
	-- A sheet of nu x nv quads: at(u, v) with u, v from 0 to 1.
	function mesh.sheet(nu, nv, at, surface)
		for i = 0, nu - 1 do
			for j = 0, nv - 1 do
				mesh.quad(
					at(i / nu, j / nv),
					at(i / nu, (j + 1) / nv),
					at((i + 1) / nu, (j + 1) / nv),
					at((i + 1) / nu, j / nv),
					surface
				)
			end
		end
	end
	return mesh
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
				shape = "Cylinder",
			}),
			solid({ pos = v3(-3, 2, 5), size = v3(3, 4, 5), surface = "Stone", shape = "Wedge" }),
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
			shape = "Wedge",
			surface = "Turf",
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
				kind = "Spin",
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
				kind = "Slide",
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

test("a belt of blocks pushes the ball along and starts over", function()
	local world = World.new(hole({
		colliders = {
			floor(),
			solid({ pos = v3(-4, 0.75, 0), size = v3(1, 1.5, 4), surface = "Wood", mover = 1 }),
		},
		movers = {
			{ kind = "Flow", pivot = v3(-4, 0.75, 0), axis = v3(12, 0, 0), period = 2 },
		},
	}))
	local ball = BallSim.newBall(START)
	run(world, ball, RATE)
	check(ball.pos.X > 3, `was not pushed: {ball.pos}`)
	near(world.movers[1].linear.X, 6, 1e-3, "speed of the block")
	World.pose(world.movers[1], RATE * 2 + 1)
	check(world.movers[1].pivot.X < -3.9, "back at the start")
end)

test("water sends the ball back to where it was hit from", function()
	local world = World.new(hole({
		colliders = { floor() },
		zones = {
			{
				kind = "Water",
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
			z("Portal", v3(0, 1, -10), v3(1, 0, 0), 2),
			z("Portal", v3(50, 1, 0), v3(0, 0, 1), 1), -- front = +x? checked below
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
				kind = "Cannon",
				pos = v3(0, 1, -10),
				right = v3(1, 0, 0),
				up = v3(0, 1, 0),
				half = v3(2, 2, 1),
				power = 1,
				link = 2,
			},
			{
				kind = "PortalExit",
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
				kind = "Wind",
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
				kind = "Spin",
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

test("a typo in a hole document is reported by name", function()
	local ok, message = pcall(hole, {
		colliders = { solid({ pos = v3(0, 0, 0), size = v3(1, 1, 1), surface = "Trf" }) },
	})
	check(not ok and string.find(message, 'unknown surface "Trf"') ~= nil, `got: {message}`)
end)

-- ------------------------------------------------------------ triangle meshes

test("mesh: a triangulated floor is as smooth as one big slab", function()
	local mesh = meshBuilder()
	mesh.sheet(60, 5, function(u, v)
		return v3(-120 + 240 * u, 0, -10 + 20 * v)
	end)
	local world = World.new(hole({ mesh = mesh }))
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

test("mesh: rolling hills are followed without hops and without losing energy", function()
	local function height(x)
		return 1.5 * (1 - math.cos(x * math.pi / 15))
	end
	local mesh = meshBuilder()
	mesh.sheet(150, 2, function(u, v)
		local x = 150 * u
		return v3(x, height(x), -6 + 12 * v)
	end, "Ice")
	local world = World.new(hole({ mesh = mesh }))
	local ball = BallSim.newBall(v3(0.2, 0.5, 0.4))
	BallSim.strike(ball, v3(1, 0, 0), 0.45)
	local events = {}
	local start = ball.vel.Magnitude
	run(world, ball, RATE * 5, events, 0, function(_, b)
		check(b.pos.Y - height(b.pos.X) < 0.75, `took off at {b.pos}`)
		return if b.pos.X > 88 then false else nil
	end)
	check(ball.pos.X > 88, `stuck at {ball.pos}`)
	equal(count(events, "Land") + count(events, "Bounce"), 0, "hops")
	-- back at the bottom of the third valley: only ice friction may be missing
	local lost = 1 - ball.vel.Magnitude / start
	check(lost < 0.45, `lost {lost} of the speed`)
end)

test("mesh: a ball dropped into a bowl ends up at the bottom", function()
	local mesh = meshBuilder()
	mesh.sheet(24, 40, function(u, v)
		local angle, r = 2 * math.pi * v, 14 * u
		return v3(r * math.cos(angle), r * r / 40, r * math.sin(angle))
	end)
	local world = World.new(hole({ mesh = mesh }))
	local ball = BallSim.newBall(v3(9, 9 * 9 / 40 + 0.6, 0))
	ball.vel = v3(0, 0, 16)
	ball.state = BallSim.MOVING
	run(world, ball, RATE * 12)
	equal(ball.state, BallSim.REST, "state")
	check(v3(ball.pos.X, 0, ball.pos.Z).Magnitude < 2.5, `stopped at {ball.pos}`)
end)

test("mesh: a curved rail guides the ball round a bend without bouncing it about", function()
	local mesh = meshBuilder()
	local inner, outer, steps = 8, 18, 24
	local function around(radius, y)
		return function(v)
			local angle = math.pi * v
			return v3(-radius * math.cos(angle), y, -radius * math.sin(angle))
		end
	end
	mesh.sheet(1, steps, function(u, v)
		return around(inner + (outer - inner) * u, 0)(v)
	end, "Ice")
	-- rails: inside faces only, that is all the ball can meet
	mesh.sheet(1, steps, function(u, v)
		return around(outer, 1.4 * u)(v)
	end, "Wall")
	mesh.sheet(1, steps, function(u, v)
		return around(inner, 1.4 * (1 - u))(v)
	end, "Wall")
	local world = World.new(hole({ mesh = mesh }))
	local ball = BallSim.newBall(v3(-outer + 0.65, 0.5, -0.2))
	BallSim.strike(ball, v3(0, 0, -1), 0.6)
	local events = {}
	local start = ball.vel.Magnitude
	run(world, ball, RATE * 3, events, 0, function(_, b)
		local r = v3(b.pos.X, 0, b.pos.Z).Magnitude
		check(r > inner and r < outer and b.pos.Y > 0.4 and b.pos.Y < 1, `left the lane at {b.pos}`)
		return if b.pos.Z > -1.5 and b.pos.X > 0 then false else nil
	end)
	check(ball.pos.X > 10, `did not make it round: {ball.pos}`)
	equal(count(events, "Bounce"), 0, "bounces")
	check(ball.vel.Magnitude > start * 0.8, `only {ball.vel.Magnitude} of {start} left`)
end)

test("mesh: packed lists in hole files are the same floor", function()
	local plain = TestHole.document({ mesh = { verts = {}, tris = {}, surfaces = { "Turf", "Sand" } } })
	plain.physics.verts = { 4, 0, -1.5, 4.25, 0, -1.5, 4.25, -0.001, 3 }
	plain.physics.tris = { 1, 2, 3, 1, 3, 2, 1, 2 }
	local packed = table.clone(plain)
	packed.physics = table.clone(plain.physics)
	packed.physics.verts = "4000 0 -1500 250 0 0 0 -1 4500"
	packed.physics.tris = "1 2 3 1 2 0 -2 1"
	local a, b = HoleData.parse(plain), HoleData.parse(packed)
	equal(#b.vertices, 3)
	for i, vertex in a.vertices do
		equal(b.vertices[i], vertex)
	end
	equal(table.concat(b.triangles, " "), table.concat(a.triangles, " "))
end)

test("mesh: a loop needs a run-up", function()
	local radius, width, steps = 7, 3, 60
	local mesh = meshBuilder()
	mesh.quad(v3(-60, 0, -4), v3(-60, 0, 4), v3(0, 0, 4), v3(0, 0, -4), "Ice")
	mesh.quad(v3(0, 0, -1), v3(0, 0, 9), v3(60, 0, 9), v3(60, 0, -1), "Ice")
	-- The track drifts sideways so the exit passes the entry; low sides keep the ball on it.
	local function track(u, side, lift)
		local angle = 2 * math.pi * u
		local r = radius - lift
		return v3(r * math.sin(angle), radius - r * math.cos(angle), width * side + 5 * u)
	end
	mesh.sheet(steps, 1, function(u, v)
		return track(u, 2 * v - 1, 0)
	end, "Ice")
	mesh.sheet(steps, 1, function(u, v)
		return track(u, 1, 1.2 * v)
	end, "Wall")
	mesh.sheet(steps, 1, function(u, v)
		return track(u, -1, 1.2 * (1 - v))
	end, "Wall")
	local world = World.new(hole({ mesh = mesh }))
	local function through(speed)
		local ball = BallSim.newBall(v3(-20, 0.5, 0))
		BallSim.strike(ball, v3(1, 0, 0), 0.5)
		ball.vel = v3(speed, 0, 0)
		local top, past = 0, false
		run(world, ball, RATE * 3, nil, 0, function(_, b)
			top = math.max(top, b.pos.Y)
			past = past or (top > 2 * radius - 1.5 and b.pos.X > 15)
			return if past then false else nil
		end)
		return past, top
	end
	local ok, top = through(75)
	check(ok, `75 studs/s should make it, reached height {top}`)
	check(not (through(30)), "30 studs/s should fall short")
end)

test("mesh: thin closed boxes hold the ball at top speed, bridges can be passed underneath", function()
	local mesh = meshBuilder()
	local s, h = 10, 8
	mesh.sheet(5, 5, function(u, v)
		return v3(-s + 2 * s * u, 0, -s + 2 * s * v)
	end)
	mesh.sheet(5, 5, function(u, v)
		return v3(s - 2 * s * u, h, -s + 2 * s * v)
	end)
	for side = 0, 3 do
		local cos, sin = math.cos(side * math.pi / 2), math.sin(side * math.pi / 2)
		mesh.sheet(4, 3, function(u, v)
			local x, z = -s + 2 * s * u, -s
			return v3(x * cos - z * sin, h * (1 - v), x * sin + z * cos)
		end, "Wall")
	end
	-- a deck across the middle, solid from above only
	mesh.quad(v3(-s, 3, -2), v3(-s, 3, 2), v3(s, 3, 2), v3(s, 3, -2))
	local world = World.new(hole({ mesh = mesh }))
	local rng = 777
	local function random()
		rng = (rng * 1103515245 + 12345) % 2147483648
		return rng / 2147483648
	end
	for _ = 1, 200 do
		local ball = BallSim.newBall(v3(0, 0.5, 5))
		local angle = random() * math.pi * 2
		BallSim.strike(ball, v3(math.cos(angle), 0, math.sin(angle)), 1)
		ball.vel = ball.vel.Unit * Config.SPEED_LIMIT + v3(0, random() * 60, 0)
		run(world, ball, 240, nil, 0, function(_, b)
			local p = b.pos
			check(
				math.abs(p.X) < s - 0.2 and math.abs(p.Z) < s - 0.2 and p.Y > 0.3 and p.Y < h - 0.3,
				`escaped to {p}`
			)
			return nil
		end)
	end
	local under = BallSim.newBall(v3(0, 0.5, 8))
	BallSim.strike(under, v3(0, 0, -1), 0.4)
	run(world, under, 55, nil, 0, function(_, b)
		check(math.abs(b.pos.Y - 0.5) < 0.01, `caught on the deck above: {b.pos}`)
		return nil
	end)
	check(under.pos.Z < -2, `did not pass under the bridge: {under.pos}`)
end)

test("party extras: bubble, frost, magnet cup, wobble", function()
	local world = World.new(hole({
		colliders = {
			solid({ pos = v3(-4, -0.5, 0), size = v3(20, 1, 60) }),
			solid({ pos = v3(22, -0.5, 0), size = v3(20, 1, 60) }),
		},
		zones = {
			{
				kind = "Water",
				pos = v3(9, -3, 0),
				right = v3(1, 0, 0),
				up = v3(0, 1, 0),
				half = v3(8, 2, 30),
				power = 1,
			},
		},
	}))
	local ball = BallSim.newBall(START)
	ball.bubble = 1
	BallSim.strike(ball, v3(1, 0, 0), 0.2)
	local events = {}
	run(world, ball, 4 * RATE, events)
	equal(count(events, "BubblePop"), 1, "bubble pops")
	equal(ball.bubble, 0, "bubble is used up")

	ball = BallSim.newBall(START)
	BallSim.strike(ball, v3(1, 0, 0), 0.6)
	run(world, ball, 20)
	BallSim.freeze(ball)
	local frozenAt = ball.pos
	run(world, ball, RATE)
	check(ball.state == BallSim.FROZEN and ball.pos == frozenAt and ball.ready, "stays where it froze")
	BallSim.strike(ball, v3(-1, 0, 0), 0.3)
	run(world, ball, 3 * RATE)
	check(ball.pos.X < frozenAt.X - 1, "can be hit out of the ice")

	local flat = World.new(hole({ cup = v3(0, 0, 0), colliders = { floor() } }))
	local function putt(changes)
		local b = BallSim.newBall(v3(-14, 0.5, 5))
		for key, value in changes do
			b[key] = value
		end
		BallSim.strike(b, v3(1, 0, 0), 0.32)
		run(flat, b, 6 * RATE)
		return b
	end
	equal(putt({}).state, BallSim.REST, "misses without help")
	near(putt({}).pos.Z, 5, 0.01, "rolls straight")
	equal(putt({ cupPull = 14 }).state, BallSim.SUNK, "the magnet cup pulls it in")
	check(math.abs(putt({ wobble = 60 }).pos.Z - 5) > 0.5, "a wobbling ball swerves")
end)

test("land around the hole: grass is out of bounds, the pond splashes, the sea has no edge", function()
	-- 10 x 10 columns: a shelf at -2 on the left, a pond bed at -9 on the right
	local top = {}
	for _ = 1, 10 do
		for i = 1, 10 do
			table.insert(top, if i <= 5 then -20 else -90)
		end
	end
	local function drop(x, sea)
		local world = World.new(hole({
			colliders = { solid({ pos = v3(0, -0.5, 0), size = v3(1.5, 1, 1.5) }) },
			terrain = { x0 = -18, z0 = -18, nx = 10, nz = 10, top = top, water = -4, sea = sea },
		}))
		local ball = BallSim.newBall(v3(x, 3, 1))
		ball.vel = v3(0, 1, 0)
		ball.state = BallSim.MOVING
		local events = {}
		run(world, ball, 150, events, 0, function(_, b)
			return if b.state == BallSim.HAZARD then false else nil
		end)
		return ball, events
	end
	local ball, events = drop(-10)
	equal(count(events, "Out"), 1, "out on the grass")
	check(math.abs(ball.pos.Y + 1.7) < 0.4, `stopped at height {ball.pos.Y}`)
	ball, events = drop(12)
	equal(count(events, "Splash"), 1, "splash in the pond")
	check(ball.pos.Y < -4 and ball.pos.Y > -5, `splashed at height {ball.pos.Y}`)
	_, events = drop(60, true)
	equal(count(events, "Splash"), 1, "splash far out at sea")
	_, events = drop(60, false)
	equal(count(events, "Splash") + count(events, "Out"), 1, "nothing there: falls until it is lost")
	equal(count(events, "Splash"), 0, "no sea, no splash")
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
	local mesh = meshBuilder()
	mesh.sheet(40, 40, function(u, v)
		local x, z = -60 + 120 * u, -60 + 120 * v
		return v3(x, 0.3 + 0.3 * math.sin(x / 6) * math.cos(z / 7), z)
	end)
	local world = World.new(hole({ colliders = colliders, mesh = mesh }))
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
