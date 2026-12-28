-- Every kind of device plays: phone, tablet, computer, TV with a gamepad, headset; also with a bad connection.
-- Run from the project root: tools/test_place.sh && rosim tests/platforms.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local test, check, equal = T.test, T.check, T.equal

local FRAME = 1 / 60
local SMALL = { input = "Touch", viewport = { 667, 375 } }
local NOTCH = { input = "Touch", viewport = { 851, 392 }, safeArea = { left = 47, right = 47, bottom = 21 } }
local TABLET = { input = "Touch", viewport = { 1180, 820 } }
local COMPUTER = { input = "MouseAndKeyboard", viewport = { 1280, 720 } }
local TV = { input = "Gamepad", viewport = { 1920, 1080 }, tenFoot = true }
local HEADSET = { input = "Gamepad", viewport = { 1280, 720 }, vr = true }

local function near(got, want, tolerance, what)
	check(math.abs(got - want) <= tolerance, `{what}: got {got}, wanted {want}`)
end

local function keys(person)
	return person:act(function(env)
		return env.Enum.KeyCode
	end)
end

local function device(person)
	return person:act(function(env)
		return env.require(env.game:GetService("Players").LocalPlayer.PlayerScripts.Client.Device)
	end)
end

local function gui(person, name)
	return person.client.player.PlayerGui:FindFirstChild(name, true)
end

local function ready(game, person)
	check(
		game:runUntil(function()
			return person:canShoot() and person:controller("Camera").mode == "Play"
		end, 12),
		`{person.name} cannot play`
	)
	game:run(0.6)
end

local function alone(options, launch)
	local game = Game.launch(launch)
	local ana = game:join("Ana", options)
	ready(game, ana)
	return game, ana
end

-- A shot as a person makes it on this device. Gentle, so that nobody is done with the hole at once.
local WAYS = {}

function WAYS.Touch(game, person)
	local client = person.client
	local x, y = person:ballAt()
	client:touchStart(1, x, y)
	for step = 1, 10 do
		client:touchMove(1, x, y + step * 3.5)
		game:run(FRAME)
	end
	game:run(0.2)
	client:touchEnd(1)
end

function WAYS.Keys(game, person)
	local client, K = person.client, keys(person)
	client:keyDown(K.Space)
	game:run(0.6)
	client:keyUp(K.Space)
end

function WAYS.Gamepad(game, person)
	local client, K = person.client, keys(person)
	client:gamepad(K.ButtonA, true)
	client:stick(K.Thumbstick1, 0, -0.4)
	game:run(0.4)
	client:gamepad(K.ButtonA, false)
	client:stick(K.Thumbstick1, 0, 0)
end

local function strokes(person)
	return person:mine("Strokes") or 0
end

local function hit(game, person, way)
	local before = strokes(person)
	WAYS[way](game, person)
	game:run(0.8)
	equal(strokes(person), before + 1, `strokes of {person.name} after a shot by {way}`)
end

-- Anything of the interface that a person on this device could not see, read or reach.
local function layout(person, what)
	local finger = person.client.options.input == "Touch"
	for _, problem in person.client:checkLayout() do
		-- Shades reach behind the top bar on purpose, windows cover what is behind them, a mouse hits small things.
		local known = problem.kind == "covered" or (problem.kind == "small" and not finger)
		if not known and not string.find(problem.path or "", "Shade") then
			error(`{person.name}, {what}: {problem.kind}: {problem.message}`, 0)
		end
	end
end

test("knows the device and follows when another one is taken", function()
	local wanted = {
		{ SMALL, "Phone", "Touch" },
		{ NOTCH, "Phone", "Touch" },
		{ TABLET, "Tablet", "Touch" },
		{ COMPUTER, "Computer", "Mouse" },
		{ TV, "TV", "Gamepad" },
		{ HEADSET, "Headset", "Gamepad" },
	}
	local game = Game.launch()
	local people = {}
	for index, entry in wanted do
		people[index] = game:join(`P{index}`, entry[1])
	end
	game:run(6)
	for index, entry in wanted do
		local found = device(people[index])
		equal(found.screen, entry[2], `screen of {index}`)
		equal(found.input, entry[3], `input of {index}`)
	end
	game:finish()
end)

