-- The practice ball for everybody who has finished a hole and waits for the others. Run from the project root:
--   tools/test_place.sh && rosim tests/practice.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local Vector3 = Game.Vector3
local test, check, equal = T.test, T.check, T.equal

local FRAME = 1 / 60
local AHEAD = Vector3.new(0, 0, -1)
local SUNK = 4

local function practiceBall(person)
	local hole = person:controller("Holes").practice
	return hole and hole.sim.sim.entries[hole.sim.me].ball
end

local function enum(person)
	return person:act(function(env)
		return env.Enum
	end)
end

-- Everything this player sends that could count for something: shots, aims, wishes. The sign of life is allowed.
local function listen(game, person)
	local heard = {}
	game.server:exec(function(env)
		local remotes = env.game:GetService("ReplicatedStorage").Remotes
		for _, name in { "Shot", "Snapshot", "Action", "Request" } do
			local remote = remotes:FindFirstChild(name)
			if remote and not remote:IsA("RemoteFunction") then
				remote.OnServerEvent:Connect(function(player, what)
					if player.UserId == person.userId and what ~= "Active" and what ~= "Ready" then
						table.insert(heard, `{name} {if type(what) == "string" then what else ""}`)
					end
				end)
			end
		end
	end)
	return heard
end

-- Puts the ball into the cup at once, with one stroke.
local function holeOut(game, person)
	check(
		game:runUntil(function()
			return person:canShoot()
		end, 20),
		`{person.name} cannot play`
	)
	local racer = game:service("Racers").byId(tonumber(person:controller("State").me().Name))
	local Balls = game:service("Balls")
	game.server:exec(function()
		Balls.act(racer, "Place", { pos = Balls.hole.data.cupPos + Vector3.new(0, 0.51, 3) })
	end)
	game:run(0.5)
	check(
		game:runUntil(function()
			return person:canShoot() and person:shoot(AHEAD, 0.12)
		end, 5),
		`{person.name} cannot tap it in`
	)
	check(
		game:runUntil(function()
			return person:mine("Status") == "Holed"
		end, 8),
		`the ball of {person.name} is not in`
	)
end

-- Ana has finished, Ben still plays (and is awake).
local function waiting(options, mode)
	local game = Game.launch()
	if mode then
		game.server:exec(function(env)
			env.require(env.game:GetService("ReplicatedStorage").Shared.Config).FIRST_MODE = mode
		end)
	end
	local ana = game:join("Ana", options)
	local ben = game:join("Ben")
	check(game:reach("Play", 20), "no hole")
	holeOut(game, ana)
	return game, ana, ben
end

local function watchButton(ana)
	return ana.client.player.PlayerGui.Hud.Root.Practice.Watch
end

local function offered(game, ana)
	return game:runUntil(function()
		return ana:controller("Practice").offered
	end, 8) -- a late joiner may read first when they start
end

local function begin(game, ana)
	check(offered(game, ana), "no practice ball is offered")
	ana:act(function()
		ana:controller("Practice").begin()
	end)
	game:run(1)
	check(ana:canShoot(), "the practice ball cannot be hit")
end

-- Straight at the cup, just hard enough on the plain hole these tests play on.
local function putt(ana)
	local way = (ana:hole().data.cupPos - practiceBall(ana).pos) * Vector3.new(1, 0, 1)
	ana:shoot(way.Unit, math.clamp(0.09 + way.Magnitude * 0.012, 0.1, 1))
end

local function pull(game, ana, power)
	local client = ana.client
	client:mouseMove(640, 300)
	client:mouseDown()
	for i = 1, 10 do
		client:mouseMove(640, 300 + (6 + 210 * power) * i / 10)
		game:run(FRAME)
	end
end

-- Whether this client hears a ball rolling now.
local function rolling(ana)
	for _, sound in ana.client.game:GetDescendants() do
		if sound:IsA("Sound") and sound.IsPlaying and sound.Looped and sound.Volume > 0.01 then
			local cue = sound.Name
			if string.find(cue, "roll", 1, true) then
				return true
			end
		end
	end
	return false
end

