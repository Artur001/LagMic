-- The menu: friends, private rooms, shop, progress, settings, help, on every kind of device. Run from the project root:
--   tools/test_place.sh && rosim tests/menus.spec.luau
-- MENU_SHOTS=1 also writes pictures of every page to build/shots (tools/render/shot.mjs draws them).
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Shot = load("sim/lib/shot.luau")
local Kit = load("tests/progress_kit.luau")
local test, check, equal = T.test, T.check, T.equal

local SCREENS = {
	phone = { viewport = { 851, 392 }, input = "Touch", safeArea = { left = 47, right = 47, bottom = 21 } },
	small = { viewport = { 667, 375 }, input = "Touch" },
	-- The least room of all: a small phone that also has a notch.
	mini = { viewport = { 812, 375 }, input = "Touch", safeArea = { left = 50, right = 50, bottom = 21 } },
	tablet = { viewport = { 1194, 834 }, input = "Touch" },
	desk = { viewport = { 1366, 768 }, input = "MouseAndKeyboard" },
	tv = { viewport = { 1920, 1080 }, input = "Gamepad" },
	-- Almost square: a phone that unfolds, a headset.
	fold = { viewport = { 884, 748 }, input = "Touch" },
	goggles = { viewport = { 1280, 1280 }, input = "Gamepad", vr = true },
}
local PAGES = { "Friends", "Room", "Shop", "Progress", "Settings", "Help" }
local FRIENDS = { 501, 502, 503 }
local PEOPLE = {
	[501] = { name = "Ola", friends = { 101 }, online = true, placeId = 1, jobId = "elsewhere" },
	[502] = { name = "Benjamin the Magnificent", friends = { 101 }, online = true },
	[503] = { name = "Pia", friends = { 101 }, online = true },
}
local PICTURES = host.getenv("MENU_SHOTS") ~= nil

local function gui(person, screen)
	return person.client:exec(function(env)
		return env.game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild(screen)
	end)
end

-- Something in the menu by its name, nil when it is not there or hidden.
local function find(person, name, screen)
	return person.client:exec(function()
		local root = gui(person, screen or "Menu")
		if not root or not root.Enabled then
			return nil
		end
		for _, object in root:GetDescendants() do
			if object.Name == name then
				local parent = object
				while parent:IsA("GuiObject") and parent.Visible do
					parent = parent.Parent
				end
				if not parent:IsA("GuiObject") then
					return object
				end
			end
		end
		return nil
	end)
end

local function need(person, name, screen)
	return find(person, name, screen) or error(`{person.name} does not see "{name}"`, 2)
end

local function reads(person, text)
	return person.client:findText(text) ~= nil
end

local function tap(person, name, screen)
	local target = need(person, name, screen)
	person.client:scrollTo(target)
	person.game:run(0.1)
	person.client:tap(target)
	person.game:run(0.4)
end

local function open(person, page)
	person.client:exec(function()
		person:controller("Menu").open(page)
	end)
	person.game:run(0.6)
end

-- Long names end in "…"; the checker measures them in full, so what it says about those does not count.
local misfits = {}
local function layoutIsFine(person, moment)
	for _, problem in person.client:checkLayout() do
		if string.find(problem.path, "Menu.Root", 1, true) then
			local meant = problem.kind == "text" and string.find(problem.message, "Magnificent", 1, true)
			meant = meant or string.find(problem.message, "Toasts.Root", 1, true) -- a message, gone in a moment
			-- What a list has scrolled away does not lie under the top bar.
			meant = meant or (problem.kind == "topbar" and string.find(problem.path, "Column.", 1, true))
			if not meant then
				table.insert(misfits, `{moment}, {person.name}: {problem.kind}: {problem.message}`)
			end
		end
	end
end

local function shoot(person, name)
	if PICTURES then
		Shot.take(person.client, `menu_{name}`)
	end
end

-- How far down the page can be scrolled, for looking at all of it.
local function scrollDown(person)
	return person.client:exec(function()
		local column = find(person, "Column")
		if not column then
			return false
		end
		local before = column.CanvasPosition.Y
		column.CanvasPosition += person.client.game.Workspace.CurrentCamera.ViewportSize * 0.55
		return column.CanvasPosition.Y > before
	end)
end