-- The camera draws behind a notch as well, but ViewportSize ends there: what lies on the picture must not move with it.
test("whatever is cut out of a phone, ring, grab point and sign lie at the ball and the cup", function()
	local phones = {
		{ left = 47, right = 47, bottom = 21 },
		{ left = 62, right = 62, bottom = 21 },
		{ left = 40 }, -- a hole for the camera on one side
		{ right = 40, bottom = 16 },
		{},
	}
	local game = Game.launch()
	local people = {}
	for index, safe in phones do
		people[index] = game:join(`P{index}`, { input = "Touch", viewport = { 851, 392 }, safeArea = safe })
	end
	for index, person in people do
		ready(game, person)
		local hole, Camera = person:hole(), person:controller("Camera")
		local radius = select(3, Camera.ballOnScreen())
		local seen = person:act(function(env)
			local track = hole.sim.tracks[hole.sim.me]
			local real = env.workspace.CurrentCamera
			local corner = env.game:GetService("GuiService"):GetInsetArea(env.Enum.ScreenInsets.None).Min
			local x, y = Camera.ballOnScreen()
			local cupX, cupY = Camera.project(hole.origin + hole.data.cupPos)
			local ring =
				env.game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild("PowerRing", true)
			return {
				ball = real:WorldToScreenPoint(hole.origin + track.pos),
				edge = real:WorldToScreenPoint(
					hole.origin + track.pos + real.CFrame.RightVector * 0.5 -- the radius of a ball
				),
				cup = real:WorldToScreenPoint(hole.origin + hole.data.cupPos),
				grab = env.Vector2.new(x, y),
				ring = ring.AbsolutePosition + ring.AbsoluteSize / 2,
				sign = env.Vector2.new(cupX, cupY) + corner,
			}
		end)
		for name, pair in
			{
				grab = { seen.grab, seen.ball },
				ring = { seen.ring, seen.ball },
				sign = { seen.sign, seen.cup },
			}
		do
			near(pair[1].X, pair[2].X, 1.5, `phone {index}, {name}, to the right`)
			near(pair[1].Y, pair[2].Y, 1.5, `phone {index}, {name}, down`)
		end
		near(radius, seen.edge.X - seen.ball.X, 0.5, `phone {index}, size of the ball`)
	end
	game:finish()
end)

test("a whole match: everybody plays, reacts, opens the shop and votes with what they have", function()
	local game = Game.launch()
	game.server:exec(function(env)
		env.require(env.game:GetService("ReplicatedStorage").Shared.Config).HOLES_PER_MATCH = 3
	end)
	local people = {
		{ person = game:join("Small", SMALL), way = "Touch" },
		{ person = game:join("Tablet", TABLET), way = "Touch" },
		{ person = game:join("Computer", COMPUTER), way = "Keys" },
		{ person = game:join("Tv", TV), way = "Gamepad" },
		{ person = game:join("Headset", HEADSET), way = "Gamepad" },
	}
	for _, entry in people do
		ready(game, entry.person)
	end
	for _, entry in people do
		layout(entry.person, "ready")
		if entry.person:canShoot() then
			hit(game, entry.person, entry.way)
		end
	end

	-- The menu and the shop.
	local function press(entry, key, pad, name)
		local person = entry.person
		local K = keys(person)
		if entry.way == "Touch" then
			person.client:tap(gui(person, name))
		elseif entry.way == "Keys" then
			person.client:key(K[key])
		else
			person.client:gamepad(K[pad])
		end
		game:run(0.8)
	end
	for _, entry in people do
		local person = entry.person
		press(entry, "M", "DPadDown", "Menu")
		check(person:controller("Menu").isOpen(), `{person.name} cannot open the menu`)
		layout(person, "menu")
		person:act(function()
			person:controller("Menu").open("Shop")
		end)
		game:run(0.6)
		layout(person, "shop")
		if entry.way == "Gamepad" then
			check(
				person:act(function(env)
					return env.game:GetService("GuiService").SelectedObject ~= nil
				end),
				`{person.name}: nothing selected in the menu`
			)
			person.client:gamepad(keys(person).ButtonB)
		elseif entry.way == "Keys" then
			person.client:key(keys(person).M)
		else
			person.client:tap(gui(person, "Close"))
		end
		game:run(0.8)
		check(not person:controller("Menu").isOpen(), `{person.name} cannot close the menu`)
	end

	for _ = 1, 300 do
		if game:state("Phase") == "Podium" then
			break
		end
		for _, entry in people do
			entry.person:putt()
		end
		game:run(1)
	end
	equal(game:state("Phase"), "Podium", "phase")
	check(
		game:runUntil(function()
			return game:state("Voting") == true
		end, 10),
		"no vote"
	)
	game:run(4) -- the cards slide in after the winner
	for _, entry in people do
		local person, K = entry.person, keys(entry.person)
		layout(person, "vote")
		local votes = 0
		local stop = person:act(function(env)
			local Remotes = person:controller("State")
			local act = Remotes.act
			Remotes.act = function(name, ...)
				if name == "Vote" then
					votes += 1
				end
				return act(name, ...)
			end
			return function()
				Remotes.act = act
			end
		end)
		if entry.way == "Touch" then
			local cards = gui(person, "Cards")
			for _, card in cards:GetChildren() do
				if card:IsA("GuiButton") then
					person.client:tap(card)
					break
				end
			end
		elseif entry.way == "Keys" then
			person.client:key(K.One)
		else
			person.client:gamepad(K.ButtonA)
		end
		game:run(0.3)
		person:act(stop)
		equal(votes, 1, `votes of {person.name}`)
	end
	game:finish()
end)

