-- Multiplayer tests: one server and several clients with a bad network between them.
-- Run from the project root: rosim tests/netcode.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local Modules = load("sim/lib/modules.luau")
local T = load("sim/lib/testkit.luau")
local shared = Modules.mount("src/shared", "Shared")
local Vector3 = Modules.Vector3
local TestHole = load("sim/lib/testhole.luau")(shared, Vector3)

local World = shared("Physics/World")
local BallSim = shared("Physics/BallSim")
local HoleSim = shared("Netcode/HoleSim")
local Codec = shared("Netcode/Codec")
local SimServer = shared("Netcode/SimServer")
local SimClient = shared("Netcode/SimClient")

local test, check, near, equal = T.test, T.check, T.near, T.equal
local v3 = Vector3.new
local solid = TestHole.solid

-- A walled yard with a spinner, a bumper, a conveyor, a pond, a raft and a cup in the middle of nowhere.
local function yard()
	return TestHole.hole({
		tee = v3(0, 0, 20),
		cup = v3(0, 0, -20),
		colliders = {
			solid({ pos = v3(0, -1, 0), size = v3(60, 2, 60) }),
			solid({ pos = v3(0, 1, 30.5), size = v3(62, 4, 1), surface = "Wall" }),
			solid({ pos = v3(0, 1, -30.5), size = v3(62, 4, 1), surface = "Wall" }),
			solid({ pos = v3(30.5, 1, 0), size = v3(1, 4, 62), surface = "Wall" }),
			solid({ pos = v3(-30.5, 1, 0), size = v3(1, 4, 62), surface = "Wall" }),
			solid({ pos = v3(12, 0.8, -8), size = v3(1.6, 3, 3), surface = "Bumper", shape = "Cylinder" }),
			solid({ pos = v3(-14, 0.05, 6), size = v3(4, 0.1, 8), surface = "Conveyor", power = 8 }),
			solid({ pos = v3(0, 0.8, 0), size = v3(9, 1, 0.8), surface = "Wood", mover = 1 }),
		},
		movers = {
			{ kind = "Spin", pivot = v3(0, 0.8, 0), axis = v3(0, 1, 0), period = 3.5 },
		},
		zones = {
			{
				kind = "Water",
				pos = v3(20, 0.2, 16),
				right = v3(1, 0, 0),
				up = v3(0, 1, 0),
				half = v3(5, 0.4, 5),
				power = 1,
			},
		},
	})
end

local TEE = v3(0, 0.51, 20)

