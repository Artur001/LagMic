-- Aiming, shooting and the camera, played with virtual fingers, mouse, keys and gamepad. Run from the project root:
--   tools/test_place.sh && rosim tests/controls.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local Vector3 = Game.Vector3
local test, check, equal = T.test, T.check, T.equal

local FRAME = 1 / 60
local PHONE = { input = "Touch", viewport = { 851, 392 } }

local function near(got, want, tolerance, what)
	check(math.abs(got - want) <= tolerance, `{what}: got {got}, wanted {want}`)
end

local function yawOf(direction)
	return math.deg(math.atan2(-direction.X, -direction.Z))
end

-- Somebody who stands at the tee and may shoot, after the flight over the hole.
local function player(options, launch)
	local game = Game.launch(launch)
	local ana = game:join("Ana", options)
	check(
		game:runUntil(function()
			return ana:canShoot() and ana:controller("Camera").mode == "Play"
		end, 8),
		"nobody can play"
	)
	game:run(1)
	local shots = {}
	ana:controller("Holes").shot:connect(function(power)
		table.insert(shots, power)
	end)
	return game, ana, shots
end

-- Drags from one point to another in ten frames.
local function drag(game, move, fromX, fromY, toX, toY)
	for i = 1, 10 do
		move(fromX + (toX - fromX) * i / 10, fromY + (toY - fromY) * i / 10)
		game:run(FRAME)
	end
end

local function finger(ana, id)
	return function(x, y)
		ana.client:touchMove(id, x, y)
	end
end

local function mouse(ana)
	return function(x, y)
		ana.client:mouseMove(x, y)
	end
end

local function grab(ana, id, dx, dy)
	local x, y = ana:controller("Camera").ballOnScreen()
	-- Tests count from the corner of the screen, input events from below the top bar.
	local top = ana:act(function(env)
		return env.game:GetService("GuiService"):GetGuiInset().Y
	end)
	x, y = x + (dx or 0), y + top + (dy or 0)
	ana.client:touchStart(id, x, y)
	return x, y
end

-- Direction of the ball right after the shot, in degrees to the left of the camera.
local function shotAngle(ana)
	return yawOf(ana:ball().vel) - math.deg(ana:controller("Camera").yaw)
end

