-- What everybody takes home from a match: the titles, the result card, the line about the rival and the board of tonight.
-- Run from the project root:
--   tools/test_place.sh && rosim tests/titles.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local Titles = load("sim/lib/modules.luau").mount("src/shared", "Shared")("Titles")
local test, check, equal = T.test, T.check, T.equal

-- The rules, without a game --------------------------------------------------------------------------------------------

local NOTHING = {}
for _, name in
	string.split(
		"place there missed hits sunk aces under pars bold first putt roll banks hard soft bounces clean splashes kicks "
			.. "boosts flights lips patience seconds cheers items climb finale",
		" "
	)
do
	NOTHING[name] = 0
end

local function deeds(what)
	local new = table.clone(NOTHING)
	for name, value in what do
		assert(new[name], `there is no {name}`)
		new[name] = value
	end
	return new
end

-- Somebody who played like most people do.
local function player(what)
	local new = deeds({
		there = 9,
		hits = 27,
		sunk = 9,
		pars = 2,
		putt = 18,
		roll = 50,
		bounces = 10,
		clean = 2,
		patience = 4,
		seconds = 180,
	})
	for name, value in what do
		new[name] = value
	end
	return new
end

local function idOf(value)
	return string.split(value, " ")[1]
end

local function checkAll(people, given, when)
	local seen = {}
	equal(#given, #people, `{when}: titles`)
	for index, value in given do
		local title, words = Titles.read(value)
		check(title, `{when}: person {index} goes home without a title`)
		check(not seen[title.id], `{when}: two people are "{words}"`)
		seen[title.id] = true
		check(title.of(people[index]) >= title.least, `{when}: "{words}" is not true for person {index}`)
		if title.top then
			for _, other in people do
				check(title.of(other) <= title.of(people[index]), `{when}: "{words}", but somebody had more`)
			end
		end
	end
end

test("everybody gets the title in which they stand out", function()
	local people = {
		player({ splashes = 6, seconds = 200 }),
		player({ putt = 61.7 }),
		player({ cheers = 14 }),
		player({ seconds = 45, first = 3 }),
		player({ bounces = 48 }),
	}
	local given = Titles.give(people)
	checkAll(people, given, "five")
	equal(table.concat(given, ","), "splash 6,putt 62,fan 14,quick,bounce 48", "titles")
	local _, words = Titles.read(given[2])
	equal(words, "Longest putt: 62 studs", "with the number")
	equal(select(2, Titles.read(given[4])), "Quick as a flash", "without one")
	equal(table.concat(Titles.give(people), ","), table.concat(given, ","), "the same match again")
end)

test("somebody who came late, slept, or arrived for the party", function()
	local people = {
		deeds({}),
		player({ there = 1, missed = 8, hits = 3, sunk = 1, seconds = 20, bounces = 1, roll = 20, clean = 0 }),
		deeds({ there = 9 }),
		player({ place = 1, pars = 7 }),
	}
	local given = Titles.give(people)
	checkAll(people, given, "guests")
	equal(given[1], "guest", "only here for the party")
	equal(given[2], "fresh", "one hole")
	equal(given[3], "dreamer", "never hit the ball")
end)

test("alone: a title for something remarkable, or none", function()
	equal(Titles.give({ player({}) })[1], "", "a normal round")
	equal(Titles.give({ player({ aces = 1 }) })[1], "ace", "a hole in one")
	equal(Titles.give({ player({ putt = 70 }) })[1], "putt 70", "a very long putt")
	equal(#Titles.give({}), 0, "nobody")
end)

test("twelve people always find twelve different titles that are true", function()
	-- A hole that the host ended at once: everybody did nearly the same.
	local people = {}
	for index = 1, 12 do
		people[index] = deeds({ there = 1, hits = 1 })
	end
	checkAll(people, Titles.give(people), "one hit each")

	math.randomseed(3)
	local function roll(most)
		return math.random(0, most)
	end
	local used = {}
	for round = 1, 300 do
		local crowd = {}
		for index = 1, 2 + round % 11 do
			local sunk = roll(9)
			crowd[index] = deeds({
				there = 9,
				hits = 9 + roll(30),
				sunk = sunk,
				aces = if sunk > 0 and roll(12) == 0 then 1 else 0,
				pars = roll(5),
				bold = roll(2),
				first = roll(3),
				putt = if sunk > 0 then roll(60) else 0,
				roll = roll(90),
				banks = roll(2),
				hard = roll(1),
				soft = roll(4),
				bounces = roll(30),
				clean = roll(4),
				splashes = roll(4),
				kicks = roll(5),
				flights = roll(3),
				lips = roll(3),
				patience = if sunk > 0 then roll(9) else 0,
				seconds = sunk * (5 + roll(40)),
				cheers = roll(9),
				climb = roll(3),
				finale = roll(1),
			})
		end
		local given = Titles.give(crowd)
		checkAll(crowd, given, `round {round}`)
		for _, value in given do
			local title = Titles.get(idOf(value))
			used[title.id] = (used[title.id] or 0) + 1
		end
	end
	local kinds = 0
	for _ in used do
		kinds += 1
	end
	check(kinds >= 20, `only {kinds} different titles in 300 matches`)
end)

test("the words are short, and nonsense is no title", function()
	local words = {}
	for _, title in Titles.list do
		check(#title.text <= 20, `"{title.text}" is too long for a sign above a head`)
		check(#(title.counted or "") <= 28, `"{title.counted}" is too long for the card`)
		check(not words[title.text], `"{title.text}" twice`)
		words[title.text] = true
	end
	for _, bad in { "", "nobody", "nobody 5", 7, false, {} } do
		local title, text = Titles.read(bad)
		check(title == nil and text == "", `{tostring(bad)} is a title`)
	end
	equal(select(2, Titles.read("putt")), "Longest putt", "a lost number")
end)

-- In the game ---------------------------------------------------------------------------------------------------------

local SCREENS = {
	phone = { viewport = { 844, 390 }, input = "Touch" },
	desk = { viewport = { 1366, 768 }, input = "MouseAndKeyboard" },
	tv = { viewport = { 1920, 1080 }, input = "Gamepad" },
}

local function record(game, person)
	for _, racer in game.server.game.ReplicatedStorage.Match.Racers:GetChildren() do
		if racer:GetAttribute("UserId") == person.userId then
			return racer
		end
	end
	return error(`{person.name} has no record`)
end

local function set(game, name, value)
	game.server.game.ReplicatedStorage.Match:SetAttribute(name, value)
end

-- Everybody holed out everywhere: strokes[name] on each hole.
local function fill(game, strokes)
	game.server:exec(function()
		for _, racer in game:service("Racers").list do
			local count = strokes[racer.name]
			for number = 1, if count then game:state("HoleCount") else 0 do
				racer.holes[number] = { outcome = "Holed", strokes = count, score = count }
			end
		end
	end)
end

local function cut(game)
	game.server:exec(function()
		game:service("Match").cut = "Match"
	end)
	check(game:reach("Podium", 15), "no podium")
end

-- Whether somebody sees this object of the interface, by its name.
local function seen(person, screen, name)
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

-- The signs above the heads, as somebody sees them: name -> sign.
local function signs(person)
	local found = {}
	for _, other in person.client.game.Players:GetPlayers() do
		local head = other.Character and other.Character:FindFirstChild("Head")
		found[other.Name] = head and head:FindFirstChild("Sign")
	end
	return found
end

local function humanoidOf(person, name)
	return person.client.game.Players:FindFirstChild(name).Character:FindFirstChildOfClass("Humanoid")
end

local function press(person, key)
	person.client:gamepad(person.client:exec(function(env)
		return env.Enum.KeyCode[key]
	end))
end

local function launch(seed)
	return Game.launch({ seed = seed })
end

test("a match: everybody has a title, on the card, above the head and on the board", function()
	local game = launch(21)
	local ana, ben = game:join("Ana", SCREENS.phone), game:join("Ben", SCREENS.desk)
	local cem, dora = game:join("Cem", SCREENS.desk), game:join("Dora", SCREENS.tv)
	game:run(3)
	for _, person in game.people do
		equal(record(game, person):GetAttribute("Title"), "", `{person.name} has a title before the end`)
	end
	game.server:exec(function()
		game:service("Racers").add(nil, "Robot")
	end)
	fill(game, { Ana = 2, Ben = 3, Cem = 4, Dora = 5, Robot = 6 })
	cut(game)
	game:run(1)
	local given = {}
	for _, racer in game.server.game.ReplicatedStorage.Match.Racers:GetChildren() do
		local title = racer:GetAttribute("Title") or ""
		if racer:GetAttribute("Bot") then
			equal(title, "", "a robot has a title")
		else
			local known = Titles.read(title)
			check(known, `{racer:GetAttribute("DisplayName")} has no title: "{title}"`)
			check(not given[known.id], `two people have the title {known.id}`)
			given[known.id] = true
		end
	end

	-- First only the winners wear a sign.
	for _, person in { ben, dora } do
		equal(person:controller("Camera").mode, "Show", "camera")
		for name, sign in signs(person) do
			local step = record(game, game.people[table.find({ "Ana", "Ben", "Cem", "Dora" }, name)])
			equal(sign.Enabled, step:GetAttribute("Podium") > 0, `{person.name} sees a sign on {name}`)
		end
	end
	-- On a phone they take turns.
	local turns = {}
	for _ = 1, 32 do
		game:run(0.25)
		local now = {}
		for name, sign in signs(ana) do
			if sign.Enabled then
				table.insert(now, name)
			end
		end
		check(#now <= 1, `on the phone {table.concat(now, " and ")} show a sign at the same time`)
		if now[1] then
			turns[now[1]] = true
		end
	end
	check(turns.Ana and turns.Ben and turns.Cem, "one of the winners never shows the title on the phone")
	check(not turns.Dora, "somebody who stands in front of the podium wears a sign")
	for _, person in { ana, ben, cem, dora } do
		equal(humanoidOf(person, "Ben").DisplayDistanceType.Name, "None", "Roblox's own name")
		local _, words = Titles.read(record(game, person):GetAttribute("Title"))
		check(person.client:findText(words), `{person.name} does not read "{words}"`)
		check(seen(person, "Podium", "Honour"), `{person.name} has no title on the card`)
	end

	-- Later everybody.
	ana.client:tap(ana.client:findText("Walk around"))
	game:run(1)
	equal(ana:controller("Camera").mode, "Avatar", "camera")
	for name, sign in signs(ana) do
		check(sign.Enabled, `{name} wears no sign while everybody walks around`)
	end

	check(game:reach("Play", 40), "no next match")
	game:run(1)
	for _, person in game.people do
		equal(record(game, person):GetAttribute("Title"), "", `{person.name} still has the old title`)
		equal(next(signs(person)), nil, `{person.name} still sees signs`)
		check(humanoidOf(person, "Ben").DisplayDistanceType.Name ~= "None", "Roblox's own names are gone")
	end
	game:finish()
end)

test("somebody leaves at the podium and comes back, somebody else is new", function()
	local game = launch(22)
	local ana, ben = game:join("Ana", SCREENS.desk), game:join("Ben", SCREENS.desk)
	game:run(3)
	fill(game, { Ana = 2, Ben = 3 })
	cut(game)
	game:run(1)
	local title = record(game, ben):GetAttribute("Title")
	check(title ~= "", "Ben has no title")
	ben:leave()
	game:run(1)
	equal(signs(ana).Ben, nil, "the sign of somebody who left")
	local again = game:join("Ben", { userId = ben.userId })
	local new = game:join("Cem", SCREENS.phone)
	game:run(4)
	equal(record(game, again):GetAttribute("Title"), title, "the title of somebody who came back")
	equal(record(game, new):GetAttribute("Title"), "", "the title of somebody who has not played")
	check(signs(ana).Cem, "a new guest wears no name")
	game:run(3)
	check(seen(new, "Podium", "Quiet"), "the card of a new guest is empty")
	check(new.client:findText("You are just in time"), "the wrong words for a new guest")
	game:finish()
end)

test("the host ends a match before anybody earned something: a quiet line, no empty card", function()
	local game = launch(23)
	local ana, ben = game:join("Ana", SCREENS.phone), game:join("Ben", SCREENS.desk)
	game:run(3)
	set(game, "HostId", ana.userId)
	cut(game)
	game:run(8)
	for _, person in { ana, ben } do
		check(seen(person, "Podium", "Quiet"), `{person.name} sees an empty card`)
		check(not seen(person, "Podium", "Coins"), `{person.name} sees coins`)
		for _, problem in person.client:checkLayout() do
			check(problem.kind == "overlap", `{person.name}: {problem.message}`)
		end
	end
	game:finish()
end)

test("gamepad: vote, think again, and the stick is free for walking", function()
	local game = launch(24)
	local dora = game:join("Dora", SCREENS.tv)
	local ana = game:join("Ana", SCREENS.phone)
	game:run(3)
	fill(game, { Dora = 2, Ana = 3 })
	cut(game)
	game:run(6)
	local function selected()
		local object = dora.client:exec(function(env)
			return env.game:GetService("GuiService").SelectedObject
		end)
		return object and object.Name
	end
	check(selected(), "no card is selected")
	press(dora, "ButtonA")
	game:run(0.5)
	local vote = record(game, dora):GetAttribute("Vote")
	check(vote > 0, "no vote")
	equal(selected(), nil, "after the vote the stick is for walking")

	press(dora, "DPadRight")
	game:run(0.2)
	local second = math.min(vote + 1, 3)
	equal(selected(), `Card{second}`, "to the right of the own vote")
	press(dora, "ButtonA")
	game:run(0.5)
	equal(record(game, dora):GetAttribute("Vote"), second, "the vote did not change")
	equal(selected(), nil, "after the second vote")
	press(dora, "DPadLeft")
	game:run(0.2)
	equal(selected(), `Card{second - 1}`, "to the left")
	dora.client:stick(
		dora.client:exec(function(env)
			return env.Enum.KeyCode.Thumbstick1
		end),
		0,
		1
	)
	game:run(0.3)
	equal(selected(), nil, "the stick walks")
	equal(record(game, dora):GetAttribute("Vote"), second, "looking is not voting")
	check(ana, "a second person, so that the vote does not end")
	game:finish()
end)

test("one line about the nearest rival, people before robots", function()
	local game = launch(25)
	local ana = game:join("Ana", SCREENS.phone)
	local tom = game:join("Tom", SCREENS.desk)
	local pia = game:join("Pia", SCREENS.desk)
	game:run(3)
	game.server:exec(function()
		game:service("Racers").add(nil, "Robot")
	end)
	local function line(person)
		return person.client:exec(function(env)
			local card = env.game:GetService("Players").LocalPlayer.PlayerGui.Scores
			local rival = card:FindFirstChild("Rival", true)
			return if rival.Visible then rival:FindFirstChild("Words", true).Text else nil
		end)
	end
	local function standing(numbers)
		for _, racer in game.server.game.ReplicatedStorage.Match.Racers:GetChildren() do
			local row = numbers[racer:GetAttribute("DisplayName")]
			racer:SetAttribute("Place", row[1])
			racer:SetAttribute("Total", row[2])
		end
		game:run(0.5)
	end
	for _, person in game.people do
		person:act(function()
			person:controller("Scores").show()
		end)
	end
	standing({ Tom = { 1, 5 }, Ana = { 2, 7 }, Robot = { 3, 8 }, Pia = { 4, 12 } })
	equal(line(ana), "You are 2 behind Tom", "a person before a robot")
	equal(line(tom), "Ana is 2 behind you", "ahead")
	equal(line(pia), "You are 5 behind Ana", "the nearest one")
	standing({ Tom = { 1, 5 }, Ana = { 1, 5 }, Robot = { 3, 8 }, Pia = { 4, 3 } })
	equal(line(ana), "You are level with Tom", "level")
	-- Pia came late: fewer strokes and still the last. There is no honest number for that.
	equal(line(pia), nil, "a late guest")
	-- In the middle of a hole: Ana is in, Tom still plays. His total lacks this hole.
	local racers = game.server.game.ReplicatedStorage.Match.Racers
	local cards = {}
	for _, racer in racers:GetChildren() do
		cards[racer] = racer:GetAttribute("Card")
		racer:SetAttribute("Card", if racer:GetAttribute("DisplayName") == "Ana" then "H4:4,H1:1" else "H4:4")
	end
	standing({ Tom = { 1, 4 }, Ana = { 2, 5 }, Robot = { 0, 0 }, Pia = { 0, 0 } })
	equal(line(ana), nil, "behind by the ace that just went in")
	equal(line(tom), nil, "ahead of somebody who is one hole further")
	for racer, card in cards do
		racer:SetAttribute("Card", card)
	end
	set(game, "Mode", "Rush")
	standing({ Tom = { 1, 300 }, Ana = { 2, 312 }, Robot = { 3, 900 }, Pia = { 4, 1000 } })
	equal(line(ana), "You are 1.2 seconds behind Tom", "against the clock")
	equal(line(pia), "You are 68 seconds behind Ana", "far behind")
	standing({ Tom = { 0, 0 }, Ana = { 0, 0 }, Robot = { 0, 0 }, Pia = { 0, 0 } })
	equal(line(ana), nil, "before the first hole")
	game:finish()
end)

-- Twelve people on the smallest phone: the line about the rival has to share the header with nobody, and still be complete.
for _, letters in { "Medium", "Largest" } do
	test(
		`long words with {string.lower(letters)} letters: the rival and the title stay on their card`,
		function()
			local game = launch(26)
			local ana = game:join("Ana", {
				viewport = { 667, 375 },
				input = "Touch",
				preferredTextSize = letters,
			})
			game:join("MaximilianTheGreat20", SCREENS.desk)
			game:run(3)
			game.server:exec(function()
				for index = 1, 10 do
					game:service("Racers").add(nil, `Robot{index}`)
				end
			end)
			local racers = game.server.game.ReplicatedStorage.Match.Racers
			local function header()
				game:run(0.5)
				return ana.client:exec(function(env)
					local label = nil
					for _, object in
						env.game:GetService("Players").LocalPlayer.PlayerGui.Scores:GetDescendants()
					do
						if
							object:IsA("TextLabel")
							and string.find(object.Text, "behind")
							and object.Visible
						then
							label = object
						end
					end
					return label
				end)
			end
			set(game, "Mode", "Rush")
			for index, racer in racers:GetChildren() do
				local name = racer:GetAttribute("DisplayName")
				racer:SetAttribute(
					"Place",
					if name == "Ana" then 1 elseif racer:GetAttribute("Bot") then index + 2 else 2
				)
				racer:SetAttribute(
					"Total",
					if name == "Ana" then 300 elseif racer:GetAttribute("Bot") then 900 + index else 372
				)
			end
			ana:act(function()
				ana:controller("Scores").show()
			end)
			local label = header()
			equal(label and label.Text, "MaximilianTheGreat20 is 7.2 seconds behind you")
			check(label.TextFits, `the line needs {label.TextBounds.Y} of {label.AbsoluteSize.Y}`)
			local size = label.TextBounds.Y
			for _, racer in racers:GetChildren() do
				if racer:GetAttribute("DisplayName") ~= "Ana" and not racer:GetAttribute("Bot") then
					racer:SetAttribute("DisplayName", "Bo")
				end
			end
			label = header()
			check(
				label.TextFits and label.TextBounds.Y <= size,
				`a short line is larger: {label.TextBounds.Y}, not {size}`
			)

			set(game, "Mode", "Classic")
			cut(game)
			game:run(9)
			for _, title in { "splash 12", "first 14", "bounce 128", "putt 104", "slow" } do
				record(game, ana):SetAttribute("Title", title)
				game:run(1)
				local chip = seen(ana, "Podium", "Honour")
				check(chip, `no title for {title}`)
				local column = chip.Parent
				check(
					chip.AbsolutePosition.X + chip.AbsoluteSize.X
						<= column.AbsolutePosition.X + column.AbsoluteSize.X + 1,
					`{title}: {chip.AbsoluteSize.X} wide in {column.AbsoluteSize.X}`
				)
			end
			game:finish()
		end
	)
end

test("tonight: who won how often, on the board and in the attribute", function()
	local game = launch(26)
	local ana, ben = game:join("Ana", SCREENS.desk), game:join("Ben", SCREENS.phone)
	game:run(3)
	local function evening()
		local rows = {}
		local list = game.server:exec(function(env)
			return env.game:GetService("HttpService"):JSONDecode(game:state("Tonight") or "[]")
		end)
		for _, row in list do
			table.insert(rows, `{row.name} {row.wins}`)
		end
		return table.concat(rows, ", ")
	end
	local function round(anas, bens)
		fill(game, { Ana = anas, Ben = bens })
		cut(game)
		game:run(1)
	end
	set(game, "HostId", ana.userId) -- a private room: the world list leaves it out
	round(2, 4)
	equal(evening(), "Ana 1", "the first match")
	game:run(2)
	check(ana.client:findText("Tonight"), "the board does not say who won")
	check(not ana.client:findText("Wins this week"), "the list of the world in a private room")
	check(game:reach("Play", 40), "no second match")
	round(4, 2)
	equal(evening(), "Ana 1, Ben 1", "the second match")
	check(game:reach("Play", 40), "no third match")
	round(4, 2)
	equal(evening(), "Ben 2, Ana 1", "the third match")
	-- Alone nobody wins against anybody.
	check(game:reach("Play", 40), "no fourth match")
	ben:leave()
	game:run(1)
	round(1, 1)
	equal(evening(), "Ben 2, Ana 1", "a match alone")
	game:finish()
end)

T.finish()