-- The free stand-ins for our sounds are shorter than ours; the simulated engine says so.
local function finish(game, allowed)
	local list = table.concat(misfits, "\n")
	table.clear(misfits)
	check(list == "", list)
	game:finish({ "is silent, its region", allowed })
end

local function start(options)
	local settings = { seed = 11, people = PEOPLE }
	for key, value in options or {} do
		settings[key] = value
	end
	return Kit.launch(settings)
end

local function richer(person)
	Kit.waitLoaded(person)
	Kit.change(person, function(profile)
		profile.coins = 640
		profile.xp = 900
		profile.stats.wins = 12
		profile.stats.holes = 214
		profile.stats.aces = 3
		profile.best.clover = { strokes = 25, medal = "silver" }
		profile.missions.list[1].progress = profile.missions.list[1].goal
	end)
	person.game:run(0.5)
end

for _, device in { "phone", "small", "mini", "tablet", "desk", "tv", "fold", "goggles" } do
	test(`every page fits: {device}`, function()
		local game = start()
		local options = table.clone(SCREENS[device])
		options.friends = FRIENDS
		local ana = Kit.join(game, "Ana", options)
		Kit.join(game, "Cem", SCREENS.desk)
		game:run(3)
		richer(ana)
		game:run(2)
		for _, page in PAGES do
			open(ana, page)
			check(find(ana, "Title"), "no title")
			game:run(1)
			layoutIsFine(ana, page)
			shoot(ana, `{device}_{page}`)
			local part = 1
			while part < 9 and scrollDown(ana) do
				part += 1
				game:run(0.2)
				layoutIsFine(ana, `{page} {part}`)
				if PICTURES and part == 2 then
					shoot(ana, `{device}_{page}{part}`)
				end
			end
		end
		open(ana, "Progress")
		for _, section in { "Medals", "Numbers", "Boards" } do
			tap(ana, `Choice_{section}`)
			game:run(1)
			layoutIsFine(ana, section)
			shoot(ana, `{device}_Progress_{section}`)
		end
		finish(game)
	end)
end

-- Answers of the server, slow or bad, in place of the real ones. Returns the list of what was asked.
local function replaceServer(game, answer)
	local asked = {}
	game.server:exec(function(env)
		local remote = env.game:GetService("ReplicatedStorage").Remotes.Request
		remote.OnServerInvoke = function(player, name, ...)
			if name == "Echo" then
				return true
			end
			table.insert(asked, { player = player.Name, name = name, arguments = { ... } })
			return answer(env, name, ...)
		end
	end)
	return asked
end

local function count(asked, name)
	local number = 0
	for _, entry in asked do
		number += if entry.name == name then 1 else 0
	end
	return number
end

local function key(person)
	return person.client:exec(function(env)
		return env.Enum.KeyCode
	end)
end

local function selected(person)
	return person.client:exec(function(env)
		return env.game:GetService("GuiService").SelectedObject
	end)
end

local function isOpen(person)
	return person:controller("Menu").isOpen()
end

local function profileOf(person)
	return (Kit.profileOf(person))
end

test("opening, closing, and the game behind it", function()
	local game = start()
	local ana = Kit.join(game, "Ana", SCREENS.phone)
	local ben = Kit.join(game, "Ben", SCREENS.desk)
	check(game:reach("Play", 10), "no game")
	check(not isOpen(ana), "the menu opens by itself")
	ana.client:tap(need(ana, "Menu", "HudTop"))
	game:run(0.5)
	check(isOpen(ana) and need(ana, "People"), "the menu button opens the friends")
	check(ana:controller("Controls").locked, "shots are possible behind the menu")
	tap(ana, "Shop")
	ana.client:tapAt(90, 250) -- beside the window
	game:run(0.5)
	check(not isOpen(ana) and not find(ana, "Window"), "a tap outside does not close it")
	check(not ana:controller("Controls").locked, "no shots after closing")
	ana.client:tap(need(ana, "Menu", "HudTop"))
	game:run(0.5)
	check(find(ana, "Shelves"), "the menu forgot the page")
	tap(ana, "Close")
	check(not isOpen(ana), "the cross does not close it")

	ben.client:key(key(ben).M)
	game:run(0.5)
	check(isOpen(ben), "M does not open it")
	-- Only a keyboard: arrows and Enter.
	ben.client:key(key(ben).Down)
	game:run(0.1)
	equal(selected(ben) and selected(ben).Name, "Friends", "the arrow keys start at the page")
	ben.client:key(key(ben).Down)
	game:run(0.1)
	ben.client:key(key(ben).Return)
	game:run(0.4)
	check(find(ben, "CodePad"), "Enter does not turn the page")
	ben.client:key(key(ben).Escape)
	game:run(0.4)
	check(not isOpen(ben), "Escape does not close it")
	check(ben:canShoot() and ben:putt(), "Ben cannot play after closing the menu")

	-- Everything at once, very quickly.
	for _ = 1, 7 do
		ben.client:key(key(ben).M)
	end
	game:run(0.5)
	check(isOpen(ben) and find(ben, "Window"), "seven times M")
	ben:leave()
	open(ana, "Friends")
	check(not find(ana, "add"), "Ben is still on the list")
	finish(game)
end)