test("it is offered after the celebration, never starts by itself, and works on every device", function()
	local ways = {
		PC = {
			{ viewport = { 1280, 720 } },
			function(ana)
				ana.client:tap("Play on for fun")
			end,
			function(game, ana)
				pull(game, ana, 0.4)
				ana.client:mouseUp()
			end,
			function(ana)
				ana.client:tap(watchButton(ana))
			end,
		},
		Keyboard = {
			{ viewport = { 1280, 720 } },
			function(ana)
				ana.client:key(enum(ana).KeyCode.Space)
			end,
			function(game, ana)
				ana.client:keyDown(enum(ana).KeyCode.Space)
				game:run(1)
				ana.client:keyUp(enum(ana).KeyCode.Space)
			end,
			function(ana)
				ana.client:key(enum(ana).KeyCode.Q)
			end,
		},
		Phone = {
			{ input = "Touch", viewport = { 844, 390 }, safeArea = { left = 47, right = 47, bottom = 21 } },
			function(ana)
				ana.client:tap("Play on for fun")
			end,
			function(game, ana)
				local x, y = ana:ballAt()
				ana.client:touchStart(1, x, y)
				for i = 1, 10 do
					ana.client:touchMove(1, x, y + 7 * i)
					game:run(FRAME)
				end
				ana.client:touchEnd(1)
			end,
			function(ana)
				ana.client:tap(watchButton(ana))
			end,
		},
		Gamepad = {
			{ input = "Gamepad", viewport = { 1920, 1080 }, tenFoot = true },
			function(ana)
				ana.client:gamepad(enum(ana).KeyCode.ButtonA)
			end,
			function(game, ana)
				local Code = enum(ana).KeyCode
				ana.client:gamepad(Code.ButtonA, true)
				game:run(FRAME)
				ana.client:stick(Code.Thumbstick1, 0, -0.6)
				game:run(0.3)
				ana.client:gamepad(Code.ButtonA, false)
				ana.client:stick(Code.Thumbstick1, 0, 0)
			end,
			function(ana)
				ana.client:gamepad(enum(ana).KeyCode.ButtonB)
			end,
		},
		Headset = {
			{ input = "Gamepad", vr = true },
			function(ana)
				ana.client:gamepad(enum(ana).KeyCode.ButtonA)
			end,
			function(game, ana)
				local Code = enum(ana).KeyCode
				ana.client:gamepad(Code.ButtonA, true)
				game:run(FRAME)
				ana.client:stick(Code.Thumbstick1, 0, -0.6)
				game:run(0.3)
				ana.client:gamepad(Code.ButtonA, false)
				ana.client:stick(Code.Thumbstick1, 0, 0)
			end,
			function(ana)
				ana.client:gamepad(enum(ana).KeyCode.ButtonB)
			end,
		},
	}
	for name, way in ways do
		local game, ana = waiting(way[1])
		local Practice = ana:controller("Practice")
		game:run(1.2)
		equal(Practice.offered, false, `{name}: offered while the own ball is celebrated`)
		game:run(2.5)
		equal(Practice.offered, true, `{name}: offered`)
		equal(Practice.active, false, `{name}: it started by itself`)
		way[2](ana)
		game:run(1)
		equal(Practice.active, true, `{name}: started`)
		equal(ana:controller("Camera").mode, "Play", `{name}: camera`)
		local start = practiceBall(ana).pos
		equal(practiceBall(ana).state, 0, `{name}: starting it hit the ball`)
		way[3](game, ana)
		game:run(0.25)
		check(rolling(ana), `{name}: it does not sound`)
		game:run(0.35)
		check((practiceBall(ana).pos - start).Magnitude > 2, `{name}: the ball did not roll`)
		game:run(6)
		way[4](ana)
		game:run(0.3)
		equal(Practice.active, false, `{name}: back to watching`)
		equal(ana:controller("Camera").mode, "Watch", `{name}: camera afterwards`)
		equal(ana:controller("Holes").practice, nil, `{name}: the ball is gone`)
		game:finish()
	end
end)

