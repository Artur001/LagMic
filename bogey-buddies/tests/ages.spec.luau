-- Every age: help levels, the aim preview, the helper's cards, captions, stamps and the ghost of the best round, in the
-- simulated engine. Run from the project root:
--   tools/test_place.sh && rosim tests/ages.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local test, check, equal = T.test, T.check, T.equal
local Vector3 = Game.Vector3

local PHONE = { viewport = { 851, 392 }, input = "Touch", safeArea = { left = 47, right = 47, bottom = 21 } }
local DESK = { viewport = { 1280, 720 }, input = "MouseAndKeyboard" }
local STILL = { latency = 0, jitter = 0, loss = 0 }

-- One player on the first tee, ready to hit.
local function start(options, launch)
	local game = Game.launch(launch or STILL)
	local ana = game:join("Ana", options)
	check(
		game:runUntil(function()
			return ana:canShoot()
		end, 30),
		"no ball"
	)
	game:run(1)
	return game, ana
end

local function set(person, name, value)
	person:act(function()
		person:controller("Settings").set(name, value)
	end)
end

local function aimPart(person, name)
	return person:act(function(env)
		return env.require(env.game:GetService("Players").LocalPlayer.PlayerScripts.Client.Aim[name])
	end)
end

local function pull(game, person, dx, dy)
	local size = person.client.workspace.CurrentCamera.ViewportSize
	local x, y = size.X / 2, size.Y / 2
	person.client:mouseMove(x, y)
	person.client:mouseDown()
	for step = 1, 12 do
		person.client:mouseMove(x + dx * step / 12, y + dy * step / 12)
		game:run(1 / 60)
	end
end

local function face(person)
	return person.client.workspace.AimLine.GhostBall.Face
end

test("the whole line ends where the ball ends", function()
	local game, ana = start(DESK)
	local Preview = aimPart(ana, "Preview")
	local hole = ana:hole()
	for _, shot in { { 0.12, 0.25 }, { -0.4, 0.5 }, { 0.9, 0.7 }, { 0, 0.9 } } do
		local yaw, power = shot[1], shot[2]
		local preview, ball = Preview.new(), ana:ball()
		preview:update(hole.world, ball, hole.sim.sim.clock, yaw, power, Preview.WHOLE, 10)
		local path = preview.path
		check(path.count > 2 and path.ending ~= "Cut", `no whole line for {power}`)
		local before = ana:mine("Strokes")
		check(ana:shoot(Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)), power), "cannot shoot")
		game:runUntil(function()
			local now = ana:ball()
			return ana:mine("Strokes") > before and (not now or now.ready or now.state ~= 1)
		end, 30)
		if path.ending == "Rest" then
			local off = (ana:ball().pos - path.stop).Magnitude
			check(off < 0.1, `power {power}: the ball stops {off} studs from the ghost`)
		elseif path.ending == "Sink" then
			game:run(1)
			equal(ana:mine("Status"), "Holed", "the ghost smiled")
			break
		end
		game:runUntil(function()
			return ana:canShoot()
		end, 20)
	end
	game:finish()
end)

test("lots of help: a ghost with a face and a glow at the power that drops", function()
	local game, ana = start(DESK)
	set(ana, "help", "big")
	game:run(0.2)
	pull(game, ana, 0, 60)
	game:run(1.5)
	local aim = ana.client.player.PlayerGui.Aim.Root
	check(face(ana).Enabled, "no ghost ball")
	check(aim.PowerGlow.Visible, "no glow on the ring")
	-- Pull until the lights have swollen, then let go: the first test hole is a straight one.
	local Controls = ana:controller("Controls")
	local size = ana.client.workspace.CurrentCamera.ViewportSize
	local smiled = false
	for y = 60, 250, 2 do
		ana.client:mouseMove(size.X / 2, size.Y / 2 + y)
		game:run(0.1)
		if face(ana):FindFirstChild("Smile", true).Visible then
			smiled = true
			break
		end
	end
	check(smiled, `the ghost never smiles, power {Controls.power}`)
	ana.client:mouseUp()
	check(
		game:runUntil(function()
			return ana:mine("Status") == "Holed"
		end, 15),
		"the ghost smiled, but the ball did not drop"
	)
	check(not face(ana).Enabled, "the ghost stays")
	game:finish()
end)