test("a gamepad reaches everything and never gets lost", function()
	local game = start()
	local options = table.clone(SCREENS.tv)
	options.friends = FRIENDS
	local dora = Kit.join(game, "Dora", options)
	Kit.join(game, "Cem", SCREENS.desk)
	game:run(3)
	richer(dora)
	local keys = key(dora)
	dora.client:gamepad(keys.DPadDown)
	game:run(0.6)
	check(isOpen(dora), "D-pad down does not open the menu")
	for _, page in { "Room", "Shop", "Progress", "Settings", "Help", "Friends" } do
		dora.client:gamepad(keys.ButtonR1)
		game:run(0.4)
		check(find(dora, "Content"):FindFirstChild(page), `R1 does not reach {page}`)
		equal(selected(dora) and selected(dora).Name, page, "the selection follows")
	end
	dora.client:gamepad(keys.ButtonL1)
	game:run(0.3)
	check(find(dora, "Lessons"), "L1 goes back")
	open(dora, "Room")
	for _ = 1, 6 do
		dora.client:gamepad(keys.DPadRight)
		game:run(0.1)
		check(
			selected(dora) and selected(dora):IsDescendantOf(need(dora, "Window")),
			"the selection left the menu"
		)
	end
	-- What was selected goes away: the selection must come back.
	open(dora, "Friends")
	dora.client:exec(function(env)
		env.game:GetService("GuiService").SelectedObject = need(dora, "add")
	end)
	game.people[2]:leave()
	game:run(1)
	check(selected(dora) and selected(dora).Visible, "nothing is selected any more")
	dora.client:gamepad(keys.ButtonB)
	game:run(0.4)
	check(not isOpen(dora) and selected(dora) == nil, "B does not close the menu")
	finish(game)
end)

test("friends: join, invite, add, bonus, slow and bad answers", function()
	local game = start()
	local options = table.clone(SCREENS.phone)
	options.friends = FRIENDS
	local ana = Kit.join(game, "Ana", options)
	local cem = Kit.join(game, "Cem", SCREENS.desk)
	game:run(3)
	local asked = replaceServer(game, function(env)
		env.task.wait(2)
		return false, "Your friend's game is full."
	end)
	open(ana, "Friends")
	check(reads(ana, "Ola") and reads(ana, "Cem"), "somebody is missing")
	local join = need(ana, "join")
	ana.client:tap(join)
	game:run(0.3)
	check(find(ana, "Spinner"), "no spinner on the button")
	ana.client:tapAt(join.AbsolutePosition.X + 20, join.AbsolutePosition.Y + 60)
	game:run(3)
	equal(count(asked, "JoinFriend"), 1, "asked how often")
	equal(asked[1].arguments[1], 501, "whom")
	check(reads(ana, "Your friend's game is full."), "no word about the failure")
	check(not find(ana, "Spinner"), "the spinner stays")
	tap(ana, "InviteFriends")
	tap(ana, "add")
	game:run(1)

	game.server.game.ReplicatedStorage.Match.Racers:GetChildren()[1]:SetAttribute("FriendsHere", 2)
	game.server.game.ReplicatedStorage.Match.Racers:GetChildren()[2]:SetAttribute("FriendsHere", 2)
	game:run(0.5)
	check(reads(ana, "+40 % coins: 2 friends are here!"), "the bonus")
	open(cem, "Friends")
	check(reads(cem, "Ana") and not reads(cem, "Ola"), "Cem sees the friends of somebody else")
	-- Waiting for a place in a full game.
	local Channel = game:service("Channel")
	game.server:exec(function(env)
		Channel.tell(
			env.game:GetService("Players").Cem,
			"Trip",
			{ state = "waiting", text = "Ola's game is full." }
		)
	end)
	game:run(1)
	cem.client:tap("Keep playing here")
	game:run(0.5)
	layoutIsFine(cem, "waiting")
	tap(cem, "CancelTrip")
	finish(game)
end)