test("in a headset the hand pulls it back, too, and who wants less movement gets a calm picture", function()
	local game, ana = waiting({ input = "Gamepad", vr = true })
	begin(game, ana)
	local Code = enum(ana).KeyCode
	local C = ana:act(function(env)
		return env.CFrame
	end)
	local start = practiceBall(ana).pos
	ana.client:moveVr("RightHand", C.new(0.3, 1.2, -0.4))
	game:run(0.1)
	ana.client:gamepad(Code.ButtonA, true)
	game:run(0.1)
	for step = 1, 10 do
		ana.client:moveVr("RightHand", C.new(0.3, 1.2, -0.4 + step * 0.06))
		game:run(FRAME)
	end
	game:run(0.1)
	check(ana:controller("Controls").power > 0.15, "the hand gives no power")
	ana.client:gamepad(Code.ButtonA, false)
	game:run(1)
	check((practiceBall(ana).pos - start).Magnitude > 2, "the ball did not roll")
	equal(ana:mine("Strokes"), 1, "strokes that count")
	game:finish()

	game, ana = waiting({ viewport = { 1280, 720 }, reducedMotion = true })
	begin(game, ana)
	local camera = ana.client.workspace.CurrentCamera
	local still = camera.FieldOfView
	ana:shoot(AHEAD, 0.9)
	for _ = 1, 40 do
		game:run(0.05)
		check(math.abs(camera.FieldOfView - still) < 0.01, "the picture zooms")
	end
	game:finish()
end)

test("nothing about it leaves the device", function()
	local game, ana, ben = waiting()
	local before = {}
	for name, value in ana:controller("State").me():GetAttributes() do
		before[name] = value
	end
	local coins = game:service("Data").get(ana.client.player and game.server.game.Players.Ana).coins
	game:run(3)
	local heard = listen(game, ana)
	begin(game, ana)
	pull(game, ana, 0.3)
	game:run(0.5)
	check(ana:controller("Controls").aiming, "not aiming")
	for _, track in ben:hole().sim.tracks do
		equal(track.aim, nil, "somebody sees the aim")
	end
	ana.client:mouseUp()
	game:run(1)
	check(practiceBall(ana).pos.Z < ana:hole().data.tee.Z - 2, "the ball did not roll")
	ana.client:keyDown(enum(ana).KeyCode.R)
	game:run(0.6)
	ana.client:keyUp(enum(ana).KeyCode.R)
	game:run(0.5)
	check((practiceBall(ana).pos - ana:hole().data.tee).Magnitude < 1, "R did not put it back")
	equal(table.concat(heard, ", "), "", "messages to the server")
	for name, value in before do
		if name ~= "Place" and name ~= "Idle" then
			equal(ana:mine(name), value, `attribute {name}`)
		end
	end
	equal(game:service("Data").get(game.server.game.Players.Ana).coins, coins, "coins")
	local balls = 0
	for id in ben:hole().sim.tracks do
		balls += 1
		check(id > 0, "Ben knows the practice ball")
	end
	equal(balls, 2, "balls Ben sees")
	game:finish()
end)

test("it falls in, a small cheer, and lies on the tee again", function()
	local game, ana = waiting()
	begin(game, ana)
	local Holes, tee = ana:controller("Holes"), ana:hole().data.tee
	local sinks = 0
	Holes.happened:connect(function(id, event)
		sinks += if id == Holes.PRACTICE and event.kind == "Sink" then 1 else 0
	end)
	for round = 1, 3 do
		check(
			game:runUntil(function()
				if sinks < round and ana:canShoot() then
					putt(ana)
				end
				return sinks == round
			end, 40),
			`round {round}: the ball never fell in`
		)
		game:run(0.2)
		equal(practiceBall(ana).state, SUNK, "in the cup")
		equal(ana:controller("Camera").mode, "Play", "no camera flight for a practice ball")
		game:run(2)
		check((practiceBall(ana).pos - tee).Magnitude < 1, "it does not lie on the tee again")
		check(ana:canShoot(), "it cannot be hit again")
		local at = ana:controller("Balls").position(Holes.PRACTICE)
		check((at - Holes.current.origin - tee).Magnitude < 1, "it is drawn somewhere else")
	end
	equal(ana:mine("Status"), "Holed", "status")
	equal(ana:mine("Strokes"), 1, "strokes")
	game:finish()
end)

