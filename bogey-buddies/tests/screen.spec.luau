-- What the player sees: HUD, score card, podium and messages, in the simulated engine. Run from the project root:
--   tools/test_place.sh && rosim tests/screen.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local test, check, equal = T.test, T.check, T.equal

local SCREENS = {
	phone = { viewport = { 812, 375 }, input = "Touch", safeArea = { left = 50, right = 50, bottom = 21 } }, -- small, with a notch
	tablet = { viewport = { 1194, 834 }, input = "Touch" },
	desk = { viewport = { 1366, 768 }, input = "MouseAndKeyboard" },
	tv = { viewport = { 1920, 1080 }, input = "Gamepad" },
}
local LONG = "Benjamin the Magnificent"
local NAMES =
	{ "Ada", "Bartholomew the Brave", "Chi", "Dimitri", "Eva_2013", "Finn", "Greta", "Hugo", "Ida", "Jonas" }

local function match(game)
	return game.server.game.ReplicatedStorage.Match
end

local function record(game, person)
	for _, racer in match(game).Racers:GetChildren() do
		if racer:GetAttribute("UserId") == person.userId then
			return racer
		end
	end
	return error(`{person.name} has no record`)
end

-- Something on the screen by its name, nil when it is not there or hidden.
local function find(person, screen, name)
	return person.client:exec(function(env)
		local gui = env.game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild(screen)
		local object = gui and gui.Enabled and gui:FindFirstChild(name, true)
		local parent = object
		while parent and parent:IsA("GuiObject") do
			if not parent.Visible then
				return nil
			end
			parent = parent.Parent
		end
		return object
	end)
end

local function reads(person, text)
	return person.client:findText(text) ~= nil
end

local function code(person)
	return person.client:exec(function(env)
		return env.Enum.KeyCode
	end)
end

-- Racers without a player, as bots are.
local function crowd(game, count)
	game.server:exec(function(env)
		local Racers = env.require(env.game:GetService("ServerScriptService").Server.Services.Racers)
		for index = 1, count do
			Racers.add(nil, NAMES[index])
		end
	end)
end

-- Score cards for everybody up to this hole; the first record is the best.
local function fillCards(game, holes, count)
	for place, racer in match(game).Racers:GetChildren() do
		local fields = {}
		for hole = 1, count do
			local strokes = 1 + (place + hole) % 5
			table.insert(
				fields,
				if hole > holes then "-" elseif hole == 3 then "T4:4" else `H{strokes}:{strokes}`
			)
		end
		racer:SetAttribute("Card", table.concat(fields, ","))
		racer:SetAttribute("Total", 10 + place)
		racer:SetAttribute("ToPar", place - 4)
		racer:SetAttribute("Place", place)
	end
end

local function tell(game, name, payload)
	local Channel = game:service("Channel")
	game.server:exec(function(env)
		for _, player in env.game:GetService("Players"):GetPlayers() do
			Channel.tell(player, name, payload)
		end
	end)
end

local function openPodium(game, voting)
	local state = match(game)
	state:SetAttribute("NextHoleId", "")
	state:SetAttribute("Winner", 0)
	state:SetAttribute("Voting", voting)
	for index, course in { "frost", "cove", "manor" } do
		state:SetAttribute(`Card{index}Course`, course)
		state:SetAttribute(`Card{index}Mode`, ({ "Party", "Classic", "Rush" })[index])
	end
	state:SetAttribute("PhaseEnds", game.server.game.Workspace:GetServerTimeNow() + 22)
	state:SetAttribute("Phase", "Podium")
end

-- Nothing of ours may be cut off, buried or too small to hit. Long names end in "…"; the checker measures
-- them in full, so what it says about those does not count.
local function layoutIsFine(person, moment)
	for _, problem in person.client:checkLayout() do
		-- The space around the card, where a tap closes it.
		local meant = string.find(`{problem.path} {problem.message}`, "Scores.Root.Sheet.Outside", 1, true)
		local hand = string.find(problem.path, "Aim.Root.Guide.", 1, true) -- reaches in from below, like a real one
		local cutName = problem.kind == "overlap" and string.find(problem.message, "the ", 1, true)
		check(meant or hand or cutName, `{moment}, {person.name}: {problem.kind}: {problem.message}`)
	end
end

local function putAll(game, seconds, done)
	for _ = 1, seconds * 4 do
		for _, person in game.people do
			person:putt(0.97)
		end
		game:run(0.25)
		if done() then
			return true
		end
	end
	return false
end