test("shop: look, buy, wear, take off, and what to do without coins", function()
	local game = start()
	local ana = Kit.join(game, "Ana", SCREENS.phone)
	game:run(3)
	richer(ana)
	open(ana, "Shop")
	tap(ana, "Item_wood")
	check(find(ana, "Do_price"), "a tap does not show the price")
	equal(profileOf(ana).coins, 640, "looking costs nothing")
	tap(ana, "Item_wood")
	equal(profileOf(ana).coins, 640, "a second tap on the picture must not spend coins")
	tap(ana, "Do_price")
	game:run(1)
	equal(profileOf(ana).coins, 520, "coins after buying")
	equal(profileOf(ana).equipped.Skin, "wood", "bought but not put on")
	check(find(ana, "Do_on"), "the button does not say that it is in use")
	check(reads(ana, "520"), "the coins at the top")
	tap(ana, "Item_classic")
	tap(ana, "Item_classic")
	game:run(0.5)
	equal(profileOf(ana).equipped.Skin, "classic", "two taps put on what one owns")

	Kit.change(ana, function(profile)
		profile.coins = 10
	end)
	game:run(0.5)
	local shelf = need(ana, "Shelf")
	ana.client:exec(function(env)
		shelf.CanvasPosition = env.Vector2.new(0, 110)
	end)
	game:run(0.2)
	tap(ana, "Item_beach")
	check(reads(ana, "You need 140 more coins. Every hole brings some!"), "how many are missing")
	layoutIsFine(ana, "too few coins")
	tap(ana, "Do_poor")
	check(find(ana, "Goal1"), "no way to earn coins")

	open(ana, "Shop")
	for _, shelf in { "Trail", "Hat", "Celebration" } do
		tap(ana, `Choice_{shelf}`)
		layoutIsFine(ana, shelf)
	end
	tap(ana, "Choice_Trail")
	shelf = need(ana, "Shelf")
	for _ = 1, 8 do
		if not find(ana, "Item_duo") then
			ana.client:exec(function(env)
				shelf.CanvasPosition += env.Vector2.new(0, 110)
			end)
			game:run(0.1)
		end
	end
	tap(ana, "Item_duo")
	check(reads(ana, "Finish a match with a friend: 0 of 1"), "what has to be done for it")
	layoutIsFine(ana, "something to earn")
	ana.client:exec(function(env)
		shelf.CanvasPosition = env.Vector2.zero
	end)
	game:run(0.2)
	tap(ana, "Item_chalk")
	tap(ana, "Do_owned")
	equal(profileOf(ana).equipped.Trail, "chalk", "a trail")
	tap(ana, "Item_")
	tap(ana, "Do_owned")
	equal(profileOf(ana).equipped.Trail, "", "no trail again")
	finish(game)
end)

test("shop and progress before the saved data has arrived, and when buying fails", function()
	local game = start()
	local ana = Kit.join(game, "Ana", SCREENS.desk)
	game:run(3)
	Kit.waitLoaded(ana)
	game:run(0.5)
	local Store = ana.client:exec(function(env)
		return env.require(env.game:GetService("Players").LocalPlayer.PlayerScripts.Client.UI.Pages.Store)
	end)
	local real = Store.profile
	Store.profile = nil
	open(ana, "Shop")
	check(reads(ana, "One moment, your things are being fetched."), "no word while waiting")
	open(ana, "Progress")
	check(reads(ana, "One moment, your results are being fetched."), "no word while waiting")
	open(ana, "Shop")
	ana.client:exec(function()
		Store.profile = real
		Store.changed:fire(real)
	end)
	game:run(0.3)
	check(find(ana, "Item_classic"), "the shelf stays empty")
	local asked = replaceServer(game, function(env)
		env.task.wait(1)
		env.error("broken")
	end)
	real.coins = 5000
	tap(ana, "Item_wood")
	tap(ana, "Do_price")
	local place = need(ana, "Do_price").AbsolutePosition
	ana.client:tapAt(place.X + 30, place.Y + 80)
	ana.client:tapAt(place.X + 30, place.Y + 80)
	game:run(2)
	equal(count(asked, "Buy"), 1, "asked how often")
	check(reads(ana, "No connection right now. Try it again in a moment!"), "no word about the failure")
	check(find(ana, "Do_price"), "the button is gone")
	finish(game, "broken")
end)