test("no help: only a short arrow, and a change waits for the next hole", function()
	local game, ana = start(DESK)
	set(ana, "help", "none")
	pull(game, ana, 0, 120)
	game:run(0.5)
	local tips, stitches = 0, 0
	for _, part in ana.client.workspace.AimLine:GetChildren() do
		if part.Name == "ArrowTip" and part.Transparency < 1 then
			tips += 1
		elseif part.Name == "Part" and part.Transparency < 1 then
			stitches += 1
		end
	end
	equal(tips, 2, "the point of the arrow")
	check(stitches <= 6, `{stitches} parts of a line`)
	check(not face(ana).Enabled, "a ghost ball without help")
	ana.client:mouseUp()
	game:runUntil(function()
		return ana:mine("Strokes") == 1 and ana:canShoot()
	end, 20)
	local Level = aimPart(ana, "PreviewLevel")
	set(ana, "help", "big")
	game:run(1)
	equal(Level.current, "none", "help changed in the middle of a hole")
	ana:controller("State").act("Skip")
	game:runUntil(function()
		return game:state("HoleNumber") == 2 and ana:canShoot()
	end, 30)
	equal(Level.current, "big", "help on the next hole")
	game:finish()
end)

-- Writes into a racer's record what the server would write at the end of a hole.
local function endHole(game, person, status, strokes)
	local id = person:controller("State").idOf(person:controller("State").me())
	local record = game:service("Racers").byId(id).record
	record:SetAttribute("Strokes", strokes)
	record:SetAttribute("Status", status)
	game:run(4)
end

local function card(person)
	local gui = person.client.player.PlayerGui:FindFirstChild("HelpCard")
	return if gui and gui.Enabled then gui else nil
end

local function skip(game, person)
	local serial = game:state("HoleSerial")
	person:controller("State").act("Skip")
	check(
		game:runUntil(function()
			return game:state("HoleSerial") ~= serial and person:canShoot()
		end, 30),
		"no next hole"
	)
end

test("the judge asks after a hard time and after three good holes", function()
	local game, ana = start(DESK)
	local Judge = ana:act(function(env)
		local client = env.game:GetService("Players").LocalPlayer.PlayerScripts.Client
		return env.require(client.Controllers.Helper.Judge)
	end)
	local judge = Judge.new()
	equal(Judge.hole(judge, "some", "Limit", 8, 3), "more", "out of strokes")
	judge = Judge.new()
	equal(Judge.hole(judge, "some", "Holed", 7, 3), nil, "one bad hole")
	equal(Judge.hole(judge, "some", "Holed", 3, 3), nil, "a good one")
	equal(Judge.hole(judge, "some", "Holed", 7, 3), nil, "not in a row")
	equal(Judge.hole(judge, "some", "Holed", 7, 3), "more", "twice in a row")
	judge = Judge.new()
	for hole = 1, 3 do
		equal(Judge.hole(judge, "big", "Holed", 3, 3), if hole == 3 then "less" else nil, `good hole {hole}`)
	end
	equal(Judge.hole(judge, "big", "Limit", 8, 3), nil, "has all the help already")
	equal(Judge.hole(judge, "some", "Skipped", 0, 3), nil, "skipped")
	check(Judge.mayAsk(judge, 1) and not Judge.mayAsk(judge, 2), "twice no is no")
	judge.asked = true
	check(not Judge.mayAsk(judge, 0), "once per match")
	game:finish()
end)

test("out of strokes: one card, yes gives help, no second card", function()
	for _, device in { DESK, PHONE } do
		local game, ana = start(device)
		endHole(game, ana, "Limit", 8)
		check(
			game:runUntil(function()
				return card(ana) ~= nil
			end, 20),
			"no card"
		)
		game:run(1)
		local gui = card(ana)
		local yes = gui:FindFirstChild("Yes", true)
		check(yes.AbsoluteSize.Y >= 48, `the button is only {yes.AbsoluteSize.Y} high`)
		ana.client:tap(yes)
		game:run(0.5)
		check(card(ana) == nil, "the card stays")
		equal(ana:controller("Settings").get("help"), "big", "help")
		game:finish()
	end
end)