test("a hole from the card to the result, on every kind of device", function()
	local game = Game.launch({ seed = 3 })
	local ana, ben = game:join("Ana", SCREENS.phone), game:join(LONG, SCREENS.desk)
	local cem, dora = game:join("Cem", SCREENS.tablet), game:join("Dora", SCREENS.tv)
	check(
		game:runUntil(function()
			return ana:canShoot() and dora:canShoot()
		end, 8),
		"nobody can play"
	)
	game:run(0.5)
	for _, person in game.people do
		equal(person:controller("Camera").mode, "Fly", `{person.name}: camera`)
		local card = find(person, "HudNews", "HoleIntro")
		local height = person.client:exec(function(env)
			return env.workspace.CurrentCamera.ViewportSize.Y
		end)
		check(card and card.AbsolutePosition.Y > height * 0.5, `{person.name}: the title hides the scenery`)
		for screen, name in { HudTop = "HoleName", Hud = "Ranking" } do
			check(not find(person, screen, name), `{person.name}: {name} disturbs the flight`)
		end
	end

	-- Whoever is in a hurry ends the flight, for everybody else it ends by itself.
	ana.client:touchStart(1, 425, 120)
	game:run(0.05)
	ana.client:touchEnd(1)
	game:run(0.4)
	check(find(ana, "HudTop", "HoleName") and not find(ben, "HudTop", "HoleName"), "Ana's tap")
	check(not ana:controller("Hud").announcing(), "the card of the hole is in the way")
	game:run(3)
	for _, person in game.people do
		equal(person:controller("Camera").mode, "Play", `{person.name}: camera after the flight`)
		local strip = find(person, "HudTop", "Status")
		check(strip and strip.BackgroundTransparency < 0.01, `{person.name} sees no strip, or a pale one`)
		check(find(person, "Hud", "Ranking"), `{person.name} sees no ranking`)
		check(not find(person, "HudNews", "HoleIntro"), `{person.name}: the title stays`)
		layoutIsFine(person, "start")
	end

	-- The first touch of the ball makes everything pale.
	ana.client:touchStart(1, 425, 260)
	game:run(0.1)
	ana.client:touchMove(1, 425, 320)
	game:run(0.5)
	check(ana:controller("Hud").calm, "the screen does not step back while aiming")
	ana.client:touchMove(1, 425, 260)
	ana.client:touchEnd(1)
	game:run(0.3)
	check(not ana:controller("Hud").calm, "the screen stays pale")

	-- The result comes with the word of the server, not earlier.
	local early = false
	check(
		putAll(game, 40, function()
			if ben:mine("Status") == "Playing" and find(ben, "HudNews", "Result") then
				early = true
			end
			return ben:mine("Status") == "Holed" and match(game):GetAttribute("Phase") == "Play"
		end),
		"Ben did not reach the cup while the others played"
	)
	game:run(0.4)
	check(not early, "a result before the server confirmed it")
	check(find(ben, "HudNews", "Result"), "no result")
	tell(game, "Reward", { coins = 12, reasons = { { text = "Birdie", coins = 12 } } })
	tell(game, "Toast", { text = "You got a new hat.", tone = "good" })
	game:run(1.2)
	check(find(ben, "HudNews", "Price"), "no coins on the ribbon")
	check(not reads(ben, "You got a new hat."), "a message beside the ribbon")
	check(
		game:runUntil(function()
			return reads(ben, "You got a new hat.")
		end, 6),
		"the message after the ribbon got lost"
	)
	check(not find(ben, "HudNews", "Result"), "the message came too early")

	check(
		putAll(game, 90, function()
			return game:state("Phase") == "HoleResult"
		end),
		"the hole did not end"
	)
	-- Whoever was the last one sees the own ribbon first.
	for _, person in game.people do
		check(
			game:runUntil(function()
				return find(person, "Scores", "ScoreCard")
			end, 3.5),
			`{person.name} sees no score card between the holes`
		)
	end
	game:run(0.6)
	for _, person in game.people do
		layoutIsFine(person, "score card")
	end
	-- Everybody can say with their own device that they have seen enough.
	for _, person in game.people do
		local client, input = person.client, person.client.options.input
		check(find(person, "Scores", "GoOn"), `{person.name} sees no arrow`)
		if input == "Touch" then
			client:tap(find(person, "Scores", "GoOn"))
		elseif input == "Gamepad" then
			client:gamepad(code(person).ButtonA)
		else
			client:key(code(person).Space)
		end
	end
	game:run(0.35)
	for _, person in game.people do
		equal(person:mine("GoesOn"), true, `{person.name} wants to go on`)
	end
	check(game:reach("Play", 1.5), "no next hole")
	game:run(0.5)
	check(not find(ana, "Scores", "ScoreCard"), "the score card stays open")
	game:finish()
end)

test("almost square views: a phone that unfolds, and a headset", function()
	local game = Game.launch({ seed = 31 })
	local fold = game:join("Fold", { input = "Touch", viewport = { 884, 748 } })
	local goggles = game:join("Goggles", { input = "Gamepad", viewport = { 1280, 1280 }, vr = true })
	local window = game:join("Window", { viewport = { 800, 760 } })
	check(game:reach("Play", 10), "no game")
	game:run(5)
	for _, person in game.people do
		check(find(person, "HudTop", "Clock"), `{person.name} sees no clock`)
		layoutIsFine(person, "a hole")
		person:controller("Scores").show()
	end
	game:run(0.6)
	for _, person in game.people do
		layoutIsFine(person, "the score card")
		person:controller("Scores").hide()
	end
	openPodium(game, true)
	game:run(8)
	for _, person in game.people do
		layoutIsFine(person, "the podium")
	end
	local _ = fold, goggles, window
	game:finish()
end)