test("water puts it back where it was hit from", function()
	local game = Game.launch()
	local ana, ben = game:join("Ana"), game:join("Ben")
	check(game:reach("Play", 20), "no hole")
	holeOut(game, ana)
	begin(game, ana)
	local Holes = ana:controller("Holes")
	-- Off the side of the lane is the same as water: the ball is lost and comes back.
	local lost, back = false, false
	Holes.happened:connect(function(id, event)
		if id == Holes.PRACTICE then
			lost = lost or event.kind == "Splash" or event.kind == "Out"
			back = back or event.kind == "Respawn"
		end
	end)
	local from = practiceBall(ana).pos
	ana:act(function()
		local ball = practiceBall(ana)
		ball.pos += Vector3.new(60, 3, 0)
		ball.vel, ball.state, ball.ready = Vector3.new(5, 0, 0), 1, false
	end)
	check(
		game:runUntil(function()
			return back
		end, 12),
		`the ball did not come back (lost: {lost})`
	)
	check(lost, "it was never lost")
	game:run(0.5)
	check((practiceBall(ana).pos - from).Magnitude < 0.1, "it lies somewhere else")
	check(ana:canShoot(), "it cannot be hit")
	check(ben:canShoot(), "Ben noticed something")
	game:finish()
end)

test("the hole ends in the middle of a pull and of a roll, and the next one plays normally", function()
	for _, moment in { "pull", "roll" } do
		local game, ana, ben = waiting()
		begin(game, ana)
		pull(game, ana, 0.6)
		if moment == "roll" then
			ana.client:mouseUp()
		end
		local heard = listen(game, ana)
		ana:controller("Controls").cancelled:connect(function()
			table.insert(heard, "the sound of an aim that was taken back")
		end)
		holeOut(game, ben)
		if moment == "roll" then
			game:runUntil(function()
				return ana:canShoot()
			end, 1)
			ana:shoot(AHEAD, 1)
		end
		check(
			game:runUntil(function()
				return ana:state("Phase") == "HoleResult"
			end, 10),
			"the hole does not end"
		)
		game:run(0.2)
		equal(ana:controller("Practice").active, false, `{moment}: active after the end`)
		equal(ana:controller("Holes").practice, nil, `{moment}: ball after the end`)
		equal(ana:controller("Controls").aiming, false, `{moment}: aiming after the end`)
		equal(ana:controller("Balls").model(-1), nil, `{moment}: drawn after the end`)
		equal(ana:controller("Camera").mode, "Cup", `{moment}: camera after the end`)
		game:run(0.3)
		check(not rolling(ana), `{moment}: it still sounds`)
		if moment == "pull" then
			ana.client:mouseUp()
		end
		check(
			game:runUntil(function()
				return ana:state("HoleNumber") == 2
					and ana:canShoot()
					and ana:controller("Camera").mode == "Play"
			end, 20),
			"the next hole does not begin"
		)
		equal(table.concat(heard, ", "), "", `{moment}: messages to the server`)
		equal(ana:mine("Strokes"), 0, `{moment}: strokes on the new hole`)
		game:run(3)
		equal(ana:controller("Practice").offered, false, `{moment}: offered while playing`)
		check(ana:shoot(AHEAD, 0.3), "the real ball was not hit")
		game:run(1)
		equal(ana:mine("Strokes"), 1, `{moment}: the first real shot counts once`)
		game:finish()
	end
end)

test("the free view and a key for watching end it", function()
	local game, ana = waiting()
	local Camera, Practice = ana:controller("Camera"), ana:controller("Practice")
	begin(game, ana)
	ana.client:key(enum(ana).KeyCode.F)
	game:run(0.5)
	equal(Practice.active, false, "active in the free view")
	equal(Camera.mode, "Free", "camera")
	ana.client:key(enum(ana).KeyCode.F)
	game:run(0.5)
	equal(Camera.mode, "Watch", "camera after the free view")
	begin(game, ana)
	ana.client:key(enum(ana).KeyCode.E)
	game:run(0.3)
	equal(Practice.active, true, "E is not for this")
	ana.client:key(enum(ana).KeyCode.Q)
	game:run(0.3)
	equal(Practice.active, false, "active after Q")
	game:finish()
end)