test("the question can be read with the largest letters, whatever it says", function()
	for _, screen in { { 667, 375 }, { 844, 390 }, { 1194, 834 } } do
		for _, letters in { "Medium", "Largest" } do
			local game, ana = start({ viewport = screen, input = "Touch", preferredTextSize = letters })
			endHole(game, ana, "Limit", 8)
			game:runUntil(function()
				return card(ana) ~= nil
			end, 20)
			game:run(1)
			local question = card(ana):FindFirstChild("Question", true)
			local function isWhole(what)
				local yes = card(ana):FindFirstChild("Yes", true)
				local when = `{screen[1]} px, {letters}, {what}`
				check(question.TextFits, `{when}: "{question.Text}" is cut off`)
				check(
					question.AbsolutePosition.Y + question.TextBounds.Y <= yes.AbsolutePosition.Y,
					`{when}: a button lies on the question`
				)
				check(
					yes.AbsolutePosition.Y + yes.AbsoluteSize.Y <= screen[2] - 20,
					`{when}: no room for the button`
				)
			end
			isWhole("English")
			-- As long as it may get when Roblox translates it.
			question.Text =
				"Möchtest du ein bisschen Hilfe? Dann siehst du, wohin dein Ball rollt, bevor du ihn schlägst!"
			game:run(0.2)
			isWhole("German")
			game:finish()
		end
	end
end)

test("two times no is enough", function()
	local game, ana = start(DESK)
	set(ana, "refusals", 1)
	endHole(game, ana, "Limit", 8)
	game:runUntil(function()
		return card(ana) ~= nil
	end, 20)
	game:run(1)
	ana.client:tap(card(ana):FindFirstChild("No", true))
	game:run(0.5)
	equal(ana:controller("Settings").get("refusals"), 2, "refusals")
	equal(ana:controller("Settings").get("help"), "some", "help")
	game:finish()
end)

test("a new player who does nothing is asked, somebody who shoots is not", function()
	local game, ana = start(DESK)
	check(
		game:runUntil(function()
			return card(ana) ~= nil
		end, 30),
		"no card after a long look"
	)
	game:finish()
	game, ana = start(DESK)
	ana:shoot(Vector3.new(0, 0, -1), 0.1)
	game:run(28)
	check(card(ana) == nil, "asked although playing")
	game:finish()
end)