-- One game: a server, clients and the network between them.
local function newGame(options)
	local random = Random and Random.new(options.seed or 1)
	local state = options.seed or 1
	local function rand(low, high)
		state = (state * 48271) % 2147483647
		return low + (high - low) * (state / 2147483647)
	end
	local _ = random

	local game = {
		now = 0,
		bytes = 0,
		biggest = 0,
		server = SimServer.new(World.new(yard()), 7, options.collisions == true),
		clients = {},
		queue = {},
		rand = rand,
		hits = {},
		sunk = {},
	}

	local lastArrival = {}
	local function post(channel, reliable, link, deliver)
		if not reliable and rand(0, 1) < link.loss then
			return
		end
		local at = game.now + link.delay + rand(0, link.jitter)
		if reliable then
			-- Lost reliable packets are sent again, which costs time; the order is kept.
			if rand(0, 1) < link.loss then
				at += link.delay * 2 + 0.05
			end
			at = math.max(at, lastArrival[channel] or 0)
			lastArrival[channel] = at
		end
		table.insert(game.queue, { at = at, order = #game.queue, deliver = deliver })
	end

	function game.addClient(id, link)
		SimServer.join(game.server, id, TEE)
		local client = SimClient.new(World.new(yard()), 7, id, options.collisions == true)
		if options.drift then
			-- Another processor rounds differently.
			client.sim.world.gravity *= 1 + options.drift
		end
		local seat = {
			id = id,
			client = client,
			link = link,
			nextShot = 1,
			events = {},
			jumps = 0,
			worst = 0,
			last = {},
		}
		game.clients[id] = seat
		post(`down{id}`, true, link, function()
			SimClient.receive(client, SimServer.sync(game.server))
		end)
	end

	function game.shoot(seat, direction, power)
		local data = SimClient.shoot(seat.client, direction, power)
		if data then
			equal(buffer.len(data), 11, "size of a shot")
			post(`up{seat.id}`, true, seat.link, function()
				local message = Codec.decode(data)
				if SimServer.shoot(game.server, seat.id, message) == "Hit" then
					game.hits[seat.id] = (game.hits[seat.id] or 0) + 1
				end
			end)
		end
		return data ~= nil
	end

	-- One frame of 1/60 s. `players` decides what the clients do.
	function game.frame(players)
		game.now += 1 / 60
		table.sort(game.queue, function(a, b)
			return if a.at ~= b.at then a.at < b.at else a.order < b.order
		end)
		while game.queue[1] and game.queue[1].at <= game.now do
			table.remove(game.queue, 1).deliver()
		end

		local changes, hits = SimServer.step(game.server, math.floor(game.now * 120))
		for _, id in hits do
			game.hits[id] = (game.hits[id] or 0) + 1
		end
		for _, change in changes do
			if change.state == BallSim.SUNK then
				game.sunk[change.id] = (game.sunk[change.id] or 0) + 1
			end
		end
		for _, message in SimServer.flush(game.server) do
			game.bytes += buffer.len(message.data)
			if not message.reliable then
				game.biggest = math.max(game.biggest, buffer.len(message.data))
			end
			for id, seat in game.clients do
				if message.to == nil or message.to == id then
					post(`down{id}`, message.reliable, seat.link, function()
						SimClient.receive(seat.client, message.data)
					end)
				end
			end
		end

		for id, seat in game.clients do
			local client = seat.client
			if not SimClient.update(client, (game.now + seat.link.skew) * 120, 1 / 60) then
				SimClient.receive(client, SimServer.sync(game.server))
			end
			for ballId, t in client.tracks do
				local teleported = false
				SimClient.drain(client, ballId, function(event)
					local list = seat.events
					local key = `{ballId}:{event.kind}`
					list[key] = (list[key] or 0) + 1
					teleported = teleported or event.kind == "Respawn"
				end)
				local last = seat.last[ballId]
				if last and not teleported and t.ball and t.ball.state <= BallSim.MOVING then
					local step = vector.magnitude(t.pos - last)
					seat.worst = math.max(seat.worst, step)
					if step > 3 then
						seat.jumps += 1
					end
				end
				seat.last[ballId] = t.pos
			end
			if players then
				players(seat, client)
			end
		end
	end

	return game
end

local GOOD = { delay = 0.02, jitter = 0.01, loss = 0, skew = 0 }
local TYPICAL = { delay = 0.055, jitter = 0.03, loss = 0.02, skew = 0.008 }
local BAD = { delay = 0.16, jitter = 0.09, loss = 0.08, skew = -0.03 }

-- Hits the ball in a random direction now and then.
local function wild(game, untilTime)
	return function(seat, client)
		if game.now < untilTime and game.now > seat.nextShot and SimClient.canShoot(client) then
			local angle = game.rand(0, 2 * math.pi)
			local shot = game.shoot(seat, v3(math.cos(angle), 0, math.sin(angle)), game.rand(0.1, 1) ^ 1.5)
			check(shot, "canShoot was true")
			seat.shots = (seat.shots or 0) + 1
			seat.nextShot = game.now + game.rand(0.2, 1.5)
		end
	end
end

local function compare(game, tolerance)
	for id, seat in game.clients do
		for ballId, serverSeat in game.server.seats do
			local truth = serverSeat.entry.ball
			local entry = seat.client.sim.entries[ballId]
			check(entry, `client {id} does not know ball {ballId}`)
			equal(entry.ball.state, truth.state, `client {id}, ball {ballId}, state`)
			if truth.state == BallSim.REST then
				near(vector.magnitude(entry.ball.pos - truth.pos), 0, tolerance, `client {id}, ball {ballId}`)
				near(
					vector.magnitude(seat.client.tracks[ballId].pos - truth.pos),
					0,
					tolerance + 0.01,
					"shown"
				)
			end
			equal(HoleSim.seqAt(entry, seat.client.sim.clock), serverSeat.seq, "operations seen")
		end
	end
end

test("messages survive the trip and garbage is refused", function()
	local op = HoleSim.op("Shot", 70000, {
		seq = 300,
		nonce = 9,
		yaw = 40000,
		power = 65535,
		pos = v3(1.5, -2.25, 1000.125),
		stance = 5,
	})
	local message = Codec.decode(Codec.op(259, 12, op))
	equal(message.serial, 3, "serial")
	equal(message.id, 12, "id")
	for key, value in op do
		equal(message.op[key], value, key)
	end
	op = HoleSim.op("Set", 5, { seq = 1, field = "wobble", value = 60 })
	message = Codec.decode(Codec.op(1, 2, op))
	equal(message.op.field, "wobble", "field")
	equal(message.op.value, 60, "value")

	local ball = BallSim.newBall(v3(1, 2, 3))
	ball.riding, ball.shotTicks, ball.cupPull, ball.lastRest = true, 2000, 14, v3(7, 8, 9)
	message = Codec.decode(Codec.sync(1, 99, { { id = 4, seq = 2, ball = ball } }, true))
	equal(message.complete, true, "complete")
	for key, value in message.reports[1].state do
		equal(value, ball[key], key)
	end
	for key in ball do
		check(message.reports[1].state[key] ~= nil or key == "prevPos", `a full state misses {key}`)
	end

	local whole = Codec.sync(1, 99, { { id = 4, seq = 2, ball = ball } }, true)
	for length = 0, buffer.len(whole) - 1 do
		local cut = buffer.create(length)
		buffer.copy(cut, 0, whole, 0, length)
		equal(Codec.decode(cut), nil, `{length} bytes`)
	end
	equal(Codec.decode("hello"), nil, "text")
	equal(Codec.decode(nil), nil, "nothing")
	local state = 77
	for _ = 1, 3000 do
		local junk = buffer.create(state % 90)
		for i = 0, buffer.len(junk) - 1 do
			state = (state * 48271) % 2147483647
			buffer.writeu8(junk, i, state % (if i == 0 then 10 else 256))
		end
		state = (state * 48271) % 2147483647
		Codec.decode(junk)
	end
end)

test("an operation that arrives late gives the same result as one in time", function()
	for seed = 1, 12 do
		local early = HoleSim.new(World.new(yard()), true)
		local late = HoleSim.new(World.new(yard()), true)
		for _, sim in { early, late } do
			for id = 1, 4 do
				HoleSim.add(sim, id, v3(id * 4 - 10, 0.5, 8 + id))
			end
		end
		local a = HoleSim.op("Shot", 40, { yaw = seed * 5000, power = 40000, pos = v3(-6, 0.5, 9), seq = 1 })
		local b = HoleSim.op("Shot", 55, { yaw = seed * 9000, power = 30000, pos = v3(-2, 0.5, 10), seq = 1 })
		HoleSim.push(early, 1, a)
		HoleSim.push(early, 2, b)
		HoleSim.advance(early, 700)
		HoleSim.advance(late, 90)
		HoleSim.push(late, 2, b)
		HoleSim.advance(late, 130)
		HoleSim.push(late, 1, a)
		HoleSim.advance(late, 700)
		for id = 1, 4 do
			local x, y = early.entries[id].ball, late.entries[id].ball
			equal(y.pos, x.pos, `seed {seed}, ball {id}, place`)
			equal(y.state, x.state, `seed {seed}, ball {id}, state`)
		end
	end
end)

test("everybody sees the same: 6 players, good to bad connections, no collisions", function()
	local game = newGame({ seed = 11 })
	for id, link in { GOOD, TYPICAL, TYPICAL, BAD, GOOD, BAD } do
		game.addClient(id, link)
	end
	local play = wild(game, 40)
	for _ = 1, 60 * 55 do
		game.frame(play)
	end
	compare(game, 0.001)
	local shots = 0
	for id, seat in game.clients do
		equal(game.hits[id] or 0, seat.shots or 0, `hits of player {id}`)
		shots += seat.shots or 0
		equal(seat.client.corrections, 0, `corrections of the own ball for player {id}`)
		equal(seat.jumps, 0, `jumps on the screen of player {id} (worst step {seat.worst})`)
	end
	print(
		`        {shots} shots, {game.bytes // 55} bytes/s per client, biggest snapshot {game.biggest} bytes`
	)
	check(shots > 60, "enough shots to mean something")
end)

test("everybody sees the same: collisions on, and processors that round differently", function()
	for _, case in
		{
			{ seed = 5, collisions = true },
			{ seed = 6, collisions = true, drift = 2e-6 },
			{ seed = 8, drift = 2e-5 },
		}
	do
		local game = newGame(case)
		for id, link in { GOOD, TYPICAL, TYPICAL, BAD, GOOD, TYPICAL } do
			game.addClient(id, link)
		end
		local play = wild(game, 40)
		for _ = 1, 60 * 55 do
			game.frame(play)
		end
		compare(game, 0.004)
		local corrections, shots, jumps, worst = 0, 0, 0, 0
		for _, seat in game.clients do
			corrections += seat.client.corrections
			shots += seat.shots or 0
			jumps += seat.jumps
			worst = math.max(worst, seat.worst)
		end
		print(
			`        collisions {case.collisions == true}, drift {case.drift or 0}: {shots} shots, `
				.. `{corrections} corrections of the own ball, {jumps} jumps, worst step {math.floor(
					worst * 100
				) / 100}`
		)
		check(jumps <= 3, "the picture jumps")
	end
end)

test("somebody joins late, somebody leaves, a phone sleeps for a while", function()
	local game = newGame({ seed = 21, collisions = true })
	game.addClient(1, GOOD)
	game.addClient(2, TYPICAL)
	local play = wild(game, 30)
	for _ = 1, 60 * 8 do
		game.frame(play)
	end
	game.addClient(3, TYPICAL)
	for _ = 1, 60 * 4 do
		game.frame(play)
	end
	SimServer.leave(game.server, 2)
	game.clients[2] = nil
	local sleeper = game.clients[1]
	game.clients[1] = nil
	for _ = 1, 60 * 10 do
		game.frame(play)
	end
	game.clients[1] = sleeper
	for _ = 1, 60 * 25 do
		game.frame(play)
	end
	compare(game, 0.004)
	equal(game.clients[3].client.sim.entries[2], nil, "the ball of the player who left")
end)

test("cheating and confusion: shots that must not count", function()
	local game = newGame({ seed = 3 })
	game.addClient(1, GOOD)
	for _ = 1, 60 do
		game.frame()
	end
	local server, seat = game.server, game.clients[1]
	local function send(tick, serial)
		local message = Codec.decode(Codec.shot(serial or 7, 50, tick, 0, 20000))
		return SimServer.shoot(server, 1, message)
	end
	equal(send(server.sim.clock, 6), "No", "a shot for another hole")
	equal(send(server.sim.clock - 40), "Hit", "a shot from a slow connection")
	equal(send(server.sim.clock), "No", "a second shot while the ball moves")
	equal(send(server.sim.clock - 90), "No", "a shot before the previous one")
	equal(send(server.sim.clock + 5), "Wait", "a clock that runs ahead")
	equal(send(server.sim.clock + 5), "No", "only one shot may wait")
	equal(SimServer.shoot(server, 9, Codec.decode(Codec.shot(7, 1, 0, 0, 0))), "No", "nobody's ball")
	for _ = 1, 60 * 6 do
		game.frame()
	end
	compare(game, 0.001)

	-- The client believes it may shoot, the server knows better: the ball goes back.
	check(SimClient.canShoot(seat.client), "ball lies still")
	SimServer.act(server, 1, HoleSim.op("Hop", server.sim.clock, { power = 60 }))
	check(game.shoot(seat, v3(0, 0, -1), 0.9), "shoots before the news arrives")
	for _ = 1, 60 * 6 do
		game.frame()
	end
	compare(game, 0.001)
end)

test("a shot counts although a party item touches the ball in the same moment", function()
	local game = newGame({ seed = 6 })
	game.addClient(1, GOOD)
	for _ = 1, 60 do
		game.frame()
	end
	local server, client = game.server, game.clients[1].client
	local shot = Codec.decode(SimClient.shoot(client, v3(0, 0, -1), 0.4))
	check(not SimClient.canShoot(client), "one shot at a time")
	shot.clock = server.sim.clock
	SimServer.act(server, 1, HoleSim.op("Set", server.sim.clock, { field = "wobble", value = 5 }))
	equal(SimServer.shoot(server, 1, shot), "Wait", "decided after the next tick")
	SimServer.step(server, server.sim.clock)
	equal(game.hits[1], nil, "no time has passed yet")
	for _ = 1, 60 * 6 do
		game.frame()
	end
	equal(game.hits[1], 1, "strokes")
	compare(game, 0.001)
end)

test("after a refused shot the ball can be hit again", function()
	local game = newGame({ seed = 7 })
	game.addClient(1, TYPICAL)
	for _ = 1, 60 do
		game.frame()
	end
	local server, seat = game.server, game.clients[1]
	local shot = Codec.decode(SimClient.shoot(seat.client, v3(1, 0, 0), 0.5))
	for _ = 1, 20 do
		game.frame()
	end
	SimServer.reject(server, 1, shot.nonce)
	for _ = 1, 60 do
		game.frame()
	end
	near(vector.magnitude(seat.client.tracks[1].pos - TEE), 0, 0.02, "back where it was")
	check(game.shoot(seat, v3(0, 0, -1), 0.4), "it can be hit again")
	for _ = 1, 60 * 6 do
		game.frame()
	end
	equal(game.hits[1], 1, "strokes")
	compare(game, 0.001)
end)

test("bots, party extras and the reset button reach everybody", function()
	local game = newGame({ seed = 4, collisions = true })
	game.addClient(1, TYPICAL)
	game.addClient(2, BAD)
	SimServer.join(game.server, 100, TEE)
	local play = wild(game, 25)
	for frame = 1, 60 * 45 do
		local server = game.server
		local clock = server.sim.clock
		if frame % 200 == 0 and frame < 60 * 25 then
			local entry = server.sim.entries[100]
			if entry.ball.ready then
				SimServer.act(
					server,
					100,
					HoleSim.op("Shot", clock, {
						yaw = frame * 37 % 65536,
						power = 30000,
						pos = entry.ball.pos,
						stance = entry.ball.state,
					})
				)
			end
		end
		if frame == 300 then
			SimServer.act(server, 1, HoleSim.op("Set", clock, { field = "wobble", value = 40 }))
			SimServer.act(server, 2, HoleSim.op("Set", clock, { field = "radius", value = 0.8 }))
			SimServer.act(server, 2, HoleSim.op("Set", clock, { field = "bubble", value = 1 }))
		elseif frame == 420 then
			SimServer.act(server, 2, HoleSim.op("Freeze", clock))
			SimServer.act(server, 1, HoleSim.op("Hop", clock, { power = 40 }))
		elseif frame == 700 then
			SimServer.act(server, 1, HoleSim.op("Push", clock, { power = 30, yaw = 1234 }))
			SimServer.act(server, 2, HoleSim.op("Set", clock, { field = "radius", value = 0.5 }))
		elseif frame == 900 then
			SimServer.place(server, 1, server.sim.entries[1].ball.lastRest)
		end
		game.frame(play)
	end
	compare(game, 0.004)
	near(game.clients[1].client.sim.entries[2].ball.radius, 0.5, 1e-6, "radius is back")
	near(game.clients[2].client.sim.entries[1].ball.wobble, 40, 1e-6, "wobble arrived")
end)

test("speed: 12 balls, collisions, a rewind every tenth of a second", function()
	local sim = HoleSim.new(World.new(yard()), true)
	for id = 1, 12 do
		HoleSim.add(sim, id, v3(id * 4 - 26, 0.5, 8 + id))
	end
	local start = os.clock()
	local ticks, rewinds = 120 * 20, 0
	for clock = 12, ticks, 12 do
		HoleSim.advance(sim, clock)
		for id = 1, 12 do
			local ball = sim.entries[id].ball
			if ball.ready then
				rewinds += 1
				HoleSim.push(
					sim,
					id,
					HoleSim.op(
						"Shot",
						clock - 10,
						{ yaw = clock * id * 77 % 65536, power = 30000, pos = ball.pos, seq = clock }
					)
				)
				break
			end
		end
	end
	local ms = (os.clock() - start) * 1000
	print(`        {math.floor(ms / 20 * 10) / 10} ms per second of play, {rewinds} rewinds`)
	check(ms / 20 < 120, "too slow for a server")
end)

T.finish()