test("progress: rewards, medals, numbers, lists", function()
	local game = start()
	local ana = Kit.join(game, "Ana", SCREENS.phone)
	game:run(3)
	richer(ana)
	check(find(ana, "Badge", "Menu") == nil, "the menu is not open")
	open(ana, "Progress")
	check(find(ana, "Badge"), "no mark on a finished goal")
	local before = profileOf(ana).coins
	tap(ana, "Claim1")
	game:run(1)
	check(profileOf(ana).coins > before, "no coins for the goal")
	check(not find(ana, "Claim1") and not find(ana, "Badge"), "it can be collected twice")
	tap(ana, "Choice_Medals")
	check(reads(ana, "Best round: 25 hits"), "the best round")

	local answers = 0
	local asked = replaceServer(game, function(env)
		answers += 1
		env.task.wait(1)
		if answers == 1 then
			return false, "The lists are not available right now"
		end
		local rows = {}
		for place = 1, 50 do
			rows[place] =
				{ userId = 600 + place, name = `Player {place}`, value = 100 - place, place = place }
		end
		return true, { rows = rows, me = { value = 3 } }
	end)
	tap(ana, "Choice_Boards")
	check(find(ana, "Loading"), "no sign of loading")
	game:run(1.5)
	check(reads(ana, "This list cannot be reached right now."), "no word about the failure")
	ana.client:tap("Try again")
	game:run(1.5)
	check(reads(ana, "Player 1"), "no list")
	layoutIsFine(ana, "a list")
	shoot(ana, "phone_List")
	tap(ana, "Choice_Aces")
	tap(ana, "Choice_Wins") -- the slow answer of the first must not cover the second
	game:run(2)
	tap(ana, "Choice_Aces")
	equal(count(asked, "Board"), 4, "a list that is still fresh is not asked for again")
	finish(game)
end)

test("settings work at once and are saved", function()
	local game = start()
	local ana = Kit.join(game, "Ana", SCREENS.small)
	game:run(3)
	Kit.waitLoaded(ana)
	open(ana, "Settings")
	tap(ana, "Help_big")
	tap(ana, "Switch_leftHanded")
	tap(ana, "Choice_low")
	local slider = need(ana, "Slider_music")
	ana.client:scrollTo(slider)
	game:run(0.2)
	ana.client:tap(slider:FindFirstChild("minus"))
	game:run(2)
	local saved = profileOf(ana).settings
	equal(saved.help, "big", "help")
	equal(saved.leftHanded, true, "left-handed")
	equal(saved.quality, "low", "quality")
	check(math.abs(saved.music - 0.4) < 0.01, "music")
	equal(ana:controller("Settings").get("help"), "big", "help on this device")
	finish(game)
end)

test("a code: pad, keyboard, wrong ones", function()
	local game = start()
	local ana, ben = Kit.join(game, "Ana", SCREENS.phone), Kit.join(game, "Ben", SCREENS.desk)
	game:run(3)
	local asked = replaceServer(game, function(env)
		env.task.wait(1)
		return false, "No room has this code. Check the numbers with your friend."
	end)
	open(ana, "Room")
	for _, digit in { "4", "8", "2", "7", "3", "5", "9" } do
		tap(ana, digit)
	end
	shoot(ana, "phone_Code")
	tap(ana, "check")
	game:run(2)
	equal(asked[1] and asked[1].arguments[1], "482735", "the code that was sent")
	check(
		reads(ana, "No room has this code. Check the numbers with your friend."),
		"no word about a wrong code"
	)

	open(ben, "Room")
	local keys = key(ben)
	for _, digit in { "One", "Two", "KeypadThree", "Four", "Five", "Six", "Backspace", "Seven" } do
		ben.client:key(keys[digit])
	end
	game:run(0.2)
	ben.client:key(keys.Return)
	game:run(2)
	equal(asked[2] and asked[2].arguments[1], "123457", "the code that was typed")
	-- Behind a closed menu the digits belong to the game again.
	ben.client:key(keys.Escape)
	game:run(0.3)
	ben.client:key(keys.One)
	ben.client:key(keys.Return)
	game:run(1.5)
	equal(count(asked, "JoinRoom"), 2, "a closed menu sends codes")
	finish(game)
end)