test("captions only when they are wanted, and a stamp for the bold line", function()
	local game, ana = start(DESK)
	local gui = ana.client.player.PlayerGui
	local Channel = game:service("Channel")
	Channel.tellAll("React", { id = 1, kind = "horn" })
	game:run(0.3)
	check(not gui:FindFirstChild("Captions"), "nobody asked for captions")
	set(ana, "captions", true)
	Channel.tellAll("React", { id = 1, kind = "horn" })
	Channel.tellAll("React", { id = 1, kind = "horn" })
	Channel.tellAll("React", { id = 99, kind = "clap" })
	game:run(0.3)
	equal(#gui.Captions.Root:GetChildren(), 3, "two signs and the scale")
	game:run(3)
	equal(#gui.Captions.Root:GetChildren(), 1, "the signs stay")
	endHole(game, ana, "Holed", 1)
	game:finish()
end)

test("the ghost rolls the best round again when the hole comes back", function()
	local game, ana = start(DESK)
	set(ana, "ghost", true)
	local id = ana:hole().id
	local function ghost()
		local part = ana.client.workspace:FindFirstChild("GhostOfBestRound")
		return if part and part.Transparency < 1 then part else nil
	end
	local function putt()
		check(
			game:runUntil(function()
				return ana:canShoot() and not ana:controller("Scores").isShown()
			end, 60),
			"no ball"
		)
		check(ana:putt(1), "cannot putt")
	end
	for _ = 1, 8 do
		putt()
		check(not ghost(), "a ghost in the first round")
		game:runUntil(function()
			return ana:mine("Status") == "Holed" or ana:canShoot()
		end, 20)
		if ana:mine("Status") == "Holed" then
			break
		end
	end
	for _ = 1, 60 do
		local serial = game:state("HoleSerial")
		ana:controller("State").act("Skip")
		game:runUntil(function()
			return game:state("HoleSerial") ~= serial and ana:canShoot()
		end, 60)
		if ana:hole() and ana:hole().id == id then
			break
		end
	end
	equal(ana:hole().id, id, "the first hole comes back")
	putt()
	check(
		game:runUntil(function()
			return ghost() ~= nil
		end, 3),
		"no ghost"
	)
	local from = ghost().Position
	game:run(0.3)
	check(ghost() and (ghost().Position - from).Magnitude > 0.5, "the ghost lies still")
	set(ana, "ghost", false)
	game:run(0.2)
	check(not ghost(), "the ghost stays although switched off")
	game:finish()
end)

-- Changes the saved progress of the player, who hears of it a moment later.
local function progress(game, change)
	local Data = game:service("Data")
	local player = game.server.game:GetService("Players"):GetPlayers()[1]
	check(
		game:runUntil(function()
			return Data.isLoaded(player)
		end, 20),
		"no progress"
	)
	Data.change(player, change)
	game:run(1)
end

-- How many golden stitches can be seen, and how far away from the line from the ball to `degrees` they lie at most.
local function stitches(ana, degrees)
	local ball = ana:hole().origin + ana:ball().pos
	local angle = math.rad(degrees)
	local ahead = Vector3.new(math.sin(angle), 0, -math.cos(angle))
	local seen, aside, reach = 0, 0, 0
	for _, part in ana.client.workspace.BoldLine:GetChildren() do
		if part.Material.Name == "Neon" and part.Transparency < 0.9 then
			local way = part.Position - ball
			seen += 1
			aside = math.max(aside, math.abs(way.X * ahead.Z - way.Z * ahead.X))
			reach = math.max(reach, way.X * ahead.X + way.Z * ahead.Z)
			check(math.abs(way.Y) < 0.6, `a stitch {way.Y} studs above the ball`)
		end
	end
	return seen, aside, reach
end

test("whoever knows a hole sees where its bold line begins, until the stamp is won", function()
	local game, ana = start(DESK)
	local function bold(line)
		ana:hole().doc.solver = { best = 1, ace = true, bold = line }
		progress(game, function(profile) -- so that everything looks at the hole again
			profile.stats.strokes = 20
		end)
	end
	local FAIR = { strokes = 1, heading = 5, power = 0.6 }
	progress(game, function(profile)
		profile.known.clover, profile.stamps.clover = nil, nil -- the tests before have been here
	end)
	bold(FAIR)
	equal(stitches(ana, 5), 0, "on a hole that is new")
	progress(game, function(profile)
		profile.known.clover = 1
	end)
	local seen, aside, reach = stitches(ana, 5)
	equal(seen, 10, "stitches")
	check(aside < 0.7, `{aside} studs beside the line`)
	check(reach > 6 and reach < 8, `{reach} studs long`)
	local notch = ana.client.player.PlayerGui.Aim.Root.PowerRing.Notch
	check(notch.Visible, "no notch on the ring")

	set(ana, "help", "big")
	game:run(1)
	equal(stitches(ana, 5), 0, "with a lot of help")
	set(ana, "help", "some")
	game:run(1)
	equal(stitches(ana, 5), 10, "with a little help again")
	bold({ strokes = 2 })
	equal(stitches(ana, 5), 0, "on a hole without a fair ace")
	bold(FAIR)
	equal(stitches(ana, 5), 10, "with one")
	progress(game, function(profile)
		profile.stamps.clover = 1
	end)
	equal(stitches(ana, 5), 0, "with the stamp")
	check(not notch.Visible, "a notch with the stamp")
	progress(game, function(profile)
		profile.stamps.clover = nil
	end)
	equal(stitches(ana, 5), 10, "before the shot")
	ana:putt()
	game:run(1)
	equal(stitches(ana, 5), 0, "after the first stroke")
	game:finish()
end)

test("no stitches in Party", function()
	local game = Game.launch(STILL)
	game.server:exec(function(env)
		env.require(env.game:GetService("ReplicatedStorage").Shared.Config).FIRST_MODE = "Party"
	end)
	local ana = game:join("Ana", DESK)
	check(
		game:runUntil(function()
			return ana:canShoot() and ana:controller("Camera").mode == "Play"
		end, 30),
		"no ball"
	)
	ana:hole().doc.solver = { bold = { strokes = 1, heading = 0, power = 0.6 } }
	progress(game, function(profile)
		profile.stats.strokes = 20
		profile.known.clover, profile.stamps.clover = 1, nil
	end)
	equal(game:state("Mode"), "Party")
	equal(stitches(ana, 0), 0)
	game:finish()
end)

test("runs and stamps", function()
	local game, ana = start(DESK)
	local Mastery = ana:act(function(env)
		return env.require(env.game:GetService("ReplicatedStorage").Shared.Mastery)
	end)
	equal(Mastery.target({ par = 3 }), 2, "unknown hole")
	equal(Mastery.target({ par = 4, solver = { best = 3, bold = { strokes = 3 } } }), 3, "solved hole")
	equal(
		Mastery.target({ par = 3, solver = { best = 1, ace = true, bold = { strokes = 2 } } }),
		2,
		"an ace that is only luck"
	)
	local profile = { stamps = {}, known = {} }
	check(not Mastery.knows(profile, "clover_3"), "knows a hole it has never seen")
	Mastery.learn(profile, "clover_3")
	check(Mastery.knows(profile, "clover_3") and not Mastery.has(profile, "clover_3"), "known, no stamp")
	check(
		Mastery.stamp(profile, "clover_9") and not Mastery.stamp(profile, "clover_9"),
		"a stamp counts once"
	)
	check(Mastery.stamp(profile, "clover_1") and not Mastery.stamp(profile, "clover_10"), "holes 1 to 9")
	equal(Mastery.count(profile, "clover"), 2, "stamps")
	check(Mastery.has(profile, "clover_1") and not Mastery.has(profile, "cove_1"), "which stamps")
	local function run(...)
		local hits = {}
		for _, tick in { ... } do
			table.insert(hits, { tick = tick })
		end
		return { hits = hits }
	end
	check(Mastery.better(run(100, 900), nil), "the first round")
	check(Mastery.better(run(500), run(100, 200)), "fewer hits")
	check(not Mastery.better(run(1, 2, 3), run(100, 900)), "more hits")
	check(Mastery.better(run(1000, 1500), run(100, 900)), "faster")
	game:finish()
end)

test("signs next to names, and one tap on the score card changes the help", function()
	local game, ana = start(DESK)
	local ben = game:join("Ben", PHONE)
	game:runUntil(function()
		return ben:canShoot()
	end, 30)
	set(ben, "help", "big")
	game:run(2)
	local function signs()
		local count = 0
		for _, part in ana.client.workspace:GetDescendants() do
			count += if part.Name == "HelpMark" then 1 else 0
		end
		for _, gui in ana.client.player.PlayerGui:GetDescendants() do
			count += if gui.Name == "HelpMark" and not gui:FindFirstAncestor("Scores") then 1 else 0
		end
		return count
	end
	check(signs() >= 1, "no mitten at Ben's name")
	set(ben, "help", "some")
	game:run(2)
	equal(signs(), 0, "the mitten stays")
	ana:act(function()
		ana:controller("Scores").show()
	end)
	game:run(1)
	local button = ana.client.player.PlayerGui:FindFirstChild("HelpLevel", true)
	check(button and button.AbsoluteSize.Y >= 40, "no button for the help level")
	ana.client:tap(button)
	game:run(0.5)
	equal(ana:controller("Settings").get("help"), "big", "help after one tap")
	game:finish()
end)

test("a child with lots of help keeps up with a casual adult", function()
	local Players = load("tests/ages_players.luau")
	local child, alone, adult, holes = 0, 0, 0, 9
	for index = 1, holes do
		local hole = Players.load(host.jsonDecode(host.readFile(`tests/content/holes/clover_{index}.json`)))
		child += (Players.play(hole, "child", "big", 6))
		alone += (Players.play(hole, "child", "none", 6))
		adult += (Players.play(hole, "casual", "some", 6))
	end
	check(child < alone, `help does not help: {child / holes} strokes, without it {alone / holes}`)
	check(child - adult <= 1.5 * holes, `child {child / holes}, adult {adult / holes} strokes per hole`)
end)

T.finish()
