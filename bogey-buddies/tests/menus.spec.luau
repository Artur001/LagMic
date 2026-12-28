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
	tablet = { viewport = { 1194, 834 }, input = "Touch" },
	desk = { viewport = { 1366, 768 }, input = "MouseAndKeyboard" },
	tv = { viewport = { 1920, 1080 }, input = "Gamepad" },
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
local function layoutIsFine(person, moment)
	for _, problem in person.client:checkLayout() do
		if string.find(problem.path, "Menu.Root", 1, true) then
			local meant = problem.kind == "text" and string.find(problem.message, "Magnificent", 1, true)
			check(meant, `{moment}, {person.name}: {problem.kind}: {problem.message} [{problem.path}]`)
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

for _, device in { "phone", "small", "tablet", "desk", "tv" } do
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
		game:finish()
	end)
end

T.finish()