test("somebody who came too late may try the hole, too", function()
	local game = Game.launch()
	local ana, ben = game:join("Ana"), game:join("Ben")
	check(game:reach("Play", 20), "no hole")
	holeOut(game, ana)
	-- Somebody who joins gets a ball as long as there is time for it; without that they wait.
	local cem = game:join("Cem")
	check(
		game:runUntil(function()
			return cem:started() and cem:mine("Status") ~= nil
		end, 20),
		"Cem did not arrive"
	)
	local racer = game:service("Racers").byId(tonumber(cem:controller("State").me().Name))
	game.server:exec(function()
		game:service("Balls").remove(racer)
		game:service("Racers").setStatus(racer, "Waiting")
	end)
	begin(game, cem)
	cem:shoot(AHEAD, 0.4)
	game:run(1)
	check(cem:controller("Balls").position(-1) ~= nil, "Cem does not see the ball")
	equal(cem:mine("Status"), "Waiting", "status")
	equal(cem:mine("Strokes"), 0, "strokes")
	holeOut(game, ben)
	check(game:reach("HoleResult", 10), "the hole does not end")
	game:run(0.3)
	equal(cem:controller("Practice").active, false, "active after the end")
	game:finish()
end)

-- The flight over the hole is left out for them, so the camera chooses before the balls of the others have arrived.
test("who joins in the last seconds, or comes back with a headset, watches and may try, too", function()
	local function watches(game, person)
		check(
			game:runUntil(function()
				return person:started() and person:mine("Status") ~= nil
			end, 20),
			`{person.name} did not arrive`
		)
		check(
			offered(game, person),
			`{person.name} sees "{person:controller("Camera").mode}" and nothing to do`
		)
		equal(person:controller("Camera").mode, "Watch", `the camera of {person.name}`)
	end

	local game = Game.launch()
	local ana, ben = game:join("Ana"), game:join("Ben")
	check(game:reach("Play", 20), "no hole")
	check(
		game:runUntil(function()
			ben:act(function()
				ben:controller("State").act("Active")
			end)
			return ana:controller("State").timeLeft() < 25
		end, 200),
		"the clock does not run"
	)
	local cem = game:join("Cem", { input = "Touch", viewport = { 844, 390 } })
	watches(game, cem)
	equal(cem:mine("Status"), "Waiting", "status")
	equal(cem:mine("Strokes"), 0, "strokes")
	game:finish()

	game, ana = waiting()
	game:run(3)
	ana:leave()
	game:run(2)
	ana = game:join("Ana", { userId = ana.userId, input = "Gamepad", vr = true })
	watches(game, ana)
	equal(ana:mine("Status"), "Holed", "status of somebody who comes back")
	game:finish()
end)

test("the hole never waits for robots, so alone with them nothing is offered; with a friend it is", function()
	local game = Game.launch({ seed = 4 })
	local ana = game:join("Ana")
	check(game:reach("Play", 20), "no hole")
	local Racers = game:service("Racers")
	local robot = Racers.add(nil, "Bolt")
	local function robotPlays()
		Racers.set(robot, "Status", "Playing")
	end
	robotPlays()
	holeOut(game, ana)
	local seen = false
	check(
		game:runUntil(function()
			robotPlays()
			seen = seen or ana:controller("Practice").offered
			return game:state("Phase") ~= "Play"
		end, 6),
		"the hole waits for a robot"
	)
	check(not seen, "offered for the last blink of a hole")
	local ben = game:join("Ben")
	check(
		game:runUntil(function()
			return game:state("HoleNumber") == 2 and ben:canShoot()
		end, 25),
		"the next hole does not begin"
	)
	holeOut(game, ana)
	begin(game, ana)
	robotPlays()
	game:run(0.5)
	check(ana.client:findText("Ben is still playing") ~= nil, "it does not say for whom we wait")
	game:finish()
end)