test("a keyboard and a gamepad attached to a tablet in the middle of a match", function()
	local game, ana = alone(TABLET)
	local found, K = device(ana), keys(ana)
	hit(game, ana, "Touch")
	ready(game, ana)
	local hint = gui(ana, "Hint")
	ana.client:attach("Keyboard")
	ana.client:key(K.A)
	game:run(0.3)
	equal(found.input, "Mouse", "input after a key")
	ready(game, ana)
	hit(game, ana, "Keys")
	ready(game, ana)
	ana.client:attach("Gamepad")
	ana.client:gamepad(K.ButtonL1)
	game:run(0.3)
	equal(found.input, "Gamepad", "input after a gamepad button")
	ready(game, ana)
	hit(game, ana, "Gamepad")
	ready(game, ana)
	ana.client:touchStart(1, 20, 700)
	ana.client:touchEnd(1)
	game:run(0.3)
	equal(found.input, "Touch", "input after a touch")
	for _, part in hint:GetChildren() do
		check(not part.Visible, "a key is shown to a finger")
	end
	game:finish()
end)

test("trackpad: Shift turns the view without a right button", function()
	local game, ana = alone(COMPUTER)
	local K, Camera = keys(ana), ana:controller("Camera")
	ana.client:mouseMove(600, 300)
	game:run(FRAME)
	local before = Camera.yaw
	ana.client:keyDown(K.LeftShift)
	game:run(FRAME)
	for step = 1, 10 do
		ana.client:mouseMove(600 + step * 12, 300)
		game:run(FRAME)
	end
	ana.client:keyUp(K.LeftShift)
	game:run(0.2)
	check(math.abs(Camera.yaw - before) > math.rad(10), "the view did not turn")
	equal(strokes(ana), 0, "strokes")
	local turned = Camera.yaw
	ana.client:mouseMove(300, 300)
	game:run(0.2)
	near(Camera.yaw, turned, 0.001, "view after Shift")
	game:finish()
end)

test("keys alone: hold for more power, take it back, put the ball back only when held", function()
	local game, ana = alone(COMPUTER)
	local K, Controls = keys(ana), ana:controller("Controls")
	ana.client:keyDown(K.Space)
	game:run(0.6)
	local little = Controls.power
	game:run(0.6)
	check(little > 0 and Controls.power > little, "the power does not grow")
	ana.client:keyDown(K.S)
	game:run(3)
	ana.client:keyUp(K.S)
	ana.client:keyUp(K.Space)
	game:run(0.5)
	equal(strokes(ana), 0, "strokes after taking all power away")
	hit(game, ana, "Keys")
	ready(game, ana)
	local place = ana:ball().pos
	ana.client:key(K.R)
	game:run(1)
	check((ana:ball().pos - place).Magnitude < 0.1, "one short press moved the ball")
	game:finish()
end)

-- The part of the screen that something covers, with everything in it that can be seen.
local function boundsOf(object)
	local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
	local function visit(part)
		if not part:IsA("GuiObject") or not part.Visible then
			return
		end
		if part.BackgroundTransparency < 1 then
			local at, size = part.AbsolutePosition, part.AbsoluteSize
			left, top = math.min(left, at.X), math.min(top, at.Y)
			right, bottom = math.max(right, at.X + size.X), math.max(bottom, at.Y + size.Y)
		end
		for _, child in part:GetChildren() do
			visit(child)
		end
	end
	visit(object)
	return left, top, right, bottom
end

local function overlap(a, b)
	local left, top, right, bottom = boundsOf(a)
	local left2, top2, right2, bottom2 = boundsOf(b)
	return left < right2 and right > left2 and top < bottom2 and bottom > top2
