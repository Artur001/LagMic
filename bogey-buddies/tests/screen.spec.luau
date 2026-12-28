-- What the player sees: HUD, score card, podium and messages, in the simulated engine. Run from the project root:
--   tools/test_place.sh && rosim tests/screen.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local test, check, equal = T.test, T.check, T.equal

local SCREENS = {
	phone = { viewport = { 851, 392 }, input = "Touch" },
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
		local meant = string.find(problem.path, "Scores.Root.Sheet.Outside", 1, true) -- the space around the card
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
	game:run(1.2)
	check(find(ben, "HudNews", "Price"), "no coins on the ribbon")

	check(
		putAll(game, 90, function()
			return game:state("Phase") == "HoleResult"
		end),
		"the hole did not end"
	)
	game:run(3)
	for _, person in game.people do
		check(find(person, "Scores", "ScoreCard"), `{person.name} sees no score card between the holes`)
		layoutIsFine(person, "score card")
	end
	check(game:reach("Play", 8), "no next hole")
	game:run(0.5)
	check(not find(ana, "Scores", "ScoreCard"), "the score card stays open")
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

T.finish()