test("nothing piles up over many practice balls and holes", function()
	local game, ana, ben = waiting()
	local function count()
		local parts, sounds = 0, 0
		for _, thing in ana.client.game.Workspace:GetDescendants() do
			parts += if thing.Name == "Ball-1" then 1 else 0
		end
		for _, thing in ana.client.game:GetDescendants() do
			sounds += if thing:IsA("Sound") then 1 else 0
		end
		return parts, sounds
	end
	local handlers = #ana:controller("Holes").happened.handlers + #ana:controller("Practice").changed.handlers
	local most = nil
	for number = 1, 5 do
		if number > 1 then
			check(
				game:runUntil(function()
					return game:state("HoleNumber") == number and game:state("Phase") == "Play"
				end, 20),
				`hole {number} does not begin`
			)
			holeOut(game, ana)
		end
		begin(game, ana)
		ana:shoot(AHEAD, 0.5)
		game:run(1.5)
		local parts, sounds = count()
		equal(parts, 1, "practice balls that are drawn")
		if number == 2 then
			most = sounds + 6 -- by now all of them have been loaded
		end
		check(not most or sounds <= most, `{sounds} sounds on hole {number}`)
		holeOut(game, ben)
		check(game:reach("HoleResult", 10), `hole {number} does not end`)
		game:run(0.5)
		parts = count()
		equal(parts, 0, `practice balls left after hole {number}`)
	end
	equal(
		#ana:controller("Holes").happened.handlers + #ana:controller("Practice").changed.handlers,
		handlers,
		"connections"
	)
	game:finish()
end)

test("the words and buttons do not lie on each other, on a phone with the largest text either", function()
	for _, left in { false, true } do
		local game, ana = waiting({
			input = "Touch",
			viewport = { 844, 390 },
			safeArea = { left = 47, right = 47, bottom = 21 },
			preferredTextSize = "Largest",
		})
		ana:act(function()
			ana:controller("Settings").set("leftHanded", left)
		end)
		local function layout(moment)
			for _, problem in ana.client:checkLayout() do
				check(
					not string.find(problem.message, "Pract") and not string.find(problem.message, "Watch"),
					`{moment}, left hand {left}: {problem.message}`
				)
			end
		end
		check(offered(game, ana), "not offered")
		game:run(4) -- the ribbon has gone
		layout("offered")
		begin(game, ana)
		layout("practising")
		game:finish()
	end
end)

test("no button lies on another one in a headset, whatever the shape of its picture", function()
	for _, viewport in { { 1280, 720 }, { 1000, 1000 }, { 1280, 1280 }, { 1832, 1920 }, { 2064, 2208 } } do
		local game, ana = waiting({ input = "Gamepad", vr = true, viewport = viewport })
		game:run(4) -- the ribbon has gone
		begin(game, ana)
		game:run(1)
		for _, problem in ana.client:checkLayout() do
			local isPassing = string.find(problem.message, "Toasts") ~= nil -- gone after a few seconds
			check(problem.kind ~= "covered" or isPassing, `{viewport[1]}x{viewport[2]}: {problem.message}`)
		end
		game:finish()
	end
end)

-- The two small things that came with it ----------------------------------------------------

test("behind the score card the camera looks down on the cup", function()
	local game, ana, ben = waiting()
	holeOut(game, ben)
	check(game:reach("HoleResult", 10), "the hole does not end")
	game:run(1.5)
	local least = 90
	for _ = 1, 30 do
		game:run(0.1)
		if game:state("Phase") == "HoleResult" then
			local look = ana.client.workspace.CurrentCamera.CFrame.LookVector
			least = math.min(least, math.deg(math.asin(-look.Y)))
		end
	end
	check(least >= 34.5, `it looks down by {least} degrees only`)
	game:finish()
end)

test("the item button calls for a thumb only while the item can be used", function()
	local game, ana = waiting(nil, "Party")
	local gui = ana.client.player.PlayerGui.Hud.Root:FindFirstChild("UseItem", true)
	local function face()
		return gui.Visible, gui.Face.BackgroundTransparency, tostring(gui.Face.BackgroundColor3)
	end
	game:run(0.5)
	local shown, faded, colour = face()
	check(shown, "the item is gone from the screen")
	check(faded > 0.4, `it is not see-through: {faded}`)
	check(
		game:runUntil(function()
			return ana:state("HoleNumber") == 2 and ana:canShoot()
		end, 200),
		"the next hole does not begin"
	)
	game:run(1)
	local shownNow, fadedNow, colourNow = face()
	check(shownNow, "no item on the next hole")
	check(fadedNow < 0.1, `it is still see-through: {fadedNow}`)
	check(colourNow ~= colour, "it has the same colour as while it rests")
	game:finish()
end)

T.finish()