end

test("the guide never lies over its own words, and its words not under a button", function()
	local people = {
		Small = { { input = "Touch", viewport = { 667, 375 } }, "Touch the ball" },
		Notch = {
			{ input = "Touch", viewport = { 851, 392 }, safeArea = { left = 47, right = 47, bottom = 21 } },
			"Touch the ball",
		},
		Tablet = { { input = "Touch", viewport = { 1180, 820 } }, "Touch the ball" },
		Computer = { COMPUTER, "Hold the mouse button" },
		Keys = { COMPUTER, "Hold the space bar" },
		Television = { TV, "Hold A or L2" },
		OneHand = { TV, "Turn with the right stick" },
	}
	for name, person in people do
		local game, ana = alone(person[1])
		local gui = ana.client.player.PlayerGui
		if name == "Keys" then
			ana.client:key(keys(ana).Left)
		elseif name == "Computer" then
			ana.client:mouseMove(300, 300)
			ana.client:mouseMove(340, 340)
		elseif name == "OneHand" then
			ana:act(function()
				ana:controller("Settings").set("buttonMode", true)
			end)
		end
		local guide = gui.Aim.Root.Guide
		check(
			game:runUntil(function()
				return guide.Visible
			end, 8),
			`{name}: no guide`
		)
		game:run(0.3)
		local words = guide.Sign
		check(string.find(words.Text, person[2], 1, true), `{name}: "{words.Text}"`)
		for _ = 1, 24 do
			for _, part in guide:GetChildren() do
				check(part == words or not overlap(part, words), `{name}: the picture lies over the words`)
			end
			for _, screen in { gui.HudTop.Root, gui.Hud.Root } do
				for _, part in screen:GetChildren() do
					check(
						not part:IsA("GuiObject") or not overlap(part, words),
						`{name}: {part.Name} lies over the words`
					)
				end
			end
			game:run(0.13)
		end
		game:finish()
	end
end)

test("TV: larger, away from the edge, with the buttons of the gamepad", function()
	local game, ana = alone(TV)
	local display = ana:act(function(env)
		return env.require(env.game:GetService("Players").LocalPlayer.PlayerScripts.Client.UI.Kit).display
	end)
	check(display.factor >= 1.35, `interface only {display.factor} times as large`)
	local hud = ana.client.player.PlayerGui.Hud.Root
	near(hud.AbsolutePosition.X, 1920 * 0.05, 1, "left margin")
	near(hud.AbsoluteSize.X, 1920 * 0.9, 2, "width")
	local shown = 0
	for _, part in ana.client.player.PlayerGui:GetDescendants() do
		if part.Name == "Hint" and part:FindFirstChildOfClass("ImageLabel").Visible then
			shown += 1
		end
	end
	check(shown >= 4, `{shown} buttons shown`)
	equal(ana.client.game:GetService("TextChatService").ChatWindowConfiguration.Enabled, false, "chat window")
	game:finish()
end)

test("headset: the view stands while the ball rolls and never tilts", function()
	local game, ana = alone(HEADSET)
	local camera = ana.client.workspace.CurrentCamera
	near(camera.HeadScale, 8, 0.01, "size of the toy")
	equal(camera.FieldOfView, 70, "field of view")
	hit(game, ana, "Gamepad")
	local moves = 0
	local last = camera.CFrame
	for _ = 1, 60 * 6 do
		game:run(FRAME)
		local now = camera.CFrame
		near(now.UpVector.Y, 1, 0.0001, "tilt")
		local step = (now.Position - last.Position).Magnitude
		if step > 0.001 then
			moves += 1
		end
		last = now
	end
	check(moves <= 3, `the view moved {moves} times in 6 seconds`)
	ready(game, ana)
	local K, Camera = keys(ana), ana:controller("Camera")
	local before = Camera.yaw
	ana.client:stick(K.Thumbstick2, 1, 0)
	game:run(0.5)
	ana.client:stick(K.Thumbstick2, 0, 0)
	game:run(0.3)
	near(math.abs(math.deg(Camera.yaw - before)), 30, 0.5, "one step of turning")
	game:finish()
end)