test("pull straight back with the mouse: exactly ahead, power from the length", function()
	local game, ana, shots = player({ viewport = { 1280, 720 } })
	ana.client:mouseMove(640, 300)
	ana.client:mouseDown()
	local Controls = ana:controller("Controls")
	equal(Controls.aiming, false, "aiming before the mouse moved")
	drag(game, mouse(ana), 640, 300, 640, 300 + 111)
	check(Controls.aiming, "not aiming")
	near(Controls.power, 105 / 210, 0.001, "power") -- 720 * 0.3 = 216 px for full power, 6 px dead zone
	ana.client:mouseUp()
	game:run(FRAME)
	equal(#shots, 1, "shots")
	near(shots[1], 0.5, 0.001, "power of the shot")
	near(shotAngle(ana), 0, 0.01, "direction")
	game:run(0.5)
	equal(ana:mine("Strokes"), 1, "strokes")
	equal(Controls.aiming, false, "aiming after the shot")
	game:finish()
end)

test("pull to the side: gentle near straight back, fully at the side", function()
	for angle, turn in { [10] = 3.5, [45] = 45 * 0.675, [90] = 90, [-30] = -30 * (0.35 + 0.65 * 0.104) } do
		local game, ana = player({ viewport = { 1280, 720 } })
		ana.client:mouseMove(640, 360)
		ana.client:mouseDown()
		local x, y = 80 * math.sin(math.rad(angle)), 80 * math.cos(math.rad(angle))
		drag(game, mouse(ana), 640, 360, 640 + x, 360 + y)
		ana.client:mouseUp()
		game:run(FRAME)
		near(shotAngle(ana), turn, 0.1, `pull at {angle} degrees`)
		game:finish()
	end
end)

test("a finger that jerks while it is lifted does not spoil the shot", function()
	local game, ana, shots = player(PHONE)
	local x, y = grab(ana, 1, 10, 20)
	drag(game, finger(ana, 1), x, y, x, y + 90)
	game:run(0.3)
	local before = ana:controller("Controls").power
	ana.client:touchMove(1, x + 14, y + 74)
	game:run(FRAME)
	ana.client:touchEnd(1, x + 25, y + 60)
	game:run(FRAME)
	near(shots[1], before, 0.001, "power")
	near(shotAngle(ana), 0, 0.05, "direction")
	game:finish()
end)

test("a quick flick counts too", function()
	local game, ana, shots = player(PHONE)
	local x, y = grab(ana, 1)
	ana.client:touchMove(1, x, y + 30)
	game:run(FRAME)
	ana.client:touchMove(1, x, y + 70)
	ana.client:touchEnd(1)
	game:run(FRAME)
	equal(#shots, 1, "shots")
	check(shots[1] > 0.1, "the flick was too weak")
	game:finish()
end)

test("taking the aim back: into the dead zone, right click, Esc, the menu, another window", function()
	local ways = {
		["dead zone"] = function(game, ana)
			drag(game, mouse(ana), 640, 460, 642, 361)
			ana.client:mouseUp()
		end,
		["right click"] = function(_, ana)
			ana.client:mouseDown(ana.client:exec(function(env)
				return env.Enum.UserInputType.MouseButton2
			end))
		end,
		["escape"] = function(_, ana)
			ana.client:key(ana.client:exec(function(env)
				return env.Enum.KeyCode.Escape
			end))
		end,
		["window"] = function(_, ana)
			ana.client:setWindowFocus(false)
		end,
		["locked"] = function(_, ana)
			ana:controller("Controls").locked = true
		end,
	}
	for name, way in ways do
		local game, ana, shots = player({ viewport = { 1280, 720 } })
		local cancelled = 0
		ana:controller("Controls").cancelled:connect(function()
			cancelled += 1
		end)
		ana.client:mouseMove(640, 360)
		ana.client:mouseDown()
		drag(game, mouse(ana), 640, 360, 640, 460)
		check(ana:controller("Controls").aiming, `{name}: not aiming before`)
		way(game, ana)
		game:run(0.2)
		equal(ana:controller("Controls").aiming, false, `{name}: still aiming`)
		if name ~= "dead zone" and name ~= "window" then
			ana.client:mouseUp()
		end
		game:run(0.5)
		equal(#shots, 0, `{name}: shots`)
		equal(cancelled, 1, `{name}: told once`)
		game:finish()
	end
end)

test("one finger aims while another one turns the camera", function()
	local game, ana, shots = player(PHONE)
	local Camera = ana:controller("Camera")
	local x, y = grab(ana, 1)
	drag(game, finger(ana, 1), x, y, x, y + 80)
	local yaw = Camera.yaw
	ana.client:touchStart(2, 700, 250)
	drag(game, finger(ana, 2), 700, 250, 600, 250)
	near(math.deg(Camera.yaw - yaw), 35, 0.2, "the second finger turns 0.35 degrees per pixel")
	check(ana:controller("Controls").aiming, "the aim got lost")
	ana.client:touchEnd(1)
	game:run(FRAME)
	equal(#shots, 1, "shots")
	near(shotAngle(ana), 0, 0.05, "the shot goes where the camera looks")
	ana.client:touchEnd(2)
	game:finish()
end)

test("a finger beside the ball turns, two fingers zoom, nothing is hit", function()
	local game, ana, shots = player(PHONE)
	local Camera = ana:controller("Camera")
	local yaw = Camera.yaw
	ana.client:touchStart(1, 150, 200)
	drag(game, finger(ana, 1), 150, 200, 250, 200)
	near(math.deg(yaw - Camera.yaw), 35, 0.2, "turned")
	ana.client:touchStart(2, 450, 330)
	yaw = Camera.yaw
	local far = (ana.client.workspace.CurrentCamera.CFrame.Position - ana:hole().origin - ana:ball().pos).Magnitude
	drag(game, finger(ana, 2), 450, 330, 650, 330)
	game:run(0.5)
	local close = (ana.client.workspace.CurrentCamera.CFrame.Position - ana:hole().origin - ana:ball().pos).Magnitude
	check(close < far * 0.75, `spreading two fingers comes closer: {far} to {close}`)
	near(Camera.yaw, yaw, 0.001, "zooming does not turn")
	ana.client:touchEnd(1)
	ana.client:touchEnd(2)
	equal(#shots, 0, "shots")
	game:finish()
end)

test("a finger that waits on the rolling ball aims when it rests, and shoots once", function()
	local game, ana, shots = player(PHONE)
	ana:shoot(Vector3.new(0, 0, -1), 0.12)
	game:run(0.3)
	local Controls = ana:controller("Controls")
	local x, y = grab(ana, 1)
	drag(game, finger(ana, 1), x, y, x, y + 60)
	equal(Controls.aiming, false, "aims at a rolling ball")
	check(
		game:runUntil(function()
			return Controls.aiming
		end, 6),
		"the waiting finger was forgotten"
	)
	check(ana:canShoot(), "aims before the ball rests")
	game:run(0.1)
	ana.client:touchEnd(1)
	game:run(1)
	equal(#shots, 2, "shots")
	equal(ana:mine("Strokes"), 2, "strokes")
	game:finish()
end)

test("letting go of a rolling ball does nothing, also not later", function()
	local game, ana, shots = player(PHONE)
	ana:shoot(Vector3.new(0, 0, -1), 0.12)
	game:run(0.2)
	local x, y = grab(ana, 1)
	drag(game, finger(ana, 1), x, y, x, y + 60)
	ana.client:touchEnd(1)
	game:run(6)
	equal(#shots, 1, "shots")
	equal(ana:mine("Strokes"), 1, "strokes")
	game:finish()
end)

test("the hole changes in the middle of a pull", function()
	local game, ana, shots = player(PHONE)
	local x, y = grab(ana, 1)
	drag(game, finger(ana, 1), x, y, x, y + 80)
	ana:controller("State").act("Skip")
	check(
		game:runUntil(function()
			return game:state("HoleNumber") == 2 and ana:canShoot()
		end, 20),
		"no next hole"
	)
	game:run(0.2)
	equal(ana:controller("Controls").aiming, false, "still aiming")
	ana.client:touchEnd(1)
	game:run(1)
	equal(#shots, 0, "shots")
	equal(ana:mine("Strokes"), 0, "strokes")
	game:finish()
end)

test("gamepad: hold A, pull the stick, let go; B takes it back; X puts the ball back", function()
	local game, ana, shots = player({ input = "Gamepad", viewport = { 1920, 1080 } })
	local Code = ana.client:exec(function(env)
		return env.Enum.KeyCode
	end)
	local Controls, Camera = ana:controller("Controls"), ana:controller("Camera")
	local yaw = Camera.yaw
	ana.client:stick(Code.Thumbstick2, 1, 0)
	game:run(0.2)
	ana.client:stick(Code.Thumbstick2, 0, 0)
	check(math.deg(yaw - Camera.yaw) > 15, "the right stick does not turn the camera")
	ana.client:gamepad(Code.ButtonA, true)
	ana.client:stick(Code.Thumbstick1, 0, -0.5)
	game:run(0.2)
	near(Controls.power, 0.4, 0.01, "power")
	ana.client:gamepad(Code.ButtonB)
	game:run(0.1)
	equal(Controls.aiming, false, "B does not cancel")
	ana.client:gamepad(Code.ButtonA, false)
	game:run(0.1)
	equal(#shots, 0, "shots after B")
	ana.client:gamepad(Code.ButtonA, true)
	ana.client:stick(Code.Thumbstick1, 0, -0.41)
	game:run(0.3)
	ana.client:stick(Code.Thumbstick1, 0.02, -0.1) -- the thumb slips off a moment before
	ana.client:gamepad(Code.ButtonA, false)
	game:run(FRAME)
	equal(#shots, 1, "shots")
	near(shots[1], 0.21 / 0.75, 0.01, "power of the shot")
	near(shotAngle(ana), 0, 0.05, "direction")
	ana.client:stick(Code.Thumbstick1, 0, 0)
	game:run(1)
	ana.client:gamepad(Code.ButtonX, true)
	game:run(0.7)
	ana.client:gamepad(Code.ButtonX, false)
	check(ana:ball().pos.Z > -1, `the ball was not put back: {ana:ball().pos} {ana:mine("Status")}`)
	game:finish()
end)

test("gamepad with the left hand alone: L2 does what A does", function()
	local game, ana, shots = player({ input = "Gamepad", viewport = { 1920, 1080 } })
	local Code = ana.client:exec(function(env)
		return env.Enum.KeyCode
	end)
	local Controls = ana:controller("Controls")
	ana.client:gamepad(Code.ButtonL2, true)
	ana.client:stick(Code.Thumbstick1, 0, -0.5)
	game:run(0.2)
	near(Controls.power, 0.4, 0.01, "power")
	-- The other button of the shot, pressed and let go meanwhile, changes nothing.
	ana.client:gamepad(Code.ButtonA)
	game:run(0.1)
	equal(#shots, 0, "shots by the other button")
	near(Controls.power, 0.4, 0.01, "power after the other button")
	ana.client:gamepad(Code.ButtonL2, false)
	ana.client:stick(Code.Thumbstick1, 0, 0)
	game:run(FRAME * 2)
	equal(#shots, 1, "shots")
	near(shots[1], 0.4, 0.01, "power of the shot")
	game:finish()
end)

test(
	"gamepad with the right hand alone: the stick turns, A loads, letting go hits, B takes it back",
	function()
		local game, ana, shots = player({ input = "Gamepad", viewport = { 1920, 1080 } })
		ana:controller("Settings").set("buttonMode", true)
		local Code = ana.client:exec(function(env)
			return env.Enum.KeyCode
		end)
		local Controls, Camera = ana:controller("Controls"), ana:controller("Camera")
		ana.client:gamepad(Code.ButtonA, true)
		game:run(0.5)
		local little, yaw = Controls.power, Camera.yaw
		ana.client:stick(Code.Thumbstick2, 1, 0) -- also while it loads
		game:run(0.3)
		ana.client:stick(Code.Thumbstick2, 0, 0)
		check(little > 0 and Controls.power > little, "the power does not grow")
		check(yaw ~= Camera.yaw, "the stick does not turn the view while the power grows")
		ana.client:gamepad(Code.ButtonB)
		ana.client:gamepad(Code.ButtonA, false)
		game:run(0.2)
		equal(#shots, 0, "shots after B")
		ana.client:gamepad(Code.ButtonA, true)
		game:run(0.6)
		local power = Controls.power
		ana.client:gamepad(Code.ButtonA, false)
		game:run(FRAME * 2)
		equal(#shots, 1, "shots")
		near(shots[1], power, 0.03, "power of the shot")
		near(shotAngle(ana), 0, 0.05, "direction")
		check(
			game:runUntil(function()
				return ana:canShoot()
			end, 20),
			"the ball does not rest"
		)
		-- Whoever takes the left stick as well plays as usual.
		ana.client:gamepad(Code.ButtonA, true)
		game:run(0.2)
		ana.client:stick(Code.Thumbstick1, 0, -0.5)
		game:run(0.2)
		near(Controls.power, 0.4, 0.01, "power of the left stick")
		ana.client:gamepad(Code.ButtonA, false)
		ana.client:stick(Code.Thumbstick1, 0, 0)
		game:run(FRAME * 2)
		equal(#shots, 2, "shots with both hands")
		game:finish()
	end
)

test("button mode: the aim stays until the button is pressed", function()
	local game, ana, shots = player(PHONE)
	ana:controller("Settings").set("buttonMode", true)
	local x, y = grab(ana, 1)
	drag(game, finger(ana, 1), x, y, x, y + 80)
	game:run(0.2)
	ana.client:touchEnd(1)
	game:run(1)
	equal(#shots, 0, "shots before the button")
	check(ana:controller("Controls").aiming, "the aim is gone")
	ana.client:tap(ana.client:findText("Hit!"))
	game:run(0.5)
	equal(#shots, 1, "shots")
	equal(ana:mine("Strokes"), 1, "strokes")
	check(not ana:controller("Controls").aiming, "still aiming")
	game:finish()
end)

test("the first tap ends the flight and is not lost", function()
	local game = Game.launch()
	local ana = game:join("Ana", PHONE)
	check(
		game:runUntil(function()
			return ana:canShoot() and ana:controller("Camera").mode == "Fly"
		end, 8),
		"no flight"
	)
	game:run(0.5)
	local Camera = ana:controller("Camera")
	Camera.play() -- to learn where the ball will be; the tap would do the same
	local x, y = grab(ana, 1)
	equal(Camera.mode, "Play", "mode after the tap")
	drag(game, finger(ana, 1), x, y, x, y + 80)
	check(ana:controller("Controls").aiming, "the finger was forgotten")
	ana.client:touchEnd(1)
	game:run(0.5)
	equal(ana:mine("Strokes"), 1, "strokes")
	game:finish()
end)

test("keys turn in fine steps, faster when held; F flies, Q and E do not disturb play", function()
	local game, ana = player({ viewport = { 1280, 720 } })
	local Code = ana.client:exec(function(env)
		return env.Enum.KeyCode
	end)
	local Camera = ana:controller("Camera")
	local yaw = Camera.yaw
	ana.client:keyDown(Code.A)
	game:run(0.05)
	ana.client:keyUp(Code.A)
	local tap = math.deg(Camera.yaw - yaw)
	check(tap > 0.1 and tap < 1.2, `a tap turned {tap} degrees`)
	ana.client:keyDown(Code.D)
	game:run(1.5)
	ana.client:keyUp(Code.D)
	check(math.deg(yaw - Camera.yaw) > 45, "holding a key is slow")
	ana.client:key(Code.F)
	equal(Camera.mode, "Free", "free look")
	local before = ana.client.workspace.CurrentCamera.CFrame.Position
	ana.client:keyDown(Code.W)
	game:run(0.5)
	ana.client:keyUp(Code.W)
	check((ana.client.workspace.CurrentCamera.CFrame.Position - before).Magnitude > 5, "W does not fly")
	ana.client:key(Code.F)
	game:run(1)
	equal(Camera.mode, "Play", "back")
	ana.client:key(Code.E)
	equal(Camera.mode, "Play", "E while playing")
	game:finish()
end)

test("the camera turns to the way ahead after a shot, but never against the player", function()
	local game, ana = player({ viewport = { 1280, 720 } })
	local Camera = ana:controller("Camera")
	ana:shoot(Vector3.new(0.4, 0, -1).Unit, 0.2)
	local yaw = Camera.yaw
	game:run(0.5)
	near(Camera.yaw, yaw, 1e-6, "yaw while the ball rolls")
	game:runUntil(function()
		return ana:canShoot()
	end, 8)
	game:run(2)
	local way = ana:hole().data.cupPos - ana:ball().pos
	near(math.deg(Camera.yaw), yawOf(way), 6, "looks along the way")

	ana:shoot(Vector3.new(-0.2, 0, -1).Unit, 0.1)
	game:run(0.2)
	ana:act(function()
		Camera.turn(1, 0)
	end)
	yaw = Camera.yaw
	game:run(6)
	near(Camera.yaw, yaw, 1e-6, "yaw after the player turned the camera")
	game:finish()
end)

test("after the last putt: watch somebody else, the next one, the cup, the clubhouse", function()
	local game = Game.launch({ seed = 4 })
	local ana, ben, cem = game:join("Ana"), game:join("Ben"), game:join("Cem")
	game:runUntil(function()
		return ana:canShoot()
			and ben:canShoot()
			and cem:canShoot()
			and ana:controller("Camera").mode == "Play"
	end, 8)
	local Camera = ana:controller("Camera")
	check(
		game:runUntil(function()
			ana:putt(1)
			return ana:mine("Status") == "Holed"
		end, 40),
		"Ana needs too long"
	)
	equal(Camera.mode, "Play", "right after the ball dropped")
	-- A hole in one gets its own picture for a moment.
	game:runUntil(function()
		return Camera.mode ~= "Play" and Camera.mode ~= "Show"
	end, 6)
	equal(Camera.mode, "Watch", "after the celebration")
	local first = Camera.watching
	check(first and first ~= ana:controller("State").myId(), "watches somebody who plays")
	ana.client:key(ana.client:exec(function(env)
		return env.Enum.KeyCode.E
	end))
	game:run(0.1)
	check(Camera.watching ~= first and Camera.mode == "Watch", "E does not change the ball")
	game:run(2)
	local seen = ana:hole().sim.tracks[Camera.watching].pos + ana:hole().origin
	local frame = ana.client.workspace.CurrentCamera.CFrame
	check(frame.LookVector:Dot((seen - frame.Position).Unit) > 0.97, "the watched ball is not in the middle")

	local watched = if ben:controller("State").myId() == Camera.watching then ben else cem
	watched:leave()
	game:run(1)
	equal(Camera.mode, "Watch", "after the watched player left")
	game:runUntil(function()
		for _, person in game.people do
			person:putt(1)
		end
		return game:state("Phase") == "HoleResult"
	end, 60)
	game:run(0.5)
	equal(Camera.mode, "Cup", "during the results")
	game:finish()
end)

test("the whole match: every hole starts at the tee, the podium gives the camera back", function()
	local game = Game.launch({ seed = 5 })
	local ana, ben = game:join("Ana", PHONE), game:join("Ben", PHONE)
	local Camera
	local modes = {}
	for number = 1, 9 do
		check(
			game:runUntil(function()
				return game:state("HoleNumber") == number and game:state("Phase") == "Play" and ana:canShoot()
			end, 20),
			`hole {number}`
		)
		Camera = Camera or ana:controller("Camera")
		game:run(0.2)
		modes[Camera.mode] = true
		game:runUntil(function()
			for _, person in game.people do
				person:putt(1)
			end
			return game:state("Phase") ~= "Play"
		end, 90)
	end
	check(modes.Fly, "no flight over the holes")
	check(game:reach("Podium", 15), "no podium")
	game:run(9)
	equal(Camera.mode, "Show", "the winners stay in the picture on a phone")
	ben.client:tap(ben.client:findText("Walk around"))
	game:run(0.5)
	equal(ben:controller("Camera").mode, "Avatar", "walking around")
	equal(ben.client.workspace.CurrentCamera.CameraType.Name, "Custom", "Roblox's camera is back")
	check(game:reach("Play", 40), "no next match")
	game:run(1)
	for _, person in { ana, ben } do
		local mode = person:controller("Camera").mode
		check(mode == "Fly" or mode == "Play", `{person.name}: mode on the next course: {mode}`)
		local kind = person.client.workspace.CurrentCamera.CameraType.Name
		equal(kind, "Scriptable", `{person.name}: our camera is back`)
	end
	game:finish()
end)

local function library(person, name)
	return person:act(function(env)
		return env.require(env.game:GetService("Players").LocalPlayer.PlayerScripts.Client.Aim[name])
	end)
end

test("the line shows where the ball really goes, also past moving obstacles", function()
	for _, number in { 1, 6 } do
		local game, ana = player({ viewport = { 1280, 720 } }, { latency = 0, jitter = 0, loss = 0 })
		while game:state("HoleNumber") < number do
			local before = game:state("HoleSerial")
			ana:controller("State").act("Skip")
			game:runUntil(function()
				return game:state("HoleSerial") ~= before and ana:canShoot()
			end, 20)
		end
		game:run(1.3)
		local preview = library(ana, "Preview").new()
		local hole, ball = ana:hole(), ana:ball()
		local yaw, power = 0.17, 0.4
		preview:update(hole.world, ball, hole.sim.sim.clock, yaw, power, 0.6, 10)
		local path = preview.path
		check(path.count > 10 and path.total > 12, `a short line on hole {number}: {path.total} studs`)
		ana:shoot(Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)), power)
		local worst = 0
		for _ = 1, 90 do
			game:run(FRAME)
			local at = ana:ball().pos
			local closest = math.huge
			for i = 1, path.count do
				closest = math.min(closest, (path.points[i] + Vector3.new(0, 0.43, 0) - at).Magnitude)
			end
			local gone = (at - path.points[1]).Magnitude
			if gone < path.total * 0.5 then
				worst = math.max(worst, closest)
			end
		end
		check(worst < 0.45, `hole {number}: the ball leaves the line by {worst} studs`)
		game:finish()
	end
end)

test("the line stays inside the hole, however hard the shot", function()
	local game, ana = player({ viewport = { 1280, 720 } })
	local Preview = library(ana, "Preview")
	local hole, ball = ana:hole(), ana:ball()
	for step = 0, 23 do
		local preview = Preview.new()
		preview:update(hole.world, ball, hole.sim.sim.clock, math.rad(step * 15), 1, 1, 10)
		local path = preview.path
		check(path.count > 1, `no line at {step * 15} degrees`)
		for i = 1, path.count do
			check(
				path.points[i].Y < 3.5,
				`the line flies {path.points[i].Y} studs high at {step * 15} degrees`
			)
		end
	end
	game:finish()
end)

test("the line answers every frame and disappears after the shot", function()
	local game, ana = player({ viewport = { 1280, 720 } })
	local folder = ana.client.workspace:FindFirstChild("AimLine")
	local function visible()
		local count = 0
		for _, part in folder:GetChildren() do
			if part.Name == "Part" and part.Transparency < 1 then
				count += 1
			end
		end
		return count
	end
	equal(visible(), 0, "line before aiming")
	ana.client:mouseMove(640, 300)
	ana.client:mouseDown()
	drag(game, mouse(ana), 640, 300, 640, 420)
	game:run(0.4)
	check(visible() > 10, `only {visible()} parts of the line`)
	local first
	for _, part in folder:GetChildren() do
		if part.Name == "Part" and part.Transparency < 0.5 then
			first = first or part
		end
	end
	ana.client:mouseMove(760, 420)
	game:run(FRAME * 2)
	local way = first.Position - ana:hole().origin - ana:ball().pos
	check(yawOf(way) > 8, "the line does not follow the mouse")
	ana.client:mouseUp()
	game:run(1)
	equal(visible(), 0, "line after the shot")
	game:finish()
end)

test("others see where somebody aims, unless they switched it off", function()
	local game = Game.launch({ loss = 0 })
	local ana, ben = game:join("Ana"), game:join("Ben")
	game:runUntil(function()
		return ana:canShoot() and ben:canShoot() and ana:controller("Camera").mode == "Play"
	end, 8)
	local function beams()
		local count = 0
		for _, thing in ben.client.workspace.AimLine:GetDescendants() do
			count += if thing:IsA("Beam") and thing.Enabled then 1 else 0
		end
		return count
	end
	ana.client:mouseMove(640, 300)
	ana.client:mouseDown()
	drag(game, mouse(ana), 640, 300, 640, 420)
	game:run(0.6)
	equal(beams(), 1, "lines of others")
	ben:controller("Settings").set("otherAims", false)
	game:run(0.6)
	equal(beams(), 0, "lines of others after switching them off")
	ben:controller("Settings").set("otherAims", true)
	game:run(0.6)
	equal(beams(), 1, "lines of others again")
	ana.client:mouseUp()
	game:run(1)
	equal(beams(), 0, "lines after the shot")
	game:finish()
end)

test("a newcomer sees how to shoot, until the first shot", function()
	local game, ana = player(PHONE)
	local profile = game.server:exec(function(env)
		return env.require(env.game:GetService("ReplicatedStorage").Shared.Profile).new()
	end)
	local member = game.server.game:GetService("Players"):GetPlayers()[1]
	game:service("Channel").tell(member, "Profile", profile)
	game:run(1)
	local hand = ana.client.player.PlayerGui.Aim.Root.Guide
	equal(hand.Visible, false, "help too early")
	game:run(5.5)
	equal(hand.Visible, true, "no help after a while")
	local x, y = grab(ana, 1)
	drag(game, finger(ana, 1), x, y, x, y + 60)
	equal(hand.Visible, false, "help while the player tries it")
	ana.client:touchEnd(1)
	game:run(16)
	equal(hand.Visible, false, "help after the first shot")
	game:finish()
end)

test("the camera sees the ball: over a hill, inside a tunnel, past a rail", function()
	local game, ana = player({ viewport = { 1280, 720 } })
	local SightLine = library(ana, "SightLine")
	local shared = ana.client.game.ReplicatedStorage.Shared
	local function world(quads)
		return ana:act(function(env)
			local verts, tris = {}, {}
			for _, quad in quads do
				local base = #verts / 3
				for _, corner in quad do
					table.move(corner, 1, 3, #verts + 1, verts)
				end
				for _, triangle in { { 0, 1, 2 }, { 0, 2, 3 } } do
					for _, corner in triangle do
						table.insert(tris, base + corner + 1)
					end
					table.insert(tris, 1)
				end
			end
			local doc = table.clone(ana:hole().doc)
			doc.physics = table.clone(doc.physics)
			doc.physics.solids = {}
			doc.physics.verts, doc.physics.tris, doc.physics.surfaces = verts, tris, { "Turf" }
			return env.require(shared.Physics.World).new(env.require(shared.Physics.HoleData).parse(doc))
		end)
	end
	local floor = { { -6, 0, 20 }, { 6, 0, 20 }, { 6, 0, -20 }, { -6, 0, -20 } }
	local ball, eye = Vector3.new(0, 0.5, 0), Vector3.new(0, 7.5, 13)
	local free, rail = SightLine.trace(world({ floor }), ball, eye)
	equal(free, 1, "an open lane is free")
	equal(rail, false, "no rail on an open lane")
	-- a rail 1.5 studs high right behind the ball: its inner side
	free, rail = SightLine.trace(
		world({ floor, { { 6, 0, 0.6 }, { -6, 0, 0.6 }, { -6, 1.5, 0.6 }, { 6, 1.5, 0.6 } } }),
		ball,
		eye
	)
	equal(free, 1, "a low rail does not stop the camera")
	equal(rail, true, "the rail is noticed")
	-- a roof 3.5 studs above the floor
	free = SightLine.trace(
		world({ floor, { { -6, 3.5, -20 }, { 6, 3.5, -20 }, { 6, 3.5, 20 }, { -6, 3.5, 20 } } }),
		ball,
		eye
	)
	near(free, 3 / 7, 0.02, "a roof stops it")
	game:finish()
end)

test("others may script the camera, and get it wrong", function()
	local game, ana = player({ viewport = { 1280, 720 } })
	local Camera = ana:controller("Camera")
	ana:act(function(env)
		Camera.show(function(t)
			return env.CFrame.new(ana:hole().origin + Vector3.new(0, 30 + t, 0)), 50
		end, 1)
	end)
	game:run(0.9)
	equal(Camera.mode, "Show", "mode")
	check(ana.client.workspace.CurrentCamera.CFrame.Position.Y > 125, "not where the script wants it")
	game:run(1.5)
	equal(Camera.mode, "Play", "mode afterwards")
	ana:act(function()
		Camera.show(function()
			error("oops")
		end, 5)
	end)
	game:run(0.5)
	equal(Camera.mode, "Play", "mode after an error")
	ana:act(function()
		Camera.shake(0.6)
	end)
	game:run(FRAME * 3)
	local shaken = ana.client.workspace.CurrentCamera.CFrame.UpVector
	game:run(2)
	local still = ana.client.workspace.CurrentCamera.CFrame.UpVector
	check((shaken - still).Magnitude > 1e-4, "no shake")
	game:finish({ "oops" })
end)

test("right button turns with a locked cursor, the wheel zooms", function()
	local game, ana, shots = player({ viewport = { 1280, 720 } })
	local second = ana.client:exec(function(env)
		return env.Enum.UserInputType.MouseButton2
	end)
	local input = ana.client.game:GetService("UserInputService")
	local Camera = ana:controller("Camera")
	local yaw = Camera.yaw
	ana.client:mouseMove(640, 300)
	ana.client:mouseDown(second)
	equal(input.MouseBehavior.Name, "LockCurrentPosition", "cursor while turning")
	drag(game, mouse(ana), 640, 300, 740, 300)
	near(math.deg(yaw - Camera.yaw), 25, 0.2, "turned")
	ana.client:mouseUp(second)
	equal(input.MouseBehavior.Name, "Default", "cursor afterwards")
	local function distance()
		return (ana.client.workspace.CurrentCamera.CFrame.Position - ana:hole().origin - ana:ball().pos).Magnitude
	end
	local before = distance()
	ana.client:mouseWheel(3)
	game:run(0.5)
	check(distance() < before * 0.75, "the wheel does not come closer")
	ana.client:mouseWheel(-30)
	game:run(0.5)
	check(distance() < 43, "too far away")
	equal(#shots, 0, "shots")
	game:finish()
end)

test("settings: inverted pull, left-handed, sensitivity", function()
	local game, ana, shots = player(PHONE)
	local Settings, Controls, Camera =
		ana:controller("Settings"), ana:controller("Controls"), ana:controller("Camera")
	Settings.set("invert", true)
	local x, y = grab(ana, 1)
	drag(game, finger(ana, 1), x, y, x, y - 80)
	-- Full power is 42 % of the height, but it has to fit between the finger and the edge of the screen.
	local _, ballY = Camera.ballOnScreen()
	near(
		Controls.power,
		(80 - 8) / (math.min(392 * 0.42, ballY * 0.92) - 8),
		0.02,
		"power when pushing forward"
	)
	ana.client:touchEnd(1)
	game:run(FRAME * 2)
	equal(#shots, 1, "shots")
	near(shotAngle(ana), 0, 0.05, "an inverted push goes straight ahead")
	game:finish()

	game, ana = player(PHONE)
	Settings, Camera = ana:controller("Settings"), ana:controller("Camera")
	Settings.set("sensitivity", 2)
	local yaw = Camera.yaw
	ana.client:touchStart(1, 150, 200)
	drag(game, finger(ana, 1), 150, 200, 200, 200)
	near(math.deg(yaw - Camera.yaw), 35, 0.3, "twice as sensitive")
	ana.client:touchEnd(1)
	Settings.set("buttonMode", true)
	local function button()
		return ana.client:findText("Hit!").AbsolutePosition.X
	end
	x, y = grab(ana, 1)
	drag(game, finger(ana, 1), x, y, x, y + 60)
	ana.client:touchEnd(1)
	game:run(0.5)
	check(button() > 851 / 2, "the button belongs under the right thumb")
	Settings.set("leftHanded", true)
	game:run(0.5)
	check(button() < 851 / 2, "left-handed: the button belongs under the left thumb")
	game:finish()
end)

test("holding R puts the ball back, tapping it does not", function()
	local game, ana = player({ viewport = { 1280, 720 } })
	local R = ana.client:exec(function(env)
		return env.Enum.KeyCode.R
	end)
	ana:shoot(Vector3.new(-0.3, 0, -1).Unit, 0.25)
	game:run(0.8)
	ana.client:key(R)
	game:run(0.3)
	check(ana:ball().pos.Z < -2, "a tap put the ball back")
	ana.client:keyDown(R)
	game:run(0.7)
	ana.client:keyUp(R)
	check(ana:ball().pos.Z > -1, "holding R did not put the ball back")
	game:finish()
end)

test("aiming ends the free look, a click on a menu is no shot", function()
	local game, ana, shots = player({ viewport = { 1280, 720 } })
	local Camera, Controls = ana:controller("Camera"), ana:controller("Controls")
	Camera.free()
	game:run(0.5)
	equal(Camera.mode, "Free", "free look")
	Camera.free()
	game:run(1)
	equal(Camera.mode, "Play", "back")
	local cover = ana.client:exec(function(env)
		local screen = env.Instance.new("ScreenGui")
		local button = env.Instance.new("TextButton")
		button.Size = env.UDim2.fromScale(1, 1)
		button.Parent = screen
		screen.Parent = env.game:GetService("Players").LocalPlayer.PlayerGui
		return screen
	end)
	ana.client:mouseMove(640, 300)
	ana.client:mouseDown()
	drag(game, mouse(ana), 640, 300, 640, 420)
	equal(Controls.aiming, false, "aims through a menu")
	ana.client:mouseUp()
	cover:Destroy()
	game:run(0.5)
	equal(#shots, 0, "shots")
	game:finish()
end)

test("somebody who joins late sees the flight, and a touch ends it", function()
	local game = Game.launch({ seed = 6 })
	local ana = game:join("Ana")
	game:runUntil(function()
		return ana:canShoot()
	end, 8)
	game:run(8)
	local ben = game:join("Ben", PHONE)
	check(
		game:runUntil(function()
			return ben:canShoot()
		end, 8),
		"Ben cannot play"
	)
	game:run(0.7)
	equal(ben:controller("Camera").mode, "Fly", "somebody new does not know this hole")
	ben.client:tapAt(420, 200)
	game:run(0.1)
	equal(ben:controller("Camera").mode, "Play", "nobody has to wait for it")
	game:finish()
end)

test("nothing piles up from hole to hole", function()
	local game, ana = player({ viewport = { 1280, 720 } })
	local function count()
		local gui, line = ana.client.player.PlayerGui.Aim, ana.client.workspace.AimLine
		return #gui:GetDescendants() + #line:GetDescendants()
	end
	local first
	for number = 1, 5 do
		ana.client:mouseMove(640, 300)
		ana.client:mouseDown()
		drag(game, mouse(ana), 640, 300, 640, 420)
		game:run(0.3)
		ana.client:mouseDown(ana.client:exec(function(env)
			return env.Enum.UserInputType.MouseButton2
		end))
		ana.client:mouseUp()
		ana.client:mouseUp(ana.client:exec(function(env)
			return env.Enum.UserInputType.MouseButton2
		end))
		first = first or count()
		check(count() <= first, `{first} things on the first hole, {count()} on hole {number}`)
		local before = game:state("HoleSerial")
		ana:controller("State").act("Skip")
		game:runUntil(function()
			return game:state("HoleSerial") ~= before
				and ana:canShoot()
				and ana:controller("Camera").mode == "Play"
		end, 25)
		game:run(1)
	end
	game:finish()
end)

test("the camera follows without jerks and stays above the lane", function()
	local game, ana = player({ viewport = { 1280, 720 } })
	local eye = ana.client.workspace.CurrentCamera
	ana:shoot(Vector3.new(-0.3, 0, -1).Unit, 0.6)
	local before, speed = eye.CFrame.Position, nil
	for _ = 1, 240 do
		game:run(FRAME)
		local now = eye.CFrame.Position
		local step = (now - before).Magnitude
		check(step < 1.5, `the camera jumps {step} studs in a frame`)
		if speed then
			check(math.abs(step - speed) < 0.35, `the camera jerks: {speed} then {step} studs in a frame`)
		end
		before, speed = now, step
		check(now.Y - ana:hole().origin.Y > 0.5, "the camera is below the lane")
	end
	game:finish()
end)

test("the camera moves the same at 30, 60 and 144 frames per second", function()
	local places = {}
	for _, fps in { 30, 60, 144 } do
		local game = Game.launch({ jitter = 0, loss = 0 })
		local ana = game:join("Ana", { fps = fps, viewport = { 1280, 720 } })
		game:runUntil(function()
			return ana:canShoot() and ana:controller("Camera").mode == "Play"
		end, 8)
		game:run(1)
		ana:shoot(Vector3.new(0, 0, -1), 0.3)
		game:run(0.5)
		table.insert(
			places,
			ana.client.workspace.CurrentCamera.CFrame.Position - ana:hole().origin - ana:ball().pos
		)
		game:finish()
	end
	check((places[1] - places[2]).Magnitude < 1.2, `30 and 60 differ by {(places[1] - places[2]).Magnitude}`)
	check((places[3] - places[2]).Magnitude < 0.8, `144 and 60 differ by {(places[3] - places[2]).Magnitude}`)
end)

T.finish()