test("twelve racers on one card, eighteen holes, times and overtaking", function()
	local game = Game.launch({ seed = 4 })
	local ana, ben = game:join("Ana", SCREENS.phone), game:join(LONG, SCREENS.desk)
	local dora = game:join("Dora", SCREENS.tv)
	game:run(3)
	crowd(game, 9)
	match(game):SetAttribute("HoleNumber", 6)
	fillCards(game, 5, 9)
	game:run(0.5)

	local keys = code(ben)
	ben.client:keyDown(keys.Tab)
	game:run(0.6)
	check(find(ben, "Scores", "ScoreCard"), "Tab does not show the card")
	layoutIsFine(ben, "twelve racers")
	ben.client:keyUp(keys.Tab)
	game:run(0.2)
	check(not find(ben, "Scores", "ScoreCard"), "the card stays when Tab is let go")
	dora.client:gamepad(keys.ButtonSelect)
	game:run(0.5)
	check(find(dora, "Scores", "ScoreCard"), "the View button does not show the card")
	dora.client:gamepad(keys.ButtonB)
	game:run(0.5)
	check(not find(dora, "Scores", "ScoreCard"), "B does not close the card")

	ana.client:tap(find(ana, "Hud", "Ranking"))
	game:run(0.8)
	local board = find(ana, "Scores", "Board")
	local rows = {}
	for _, row in board:GetChildren() do
		table.insert(rows, row.AbsolutePosition.Y)
		check(row.AbsolutePosition.Y + row.AbsoluteSize.Y < 392, "a row is below the screen")
	end
	equal(#rows, 12, "rows")
	layoutIsFine(ana, "twelve racers on a phone")

	-- The last one overtakes everybody and slides to the top.
	local function top()
		local first
		for _, row in board:GetChildren() do
			if not first or row.AbsolutePosition.Y < first.AbsolutePosition.Y then
				first = row
			end
		end
		return first:FindFirstChild("Face") and first
	end
	local before = top()
	local list = match(game).Racers:GetChildren()
	for place, racer in list do
		racer:SetAttribute("Place", place % #list + 1)
	end
	game:run(1.2)
	check(top() ~= before, "the rows did not change places")

	match(game):SetAttribute("Mode", "Rush")
	match(game):SetAttribute("HoleCount", 18)
	match(game):SetAttribute("HoleNumber", 12)
	fillCards(game, 11, 18)
	game:run(0.8)
	local holes = find(ana, "Scores", "Holes")
	check(holes.CanvasPosition.X > 20, "the hole that is played is not in the picture")
	check(reads(ana, "12") and not reads(ana, "To par"), "hole 12 is not shown")
	layoutIsFine(ana, "eighteen holes")
	ana.client:tap(find(ana, "Scores", "Close"))
	game:run(0.3)
	check(not find(ana, "Scores", "ScoreCard"), "the card cannot be closed")
	game:finish()
end)

test("podium: result, votes of everybody, the winner, people who come and go", function()
	local game = Game.launch({ seed = 5 })
	local ana, ben = game:join("Ana", SCREENS.phone), game:join(LONG, SCREENS.desk)
	local cem, dora = game:join("Cem", SCREENS.tablet), game:join("Dora", SCREENS.tv)
	game:run(3)
	crowd(game, 7)
	-- Straight to the real podium of the server.
	fillCards(game, 9, 9)
	game.server:exec(function()
		game:service("Match").cut = "Match"
	end)
	check(game:reach("Podium", 10), "no podium")
	game:run(1)
	tell(game, "Reward", {
		coins = 128,
		medal = "silver",
		reasons = {
			{ text = "Finished the round", coins = 80 },
			{ text = "Friends in the match", coins = 48 },
		},
	})
	game:run(3)
	for _, person in game.people do
		check(find(person, "Podium", "Coins"), `{person.name} sees no coins`)
		check(reads(person, "Friends in the match"), `{person.name} does not know what the coins are for`)
		check(reads(person, "Silver medal"), `{person.name} sees no medal`)
		layoutIsFine(person, "podium")
	end

	ana.client:tap(find(ana, "Podium", "Card2"))
	ben.client:tap(find(ben, "Podium", "Card3"))
	cem.client:tap(find(cem, "Podium", "Card1"))
	game:run(0.5)
	equal(record(game, ana):GetAttribute("Vote"), 2, "vote by touch")
	equal(record(game, ben):GetAttribute("Vote"), 3, "vote with the mouse")
	ben.client:tap(find(ben, "Podium", "Card2"))
	game:run(0.5)
	equal(record(game, ben):GetAttribute("Vote"), 2, "another opinion")

	cem:leave()
	local eve = game:join("Eve", SCREENS.phone)
	game:run(4)
	check(find(eve, "Podium", "Vote"), "somebody who joins now cannot vote")
	layoutIsFine(eve, "late at the podium")
	ana.client:tap(ana.client:findText("Walk around"))
	game:run(0.6)
	check(reads(ana, "Vote"), "no way back to the cards")

	eve.client:tap(find(eve, "Podium", "Card1"))
	dora.client:gamepad(code(dora).ButtonA)
	game:run(0.5)
	equal(record(game, dora):GetAttribute("Vote"), 2, "vote with a gamepad")
	check(
		game:runUntil(function()
			return game:state("Winner") ~= 0
		end, 4),
		"everybody voted, but nothing happens"
	)
	game:run(1)
	equal(game:state("Winner"), 2, "winner")
	for _, person in { ana, ben, dora, eve } do
		check(reads(person, "Next: "), `{person.name} does not know what comes next`)
	end
	check(game:reach("Play", 10), "no next match")
	game:run(0.5)
	check(not find(ana, "Podium", "Vote"), "the podium stays")
	game:finish()
end)

-- Feet and heads of the three winners in the pixels of AbsolutePosition, and what stands around them.
local function winnersOn(person)
	return person.client:exec(function(env)
		local shared, scripts = env.game:GetService("ReplicatedStorage").Shared, person:controller("Camera")
		local Content = env.require(shared.Content)
		local corner = env.game:GetService("GuiService"):GetInsetArea(env.Enum.ScreenInsets.None).Min
		local bodies = {}
		for _, row in Content.hole("clubhouse").spots.podium do
			local step = Content.CLUBHOUSE_ORIGIN + env.Vector3.new(row[1], row[2], row[3])
			for _, height in { 0.4, 5.2 } do
				local x, y, depth = scripts.project(step + env.Vector3.new(0, height, 0))
				table.insert(bodies, { x = x + corner.X, y = y + corner.Y, depth = depth, head = height > 1 })
			end
		end
		local function edges(object)
			local at, size = object.AbsolutePosition, object.AbsoluteSize
			return { left = at.X, top = at.Y, right = at.X + size.X, bottom = at.Y + size.Y }
		end
		local gui = env.game:GetService("Players").LocalPlayer.PlayerGui
		local size = scripts.size()
		return {
			bodies = bodies,
			screen = {
				left = corner.X,
				top = corner.Y,
				right = size.X + corner.X,
				bottom = size.Y + corner.Y,
			},
			title = edges(gui:FindFirstChild("PodiumTitle"):FindFirstChild("Title", true)),
			result = edges(gui.Podium:FindFirstChild("MyResult", true)),
			vote = edges(gui.Podium:FindFirstChild("Vote", true)),
		}
	end)
end

test("podium on a phone: the winners alone, then the cards beside them", function()
	local game = Game.launch({ seed = 8 })
	local people = {
		game:join("Ana", { viewport = { 667, 375 }, input = "Touch" }),
		game:join("Ben", {
			viewport = { 851, 392 },
			input = "Touch",
			safeArea = { left = 47, right = 47, bottom = 21 },
		}),
	}
	local desk = game:join("Cem", SCREENS.desk)
	game:run(4)
	tell(game, "Toast", { text = "Before the podium.", tone = "info" })
	game:run(1)
	check(reads(people[1], "Before the podium."), "no message on the hole")
	openPodium(game, true)
	game:run(0.6)
	tell(game, "Toast", { text = "At the podium.", tone = "info" })
	for _, moment in { 2.4, 3.2 } do
		game:run(if moment < 3 then 1.8 else 0.8)
		for _, person in people do
			local seen = winnersOn(person)
			check(
				not find(person, "Toasts", "Toast"),
				`{moment} s, {person.name}: a message covers the winners`
			)
			check(seen.result.right < 0, `{moment} s, {person.name}: the result covers the winners`)
			check(
				seen.vote.top > seen.screen.bottom,
				`{moment} s, {person.name}: the vote covers the winners`
			)
			for index, body in seen.bodies do
				local where = `{moment} s, {person.name}: point {index} at {body.x // 1}, {body.y // 1}`
				check(body.depth > 0 and body.y < seen.screen.bottom, `{where} is not in the picture`)
				check(body.y > seen.title.bottom, `{where} is behind the title`)
			end
		end
	end
	check(find(desk, "Podium", "Vote"), "a large screen has room for the cards at once")
	for index = 1, 3 do
		local same = desk:state(`Card{index}Course`) == desk:state("Course")
			and desk:state(`Card{index}Mode`) == desk:state("Mode")
		local marked = desk.client.player.PlayerGui.Podium
			:FindFirstChild(`Card{index}`, true)
			:FindFirstChild("Again", true)
		equal(marked ~= nil, same, `the sign for "the same again" on card {index}`)
	end
	for _, moment in { 6, 14 } do
		game:run(if moment == 6 then 2.8 else 8)
		for _, person in people do
			local seen = winnersOn(person)
			check(seen.result.left >= 0, `{moment} s, {person.name}: no result`)
			for index, body in seen.bodies do
				local where = `{moment} s, {person.name}: point {index} at {body.x // 1}, {body.y // 1}`
				check(
					body.x > seen.result.right and body.x < seen.screen.right,
					`{where} is beside the free part`
				)
				check(body.y > seen.title.bottom, `{where} is behind the title`)
				check(body.y < seen.vote.top + (if body.head then -30 else 12), `{where} is behind the vote`)
			end
			layoutIsFine(person, `{moment} s`)
		end
	end
	local ana = people[1]
	ana.client:tap(ana.client:findText("Walk around"))
	game:run(1.5)
	ana.client:exec(function()
		equal(ana:controller("Camera").mode, "Avatar", "walking around")
	end)
	game:finish()
end)

test("podium: who has won can be read on every screen, also while a message is shown", function()
	local game = Game.launch({ seed = 8 })
	local people = {
		{ game:join("Bartholomew the Brave", SCREENS.desk) },
		{ game:join("Ana", SCREENS.tablet), true },
		{ game:join("Ben", { viewport = { 884, 780 }, input = "Touch" }), true }, -- a phone, unfolded
		{ game:join("Cem", SCREENS.tv) },
	}
	game:run(4)
	fillCards(game, 9, 9)
	openPodium(game, true)
	game:run(1.5)
	tell(game, "Toast", { text = "You earned a new hat: Traffic Cone!", tone = "info" })
	game:run(1.5)
	for _, entry in people do
		local person, isTouch = entry[1], entry[2] == true
		local title, message = find(person, "PodiumTitle", "Title"), find(person, "Toasts", "Toast")
		check(title and message, `{person.name}: both are there`)
		local seen = winnersOn(person)
		check(seen.title.top >= seen.screen.top, `{person.name}: the title is cut off`)
		check(seen.title.left >= seen.screen.left + 100, `{person.name}: the title lies on the chat`)
		check(
			seen.title.bottom <= message.AbsolutePosition.Y + 6,
			`{person.name}: the message lies on the title`
		)
		for index, body in seen.bodies do
			check(body.y > seen.title.bottom, `{person.name}: point {index} is behind the title`)
		end
		equal(person.client:findText("Walk around") ~= nil, isTouch, `{person.name}: walk around`)
		layoutIsFine(person, "the winner and a message")
	end
	game:finish()
end)

test("podium on a phone: a touch brings the cards at once, and messages come after them", function()
	local game = Game.launch({ seed = 9 })
	local ana = game:join("Ana", SCREENS.phone)
	game:run(4)
	openPodium(game, true)
	tell(game, "Toast", { text = "At the podium.", tone = "info" })
	game:run(1)
	ana.client:tapAt(400, 250)
	game:run(1.6)
	check(winnersOn(ana).result.left >= 0, "the cards do not come")
	-- The message has the place of the title, so that it does not cover the winners.
	local message = find(ana, "ToastsTop", "Toast")
	check(message, "no message")
	for index, body in winnersOn(ana).bodies do
		local bottom = message.AbsolutePosition.Y + message.AbsoluteSize.Y
		check(body.y > bottom, `the message covers point {index}`)
	end
	check(winnersOn(ana).title.bottom < message.AbsolutePosition.Y, "the title shows behind the message")
	layoutIsFine(ana, "a message at the podium")
	game:run(4)
	check(winnersOn(ana).title.top >= winnersOn(ana).screen.top, "the title does not come back")
	game:finish()
end)

test("podium alone, and in a room where the host picks", function()
	local game = Game.launch({ seed = 6 })
	local ana = game:join("Ana", SCREENS.tablet)
	game:run(3)
	fillCards(game, 9, 9)
	openPodium(game, true)
	game:run(3)
	check(reads(ana, "Vote for the next course!"), "no vote for one player")
	check(not reads(ana, "wins!"), "nobody can win against nobody")
	layoutIsFine(ana, "alone")
	game:run(2)
	game.server:exec(function(env)
		game:service("Data").change(env.game:GetService("Players").Ana, function(profile)
			profile.xp = 120
		end)
	end)
	game:run(2)
	check(reads(ana, "Level 2"), "the level bar does not follow the profile")
	match(game):SetAttribute("Phase", "Loading")
	local ben = game:join("Ben", SCREENS.desk)
	game:run(3)
	match(game):SetAttribute("HostId", ana.userId)
	openPodium(game, false)
	game:run(3)
	check(reads(ana, "Pick the next course!"), "the host does not know what to do")
	check(reads(ben, "The host picks the next course"), "the guest does not know who picks")
	game:finish()
end)

test("messages wait for each other", function()
	local game = Game.launch({ seed = 7 })
	local ana = game:join("Ana", SCREENS.desk)
	game:run(5)
	tell(game, "Toast", { text = "Ben invited you.", icon = "invite", tone = "good" })
	tell(game, "Toast", { text = "Second message.", tone = "info" })
	tell(game, "Toast", { text = "Second message.", tone = "info" })
	game:run(0.6)
	check(reads(ana, "Ben invited you.") and not reads(ana, "Second message."), "one after the other")
	game:run(2)
	check(reads(ana, "Second message."), "the second message")
	game:run(4)
	check(not reads(ana, "Second message."), "messages leave, and nothing is said twice")
	game:finish()
end)

-- What this person tells the server from now on.
local function listen(person)
	local State = person:controller("State")
	local said, act = {}, State.act
	State.act = function(name, ...)
		said[name] = (said[name] or 0) + 1
		return act(name, ...)
	end
	return said
end

local function awake(game, person)
	check(
		game:runUntil(function()
			return person:canShoot() and person:controller("Camera").mode == "Play"
		end, 12),
		`{person.name} cannot play`
	)
	game:run(0.3)
end

local function centre(person, name)
	local gui = find(person, "Hud", name)
	local corner = person.client:exec(function(env)
		return env.game:GetService("GuiService"):GetInsetArea(env.Enum.ScreenInsets.None).Min
	end)
	return gui.AbsolutePosition.X + gui.AbsoluteSize.X / 2 - corner.X,
		gui.AbsolutePosition.Y + gui.AbsoluteSize.Y / 2 - corner.Y,
		gui
end

test("restart and skip want to be held, with every kind of input", function()
	for _, device in { SCREENS.phone, SCREENS.desk, SCREENS.tv } do
		local game = Game.launch({ seed = 11 })
		local ana = game:join("Ana", device)
		awake(game, ana)
		local client, said, keys = ana.client, listen(ana), code(ana)
		local x, y, button = centre(ana, "Skip")
		local function press(seconds)
			if device.input == "Touch" then
				client:touchStart(1, x, y)
				game:run(seconds)
				client:touchEnd(1)
			elseif device.input == "Gamepad" then
				client:exec(function(env)
					env.game:GetService("GuiService").SelectedObject = button
				end)
				client:gamepad(keys.ButtonA, true)
				game:run(seconds)
				client:gamepad(keys.ButtonA, false)
			else
				client:mouseMove(x, y)
				client:mouseDown()
				game:run(seconds)
				client:mouseUp()
			end
		end
		press(0.1)
		game:run(1.2)
		equal(said.Skip, nil, `{device.input}: a tap throws the hole away`)
		check(reads(ana, "Hold it a little longer"), `{device.input}: nobody says how it is done`)
		press(0.3)
		game:run(1)
		equal(said.Skip, nil, `{device.input}: held too shortly`)
		if device.input == "Touch" then
			-- A swipe that begins on the button, short or long, and a finger that slides away and stays down.
			for _, seconds in { 0.1, 0.25, 1.2 } do
				client:touchStart(1, x, y)
				client:touchMove(1, x + 60, y - 90)
				game:run(seconds)
				client:touchEnd(1)
				game:run(1)
				equal(said.Skip, nil, `a finger that left the button after {seconds} s throws the hole away`)
			end
		end
		press(0.7)
		game:run(0.3)
		equal(said.Skip, 1, `{device.input}: held long enough`)
		game:finish()
	end
end)

test("a held key gives up when the menu opens", function()
	local game = Game.launch({ seed = 11 })
	local ana = game:join("Ana", SCREENS.desk)
	awake(game, ana)
	local said, keys = listen(ana), code(ana)
	ana.client:keyDown(keys.N)
	game:run(0.2)
	ana.client:key(keys.M)
	game:run(1.5)
	ana.client:keyUp(keys.N)
	check(ana:controller("Menu").isOpen(), "the menu")
	equal(said.Skip, nil, "the hole behind the menu is gone")
	game:finish()
end)

test("gamepad: the selection never strays from the cheers to a button of the game", function()
	local game = Game.launch({ seed = 14 })
	local ana = game:join("Ana", SCREENS.tv)
	awake(game, ana)
	local client, keys = ana.client, code(ana)
	local function selected()
		return client:exec(function(env)
			local object = env.game:GetService("GuiService").SelectedObject
			return object and object:GetFullName()
		end)
	end
	client:gamepad(keys.DPadUp)
	game:run(0.4)
	check(string.find(selected() or "", "Reactions", 1, true), `selected: {selected()}`)
	for _, side in { "DPadDown", "DPadUp", "DPadLeft", "DPadRight", "DPadDown" } do
		client:gamepad(keys[side])
		game:run(0.1)
		check(string.find(selected() or "", "Reactions", 1, true), `{side} leads to {selected()}`)
	end
	client:gamepad(keys.ButtonB)
	game:run(0.4)
	equal(selected(), nil, "B lets go of everything")
	client:gamepad(keys.ButtonA, true)
	client:stick(keys.Thumbstick1, 0, -0.6)
	game:run(0.4)
	check(ana:controller("Controls").aiming, "and one can putt again")
	client:gamepad(keys.ButtonB)
	client:gamepad(keys.ButtonA, false)
	game:finish()
end)

test("the free view: E flies up and leaves the party item alone", function()
	local game = Game.launch({ seed = 12 })
	local ana = game:join("Ana", SCREENS.desk)
	awake(game, ana)
	match(game):SetAttribute("Mode", "Party")
	record(game, ana):SetAttribute("Item", "spring")
	game:run(0.2)
	local said, keys = listen(ana), code(ana)
	ana.client:key(keys.F)
	game:run(0.3)
	equal(ana:controller("Camera").mode, "Free", "camera")
	ana.client:key(keys.E)
	game:run(0.2)
	equal(said.UseItem, nil, "the item is gone")
	ana.client:key(keys.F)
	game:run(0.5)
	ana.client:key(keys.E)
	equal(said.UseItem, 1, "E uses the item")
	game:finish()
end)

test("the question of the helper: nothing is answered by accident, every device can answer", function()
	local function ask(device)
		local game = Game.launch({ seed = 13 })
		local ana = game:join("Ana", device)
		game:run(3)
		check(
			game:runUntil(function()
				return ana:controller("Helper").isAsking()
			end, 45),
			"no question"
		)
		return game, ana, code(ana), listen(ana), ana:controller("Settings")
	end
	local function selected(person)
		return person.client:exec(function(env)
			return env.game:GetService("GuiService").SelectedObject
		end)
	end

	local game, ana, keys, said, settings = ask(SCREENS.desk)
	ana.client:key(keys.One)
	game:run(0.3)
	check(ana:controller("Helper").isAsking(), "answered before anybody could read it")
	game:run(1)
	ana.client:key(keys.One)
	game:run(0.3)
	equal(settings.get("help"), "big", "1 means yes")
	equal(said.React, nil, "the key cheers, too")
	ana.client:key(keys.One)
	equal(said.React, 1, "afterwards 1 cheers again")
	game:finish()

	game, ana, keys, said, settings = ask(SCREENS.tv)
	equal(selected(ana), nil, "the card takes the stick away")
	game:run(1.2)
	ana.client:gamepad(keys.ButtonA, true)
	ana.client:stick(keys.Thumbstick1, 0, -0.8)
	game:run(0.4)
	check(not ana:controller("Helper").isAsking(), "whoever aims is still asked")
	ana.client:gamepad(keys.ButtonA, false)
	ana.client:stick(keys.Thumbstick1, 0, 0)
	game:run(0.5)
	check((ana:mine("Strokes") or 0) == 1, "A does not hit the ball")
	equal(settings.get("help"), "some", "A turned on lots of help")
	game:finish()

	game, ana = ask(SCREENS.phone)
	for _ = 1, 8 do
		game:run(0.5)
		check(ana:controller("Helper").isAsking(), "the question went away by itself")
		check(not find(ana, "Aim", "Guide"), "the hand that shows how to shoot lies under the question")
	end
	game:finish()

	game, ana, keys, said, settings = ask(SCREENS.tv)
	game:run(1.2)
	ana.client:gamepad(keys.DPadRight)
	game:run(0.7)
	local no = selected(ana)
	equal(no and no.Name, "No", "the D-pad selects an answer")
	equal(said.Skip, nil, "the D-pad skips the hole")
	ana.client:gamepad(keys.ButtonA)
	game:run(0.3)
	equal(settings.get("refusals"), 1, "the answer")
	game:finish()
end)

test("Rush alone: the clock counts what the player needs", function()
	local game = Game.launch({ seed = 14 })
	local ana = game:join("Ana", SCREENS.phone)
	awake(game, ana)
	local me = record(game, ana)
	match(game):SetAttribute("Mode", "Rush")
	match(game):SetAttribute("PhaseEnds", 0)
	local now = game.server.game.Workspace:GetServerTimeNow()
	me:SetAttribute("Since", now + 3)
	game:run(0.5)
	check(reads(ana, "0:00"), "the clock runs before the own time does")
	game:run(7.8)
	check(reads(ana, "0:05"), "the clock does not count up")
	me:SetAttribute("Since", 0)
	game:run(0.3)
	check(reads(ana, "0:00"), "no time is known yet")
	game:finish()
end)

test("the clock was shortened: a friendly line, and only for those who still play", function()
	local game = Game.launch({ seed = 15 })
	local ana, ben = game:join("Ana", SCREENS.phone), game:join("Ben", SCREENS.desk)
	awake(game, ana)
	game:run(1)
	record(game, ben):SetAttribute("Status", "Holed")
	match(game):SetAttribute("PhaseEnds", game.server.game.Workspace:GetServerTimeNow() + 35)
	match(game):SetAttribute("Hurried", true)
	game:run(1)
	check(reads(ana, "The others are in: 35 seconds!"), "Ana wonders where the time has gone")
	check(not reads(ben, "The others are in: 35 seconds!"), "Ben has finished long ago")
	game:finish()
end)

test("the host goes on, and an ending nobody has heard of", function()
	local game = Game.launch({ seed = 16 })
	local ana, ben = game:join("Ana", SCREENS.phone), game:join("Ben", SCREENS.desk)
	awake(game, ana)
	record(game, ana):SetAttribute("Status", "Cut")
	record(game, ben):SetAttribute("Status", "Whatever")
	game:run(1)
	check(
		reads(ana, "On we go!") and reads(ana, "The host starts the next hole."),
		"Ana wonders what happened"
	)
	check(find(ben, "HudNews", "Result"), "a new ending breaks the screen")
	game:run(3)
	check(not ana:controller("Helper").isAsking(), "a hole that was cut short tells nothing about Ana")
	game:finish()
end)

test("golden hole: the card, the strip and the score card say so", function()
	local game = Game.launch({ seed = 17 })
	local ana = game:join("Ana", SCREENS.phone)
	awake(game, ana)
	match(game):SetAttribute("Mode", "Party")
	match(game):SetAttribute("HoleCount", 2)
	game:service("Match").cut = "Hole"
	check(game:reach("HoleResult", 10) and game:reach("Play", 10), "no second hole")
	game:run(1.2)
	check(reads(ana, "Golden hole: counts double!"), "the card of the hole")
	awake(game, ana)
	check(find(ana, "HudTop", "Double"), "the strip")
	record(game, ana):SetAttribute("Card", "H3:3,H3:6")
	ana:controller("Scores").show()
	game:run(0.6)
	check(find(ana, "Scores", "Golden") and find(ana, "Scores", "Double"), "the column")
	check(
		not find(ana, "Scores", "Cell2") or find(ana, "Scores", "Cell2").Label.Text == "3",
		"what was really hit"
	)
	check(reads(ana, "3") and not reads(ana, "6"), "a cell says what was really hit")
	game:finish()
end)

test("names stay away while all balls lie at the tee", function()
	local game = Game.launch({ seed = 18 })
	local ana, ben = game:join("Ana", SCREENS.desk), game:join("Ben", SCREENS.phone)
	awake(game, ana)
	awake(game, ben)
	local function tag()
		return ana.client:exec(function(env)
			for _, gui in env.game:GetDescendants() do
				if gui:IsA("BillboardGui") and gui:FindFirstChild("Pill") then
					return gui.Enabled and gui.Pill.Label.TextTransparency < 0.5
				end
			end
			return nil
		end)
	end
	game:run(1)
	check(tag() == false, "Ben's name hangs above Ana's ball")
	ben:putt(0.6)
	check(
		game:runUntil(function()
			return tag() == true
		end, 4),
		"Ben has no name"
	)
	game:finish()
end)

test("whoever becomes a friend in the evening is marked, and forgotten when it ends", function()
	local game = Game.launch({ seed = 19 })
	local ana, ben = game:join("Ana", SCREENS.desk), game:join("Ben", SCREENS.phone)
	awake(game, ana)
	ana:controller("Scores").show()
	game:run(3)
	local function marked()
		return find(ana, "Scores", "FriendMark") ~= nil
	end
	check(not marked(), "strangers")
	game.session:setFriends(ana.userId, ben.userId, true)
	game:run(1)
	check(marked(), "the score card has not heard of it")
	game.session:setFriends(ana.userId, ben.userId, false)
	game:run(1)
	check(not marked(), "the score card has not heard of the end")
	game:finish()
end)

test("the ranking: whole names where there is room, and who is asleep", function()
	local game = Game.launch({ seed = 20 })
	local name = "Bartholomew the Bold" -- 20 letters, the longest that Roblox allows
	local ana, ben = game:join("Ana", SCREENS.phone), game:join(name, SCREENS.desk)
	awake(game, ana)
	awake(game, ben)
	local function row(person)
		for _, child in find(person, "Hud", "Ranking"):GetDescendants() do
			if child:IsA("TextLabel") and child.Text == name then
				return child
			end
		end
		return error(`{name} is not in the ranking of {person.name}`)
	end
	local wide, small = row(ben), row(ana)
	check(wide.TextBounds.X <= wide.AbsoluteSize.X, "the name does not fit on a PC")
	check(small.AbsolutePosition.X + small.AbsoluteSize.X <= 851 - 40, "the name runs over the score")
	check(not find(ana, "Hud", "Nap"), "nobody sleeps")
	record(game, ben):SetAttribute("Idle", true)
	game:run(0.5)
	check(find(ana, "Hud", "Nap"), "Ben sleeps, and nobody sees it")
	game:finish()
end)

test("the ranking: long times and large letters keep clear of the tick and the name", function()
	for _, screen in { SCREENS.phone, { viewport = { 667, 375 }, input = "Touch" }, SCREENS.desk } do
		for _, letters in { "Medium", "Largest" } do
			local options = table.clone(screen)
			options.preferredTextSize = letters
			local game = Game.launch({ seed = 28 })
			local ana = game:join("Ana", options)
			game:join("Bartholomew the Bold")
			awake(game, ana)
			match(game):SetAttribute("Mode", "Rush")
			for index, racer in match(game).Racers:GetChildren() do
				racer:SetAttribute("Total", ({ 648, 7234 })[index] or 6000)
				racer:SetAttribute("Place", index)
				racer:SetAttribute("Status", if index == 1 then "Playing" else "Holed")
			end
			game:run(4) -- on a phone the ranking makes room for the news
			local rows = 0
			for _, score in find(ana, "Hud", "Ranking"):GetDescendants() do
				if score:IsA("TextLabel") and string.match(score.Text, "^%d+:%d%d%.%d$") then
					rows += 1
					local row = score
					while not string.match(row.Name, "^Row") do
						row = row.Parent
					end
					local from = score.AbsolutePosition.X + score.AbsoluteSize.X - score.TextBounds.X
					for _, other in row:GetDescendants() do
						local isSeen = other:IsA("ImageLabel")
							or (other:IsA("TextLabel") and other.Text ~= "")
						if isSeen and other ~= score and other.Visible and other.Parent.Visible then
							local over = other.AbsolutePosition.X + other.AbsoluteSize.X - from
							check(
								over <= 0.5,
								`{screen.viewport[1]} px, {letters}: {other.Name} lies {over} px on {score.Text}`
							)
						end
					end
				end
			end
			check(rows >= 2, `only {rows} rows`)
			game:finish()
		end
	end
end)

test("the coins of a match are on the podium, also when the message about them was faster", function()
	-- Roblox does not promise that attributes and messages arrive in the order in which the server sent them.
	local early = 0
	for seed = 31, 33 do
		local game = Game.launch({ seed = seed, jitter = 0.25 })
		game:service("Match").house.holes = 1
		for _, name in { "Ana", "Ben", "Cem", "Dora" } do
			local person = game:join(name, SCREENS.tablet)
			game:runUntil(function()
				return person:started()
			end, 10)
			local State = person:controller("State")
			State.told:connect(function(kind)
				local ended = kind == "Reward" and game:state("Phase") == "Podium"
				early += if ended and State.get("Phase") ~= "Podium" then 1 else 0
			end)
		end
		check(
			putAll(game, 60, function()
				return game:state("Phase") == "Podium"
			end),
			"the match does not end"
		)
		game:run(10)
		for _, person in game.people do
			check(find(person, "Podium", "Coins"), `{person.name}, {seed}: no coins`)
			check(
				not reads(person, "Coins come with the holes you play."),
				`{person.name}, {seed}: earned nothing`
			)
		end
		game:finish()
	end
	check(early > 0, "no message was early, this test proves nothing")
end)

test("nobody hears of somebody else's bad result", function()
	local game = Game.launch({ seed = 29 })
	local ana, ben = game:join("Ana", SCREENS.desk), game:join("Ben", SCREENS.phone)
	awake(game, ana)
	awake(game, ben)
	local par = ana:hole().doc.par
	for strokes, words in { [par + 1] = "Bogey", [par + 2] = "Double Bogey", [par + 5] = "Made it!" } do
		record(game, ben):SetAttribute("Status", "Playing")
		game:run(0.3)
		record(game, ben):SetAttribute("Strokes", strokes)
		record(game, ben):SetAttribute("Status", "Holed")
		game:run(0.5)
		check(reads(ana, words), `{strokes} strokes: Ana does not read "{words}"`)
		check(not ana.client:findText(" over"), "Ana reads how bad it was")
	end
	game:finish()
end)

test("reactions: four in a row, then the button grows back", function()
	local game = Game.launch({ seed = 21 })
	local ana = game:join("Ana", SCREENS.desk)
	awake(game, ana)
	local said, keys = listen(ana), code(ana)
	local function cheer(times)
		for _ = 1, times do
			ana.client:key(keys.One)
			game:run(0.15)
		end
	end
	local full = find(ana, "Hud", "React").AbsoluteSize.X
	cheer(3)
	check(find(ana, "Hud", "React").AbsoluteSize.X > 0.95 * full, "small too early")
	cheer(4)
	equal(said.React, 4, "reactions that reach the server")
	check(find(ana, "Hud", "React").AbsoluteSize.X < 0.7 * full, "nobody sees that one has to wait")
	game:run(4.5)
	check(find(ana, "Hud", "React").AbsoluteSize.X > 0.95 * full, "the button stays small")
	cheer(1)
	equal(said.React, 5, "the next one")
	game:finish()
end)

test("the largest letters: every course can be read on the vote cards", function()
	for _, device in { SCREENS.phone, SCREENS.tablet } do
		local options = table.clone(device)
		options.preferredTextSize = "Largest"
		local game = Game.launch({ seed = 22 })
		local ana = game:join("Ana", options)
		game:run(3)
		openPodium(game, true)
		game:run(4)
		for index = 1, 3 do
			local shown = 0
			for _, label in find(ana, "Podium", `Card{index}`):GetDescendants() do
				if label:IsA("TextLabel") and string.find(label.Text, " ") then
					shown += 1
					check(label.TextFits, `"{label.Text}" is cut off`)
				end
			end
			check(shown > 0, "a card without a name")
		end
		game:finish()
	end
end)

-- All words of something that are cut off, or nil when it cannot be seen. A single line that is only a bit too high for its
-- label is drawn all the same.
local function cutOff(person, screen, name)
	local object = find(person, screen, name)
	if not object then
		return nil
	end
	local list = {}
	for _, label in object:GetDescendants() do
		if label:IsA("TextLabel") and label.Text ~= "" and not label.TextFits then
			if label.TextWrapped or label.TextBounds.X > label.AbsoluteSize.X + 0.5 then
				table.insert(list, `"{label.Text}"`)
			end
		end
	end
	return table.concat(list, ", ")
end

test("the largest letters: what a party item does, and the next goal of the day", function()
	for _, device in { { viewport = { 667, 375 }, input = "Touch" }, SCREENS.tablet, SCREENS.desk } do
		local options = table.clone(device)
		options.preferredTextSize = "Largest"
		local game = Game.launch({ seed = 24 })
		local ana = game:join("Ana", options)
		awake(game, ana)
		match(game):SetAttribute("Mode", "Party")
		local kinds = game.server:exec(function(env)
			local names = {}
			for name, item in env.require(env.game:GetService("ReplicatedStorage").Shared.Items) do
				if type(item) == "table" and item.text then
					table.insert(names, name)
				end
			end
			table.sort(names)
			return names
		end)
		local seen = 0
		for _, kind in kinds do
			record(game, ana):SetAttribute("Item", kind)
			game:run(0.8)
			local cut = cutOff(ana, "Hud", "ItemNews")
			if cut then
				seen += 1
				equal(cut, "", `{device.viewport[1]} px, {kind}`)
				for _, problem in ana.client:checkLayout() do
					check(not string.find(problem.path, "ItemNews", 1, true), `{kind}: {problem.message}`)
				end
			end
		end
		check(seen >= 7, `only {seen} items said what they do`)
		game:finish()
	end

	local options = table.clone(SCREENS.desk)
	options.preferredTextSize = "Largest"
	local game = Game.launch({ seed = 25 })
	local ana = game:join("Ana", options)
	game:run(3)
	openPodium(game, true)
	local goal = nil
	check(
		game:runUntil(function()
			goal = find(ana, "Podium", "Goal")
			return goal ~= nil
		end, 20),
		"no goal of the day"
	)
	equal(cutOff(ana, "Podium", "Goal"), "", "the goal of the day")
	game:finish()
end)

test("letters stand in the middle of their key", function()
	for _, letters in { "Medium", "Largest" } do
		local options = table.clone(SCREENS.desk)
		options.preferredTextSize = letters
		local game = Game.launch({ seed = 26 })
		local ana = game:join("Ana", options)
		awake(game, ana)
		local count = ana.client:exec(function(env)
			local count = 0
			for _, label in env.game:GetService("Players").LocalPlayer.PlayerGui:GetDescendants() do
				local cap = label.Parent
				if
					label:IsA("TextLabel")
					and label.Text ~= ""
					and cap.Parent.Name == "Hint"
					and cap.Visible
				then
					count += 1
					local off = label.AbsolutePosition
						+ label.AbsoluteSize / 2
						- cap.AbsolutePosition
						- cap.AbsoluteSize / 2
					check(off.Magnitude < 0.8, `{letters}: "{label.Text}" is {off} px beside the middle`)
				end
			end
			return count
		end)
		check(count >= 4, `only {count} keys`)
		game:finish()
	end
end)

test("the score card puts the open cheers away, so that A goes on at once", function()
	local game = Game.launch({ seed = 27 })
	local ana = game:join("Ana", SCREENS.tv)
	game:join("Ben")
	awake(game, ana)
	fillCards(game, 1, 9)
	local said, keys = listen(ana), code(ana)
	ana.client:gamepad(keys.DPadUp)
	game:run(0.4)
	check(find(ana, "Hud", "Reactions"), "the cheers are not open")
	local state = match(game)
	state:SetAttribute("PhaseEnds", game.server.game.Workspace:GetServerTimeNow() + 12)
	state:SetAttribute("Phase", "HoleResult")
	check(
		game:runUntil(function()
			return ana:controller("Scores").isShown()
		end, 8),
		"no score card"
	)
	game:run(0.5)
	check(not find(ana, "Hud", "Reactions"), "the cheers stay open behind the card")
	ana.client:gamepad(keys.ButtonA)
	game:run(0.2)
	equal(said.GoOn, 1, "the first A")
	game:finish()
end)

test("fading again and again leaves nothing behind", function()
	local game = Game.launch({ seed = 23 })
	local ana = game:join("Ana", SCREENS.phone)
	game:run(2)
	ana.client:exec(function(env)
		local Client = env.game:GetService("Players").LocalPlayer.PlayerScripts.Client
		local Motion = env.require(Client.UI.Kit.Motion)
		local listeners = 0
		-- Only what fade() touches, with an event that counts.
		local fake = {
			ClassName = "Frame",
			BackgroundTransparency = 0,
			GetDescendants = function()
				return {}
			end,
			Destroying = {
				Once = function()
					listeners += 1
					return {
						Disconnect = function()
							listeners -= 1
						end,
					}
				end,
			},
		}
		for _ = 1, 10 do
			Motion.fade(fake, 0.4, 0)
			Motion.fade(fake, 1, 0)
		end
		equal(listeners, 0, "listeners")
		equal(fake.BackgroundTransparency, 0, "transparency")
	end)
	game:finish()
end)

T.finish()