test("headset: a hand pulls back like a finger does", function()
	local game, ana = alone(HEADSET)
	local K = keys(ana)
	local C = ana:act(function(env)
		return env.CFrame
	end)
	ana.client:moveVr("RightHand", C.new(0.3, 1.2, -0.4))
	game:run(0.1)
	ana.client:gamepad(K.ButtonA, true)
	game:run(0.1)
	for step = 1, 10 do
		ana.client:moveVr("RightHand", C.new(0.3, 1.2, -0.4 + step * 0.08))
		game:run(FRAME)
	end
	game:run(0.1)
	check(ana:controller("Controls").power > 0.2, "the hand gives no power")
	ana.client:gamepad(K.ButtonA, false)
	game:run(0.8)
	equal(strokes(ana), 1, "strokes")
	game:finish()
end)

test("weak phone: at most two holes stand, and nothing piles up", function()
	local game = Game.launch()
	local ana = game:join("Ana", SMALL)
	local ben = game:join("Ben")
	ready(game, ana)
	local most, first, last = 0, nil, nil
	local seen = 0
	for _ = 1, 150 do
		ana:putt()
		ben:putt()
		game:run(1)
		local number = game:state("HoleNumber")
		if number and number ~= seen and ana:canShoot() then
			seen = number
			last = #ana.client.player.PlayerGui:GetDescendants()
			first = first or last
		end
		local holes = 0
		for _, child in ana.client.workspace:GetChildren() do
			if child:IsA("Model") and string.match(child.Name, "^%l+_%d+$") then
				holes += 1
			end
		end
		most = math.max(most, holes)
		if game:state("Phase") == "Podium" then
			break
		end
	end
	check(seen >= 3, "the match did not go on")
	check(most >= 1 and most <= 2, `{most} holes at the same time`)
	check(last < first * 1.35 + 60, `the interface grew from {first} to {last} parts`)
	game:finish()
end)

-- From now on the device draws so many frames.
local function framesPerSecond(game, person, rate)
	local client = person.client
	client.firstFrame = game.session.now - client.frames / rate
	client.frameRate = rate
end

test(
	"the picture gets simpler when frames take too long, but not while the window is in the background",
	function()
		local game, ana = alone(COMPUTER)
		local function level()
			return ana.client:exec(function(env)
				return env.require(env.game:GetService("Players").LocalPlayer.PlayerScripts.Client.Quality).level
			end)
		end
		equal(level(), 3, "at first")
		ana.client:setWindowFocus(false)
		framesPerSecond(game, ana, 15)
		game:run(40)
		equal(level(), 3, "after 40 seconds in another window")
		framesPerSecond(game, ana, 60)
		ana.client:setWindowFocus(true)
		game:run(15)
		equal(level(), 3, "back again")
		framesPerSecond(game, ana, 30)
		game:run(15)
		equal(level(), 3, "a device that saves its battery with 30 frames")
		framesPerSecond(game, ana, 18)
		game:run(13)
		equal(level(), 2, "a device that struggles")
		game:finish()
	end
)

test("slow line: every shot counts once, and a calm sign comes and goes", function()
	local game, ana = alone({ input = "Touch", viewport = { 851, 392 }, latency = 0.3 }, { loss = 0.08 })
	hit(game, ana, "Touch")
	game:run(4)
	local sign = gui(ana, "Slow")
	check(sign and sign.Visible, "nobody says that the connection is slow")
	layout(ana, "slow connection")
	ready(game, ana)
	hit(game, ana, "Touch")
	ana.client.options.latency = 0.05
	check(
		game:runUntil(function()
			return not sign.Visible
		end, 15),
		"the sign stays"
	)
	game:finish()
end)

test("three seconds without a connection, and a phone that slept for a minute", function()
	local game = Game.launch()
	local ana, ben = game:join("Ana", SMALL), game:join("Ben")
	ready(game, ana)
	ana.client.options.latency = 3
	WAYS.Touch(game, ana)
	game:run(3)
	ana.client.options.latency = 0.05
	game:run(5)
	equal(strokes(ana), 1, "strokes after the gap")
	ready(game, ana)
	-- Asleep: the phone draws nothing and answers nothing, the match goes on.
	ana.client.firstFrame += 60
	ana.client.nextFrame += 60
	for _ = 1, 60 do
		ben:putt()
		game:run(1)
	end
	local before = game:state("HoleNumber")
	game:run(2)
	equal(ana:state("HoleNumber"), before, "hole after waking up")
	check(
		game:runUntil(function()
			return ana:canShoot() or game:state("Phase") == "Podium"
		end, 90),
		"the phone never gets back into the match"
	)
	if ana:canShoot() then
		ready(game, ana)
		hit(game, ana, "Touch")
	end
	game:finish()
end)

T.finish()