test("a private room: the host decides, guests look, the host leaves", function()
	local game = start({ place = nil })
	game.server.game.Workspace:SetAttribute("PrivateRoom", true)
	local ana, ben = Kit.join(game, "Ana", SCREENS.phone), Kit.join(game, "Ben", SCREENS.desk)
	game:run(5)
	local match = game.server.game.ReplicatedStorage.Match
	equal(match:GetAttribute("HostId"), ana.userId, "the host")
	open(ana, "Room")
	open(ben, "Room")
	shoot(ana, "phone_Host")
	shoot(ben, "desk_Guest")
	local digits = match:GetAttribute("RoomCode")
	local code = `{string.sub(digits, 1, 3)} {string.sub(digits, 4)}`
	equal(need(ana, "RoomCode").Text, code, "the code")
	equal(need(ben, "RoomCode").Text, code, "the code for guests")
	check(reads(ana, "You are the host: choose what we play!"), "the host does not know")
	check(reads(ben, "Ana is the host and chooses what we play."), "the guest does not know")
	check(not find(ben, "SkipHole"), "a guest sees buttons of the host")
	layoutIsFine(ana, "host")
	layoutIsFine(ben, "guest")

	tap(ana, "Course_frost")
	tap(ana, "Choice_Party")
	tap(ana, "PlayNext")
	game:run(0.5)
	equal(match:GetAttribute("NextCourse"), "frost", "the next course")
	check(reads(ana, "Comes next!"), "the host does not see that it worked")
	tap(ana, "Choice_3")
	equal(match:GetAttribute("HouseHoles"), 3, "three holes")
	check(
		reads(ana, "The number of holes counts from the next match on."),
		"the host waits for the new number of holes"
	)
	tap(ana, "Choice_true")
	equal(match:GetAttribute("HouseBumps"), true, "bumps")
	tap(ana, "Switch_bots")
	equal(match:GetAttribute("HouseBots"), true, "robots")
	shoot(ana, "phone_Host2")
	layoutIsFine(ana, "host, rules")
	game:run(0.5)
	check(reads(ben, "3 holes"), "the guest does not see the rules")

	tap(ana, "EndMatch")
	ana.client:tap("No")
	game:run(0.4)
	equal(game:state("Phase"), "Play", "No means no")
	tap(ana, `Remove_{ben.userId}`)
	check(reads(ana, "Remove Ben?"), "no question before somebody is removed")
	ana.client:tap("No")
	game:run(0.4)
	local hole = match:GetAttribute("HoleNumber")
	tap(ana, "SkipHole")
	check(
		game:runUntil(function()
			return match:GetAttribute("HoleNumber") ~= hole
		end, 15),
		"the hole was not skipped"
	)
	ana:leave()
	game:run(1)
	check(reads(ben, "You are the host: choose what we play!"), "Ben does not become the host")
	check(find(ben, "Courses"), "the new host has nothing to choose")
	layoutIsFine(ben, "new host")
	shoot(ben, "desk_Host")
	finish(game)
end)

test("a private room: removing somebody, ending the match, opening and leaving", function()
	local game = start()
	game.server.game.Workspace:SetAttribute("PrivateRoom", true)
	local ana, cem = Kit.join(game, "Ana", SCREENS.phone), Kit.join(game, "Cem", SCREENS.desk)
	game:run(5)
	open(ana, "Room")
	tap(ana, `Remove_{cem.userId}`)
	ana.client:tap("Remove")
	game:run(1)
	equal(#game.server.game:GetService("Players"):GetPlayers(), 1, "players after removing Cem")
	check(not find(ana, `Remove_{cem.userId}`), "Cem is still on the list")
	tap(ana, "EndMatch")
	ana.client:tap("End it")
	check(
		game:runUntil(function()
			return game:state("Phase") ~= "Play"
		end, 5),
		"the match goes on"
	)
	local asked = replaceServer(game, function()
		return false, "That does not work right now."
	end)
	tap(ana, "LeaveRoom")
	ana.client:tap("Leave")
	game:run(0.5)
	equal(count(asked, "LeaveRoom"), 1, "leaving")
	finish(game)

	game = start()
	ana = Kit.join(game, "Ana", SCREENS.phone)
	game:run(3)
	asked = replaceServer(game, function(env)
		env.task.wait(2)
		return false, "That does not work right now."
	end)
	open(ana, "Room")
	tap(ana, "OpenButton")
	local button = need(ana, "OpenButton")
	ana.client:tapAt(button.AbsolutePosition.X + 60, button.AbsolutePosition.Y + 80)
	game:run(3)
	equal(count(asked, "CreateRoom"), 1, "asked how often")
	check(reads(ana, "That does not work right now."), "no word about the failure")
	finish(game)
end)

test("another window, larger letters, another device while the menu is open", function()
	local game = start()
	local ana = Kit.join(game, "Ana", SCREENS.desk)
	game:run(3)
	richer(ana)
	open(ana, "Shop")
	ana.client.options.viewport = { 851, 392 }
	game:run(1)
	check(isOpen(ana) and find(ana, "Shelves") and find(ana, "Item_classic"), "the page did not come back")
	layoutIsFine(ana, "smaller window")
	open(ana, "Help")
	check(reads(ana, "Hold the left mouse button, pull back and let go."), "help for the mouse")
	ana.client:gamepad(key(ana).DPadRight)
	game:run(0.6)
	check(reads(ana, "Look around with the right stick.") or find(ana, "Lesson_Look"), "help for the gamepad")
	check(selected(ana), "a gamepad gets a selection")
	finish(game)
end)

for _, device in { "phone", "mini", "tablet" } do
	test(`the largest letters still fit: {device}`, function()
		local game = start()
		local options = table.clone(SCREENS[device])
		options.friends = FRIENDS
		options.preferredTextSize = "Largest"
		local ana = Kit.join(game, "Ana", options)
		game:run(3)
		richer(ana)
		for _, page in PAGES do
			open(ana, page)
			layoutIsFine(ana, `large letters, {page}`)
		end
		open(ana, "Progress")
		tap(ana, "Choice_Numbers")
		local cards = 0
		for _, label in need(ana, "Grid"):GetDescendants() do
			if label:IsA("TextLabel") then
				cards += 1
				check(label.TextFits, `"{label.Text}" is cut off`)
			end
		end
		check(cards >= 18, `only {cards} labels`)
		open(ana, "Room")
		local about, button = need(ana, "About"), need(ana, "OpenButton")
		check(
			about.AbsolutePosition.Y + about.AbsoluteSize.Y <= button.AbsolutePosition.Y,
			"a button lies on the words"
		)
		check(about.TextFits, "the words about private rooms are cut off")
		finish(game)
	end)

	test(`the largest letters, with friends in a private room: {device}`, function()
		local game = start({ place = nil })
		game.server.game.Workspace:SetAttribute("PrivateRoom", true)
		local options = table.clone(SCREENS[device])
		options.preferredTextSize = "Largest"
		local host = Kit.join(game, "Bartholomew the Bold", options) -- 20 letters, the longest that Roblox allows
		local guest = Kit.join(game, "Ben", options)
		game:run(5)
		local function whole(person, page, name)
			open(person, page)
			local count = 0
			for _, label in need(person, name):GetDescendants() do
				if label:IsA("TextLabel") and label.Text ~= "" then
					count += 1
					check(label.TextFits, `{person.name}, {page}: "{label.Text}" is cut off`)
				end
			end
			check(count > 0, `no words in {name}`)
		end
		whole(host, "Room", "Host")
		whole(guest, "Room", "Host")
		for here = 0, 11 do
			for _, record in game.server.game.ReplicatedStorage.Match.Racers:GetChildren() do
				record:SetAttribute("FriendsHere", here)
			end
			game:run(0.5)
			whole(guest, "Friends", "Bonus")
		end
		finish(game)
	end)
end

T.finish()
