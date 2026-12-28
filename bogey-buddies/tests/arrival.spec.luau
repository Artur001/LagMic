-- The first seconds: our loading screen, what it waits for, and what a newcomer sees when it goes up.
-- Run from the project root:
--   tools/test_place.sh && tools/test_place.sh --real && rosim tests/arrival.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local test, check, equal = T.test, T.check, T.equal

local function screen(person)
	local gui = person.client.player and person.client.player:FindFirstChild("PlayerGui")
	return gui and gui:FindFirstChild("Loading")
end

local function camera(person)
	return person:controller("Camera").mode
end

-- Runs until this person sees the game. Returns the seconds it took.
local function arrive(game, person, patience)
	local began = game.session.now
	check(
		game:runUntil(function()
			return not person:arrives()
		end, patience or 20),
		`{person.name} still looks at the loading screen`
	)
	return game.session.now - began
end

test(
	"the loading screen is there before anything else, says our name and takes Roblox's picture away",
	function()
		local game = Game.launch({ seed = 1 })
		local ana = game:join("Ana", { loadTime = 2 })
		game:run(0.6)
		check(not ana:started(), "the game itself has not arrived yet")
		local gui = screen(ana)
		check(gui, "our loading screen is up")
		equal(ana.client.defaultLoadingScreen, false)
		local name = game.server:exec(function(env)
			return env.require(env.game:GetService("ReplicatedStorage").Shared.Config).GAME_NAME
		end)
		local text = ""
		for _, line in gui.Sheet.Stage:GetChildren() do
			if string.find(string.upper(name), string.upper(line.Name), 1, true) then
				local letters = {}
				for _, holder in line:GetChildren() do
					if holder:IsA("Frame") then
						letters[holder.LayoutOrder] = holder.Name
					end
				end
				text ..= table.concat(letters) .. " "
			end
		end
		equal(string.gsub(text, " $", ""), string.upper(name))
		game:finish()
	end
)

for _, device in { "MouseAndKeyboard", "Touch", "Gamepad" } do
	test(`{device}: it goes up over a finished hole, and then the flight begins`, function()
		local game = Game.launch({ seed = 2 })
		local ana = game:join("Ana", { input = device })
		local opened
		game:runUntil(function()
			if ana:hole() and not opened then
				opened = {
					built = ana:hole().built.done,
					lifting = screen(ana) and screen(ana):GetAttribute("Lifting"),
				}
			end
			return opened ~= nil
		end, 20)
		check(opened, "the hole opens")
		check(opened.built, "nobody sees it grow")
		check(opened.lifting, "the hole begins when the curtain moves, not before")
		local took = arrive(game, ana)
		check(took < 1, `the curtain is quick: {took} s`)
		equal(camera(ana), "Fly")
		game:run(3.6)
		equal(camera(ana), "Play")
		check(ana:canShoot(), "and then it can begin")
		game:finish()
	end)
end

test("somebody who joins while the others play still sees the flight, unless there is little time", function()
	local game = Game.launch({ seed = 3 })
	local ana = game:join("Ana")
	game:reach("Play")
	game:run(9)
	local ben = game:join("Ben")
	arrive(game, ben)
	equal(camera(ben), "Fly")
	equal(ben:mine("Status"), "Playing")
	check(camera(ana) == "Play", "nothing changes for Ana")

	-- Now there is a clock, because two people play. Cem comes when it has nearly run out.
	check(
		game:runUntil(function()
			local left = ana:act(function()
				return ana:controller("State").timeLeft()
			end)
			return game:state("Phase") == "Play" and left ~= nil and left < 24
		end, 200),
		"there is a clock"
	)
	local cem = game:join("Cem")
	arrive(game, cem)
	check(camera(cem) ~= "Fly", "Cem has no time for a flight")
	game:finish()
end)

test("whoever joins at the podium sees the winners when the screen goes up", function()
	local game = Game.launch({ seed = 4 })
	game:service("Match").house.holes = 1
	local ana = game:join("Ana")
	game:join("Ben")
	game:reach("Play")
	check(
		game:runUntil(function()
			for _, person in game.people do
				person:putt()
			end
			return game:state("Phase") == "Podium"
		end, 120),
		"the match ends"
	)
	game:run(1)
	local cem = game:join("Cem")
	arrive(game, cem)
	equal(game:state("Phase"), "Podium")
	equal(camera(cem), "Show")
	check(cem:controller("Clubhouse").built.done, "the clubhouse stands")
	equal(camera(ana), "Show")
	-- The next match begins for everybody.
	check(
		game:runUntil(function()
			return game:state("Phase") == "Play" and cem:canShoot()
		end, 60),
		"Cem plays the next match"
	)
	game:finish()
end)

-- The real courses with all their meshes and pictures, as they are after the import.
local function realPlace()
	return load("sim/lib/shot.luau").placeWithArt(host.getenv("REAL_PLACE") or "build/real_place.json")
end

-- Our own meshes in the hole that this person sees: { [name] = id }, and the number of plain parts.
local function meshesOf(person)
	return person.client:exec(function()
		local names, parts = {}, 0
		for _, part in person:hole().built.model:GetDescendants() do
			if part:IsA("MeshPart") then
				names[part.Name] = part.MeshId
			elseif part:IsA("Part") then
				parts += 1
			end
		end
		return names, parts
	end)
end

-- Files that Roblox is still checking, or has refused, do not load for anybody. Without them there must still be a hole.
test("meshes that Roblox does not hand out are replaced by plain parts", function()
	local place = realPlace()
	-- Which two holes come first with this seed?
	local look = Game.launch({ seed = 7, place = place })
	look:join("Ana")
	look:reach("Play")
	local first, second = look:state("HoleId"), look:state("NextHoleId")

	local bad = {}
	for name in load("sim/lib/shot.luau").artIndex().meshes do
		for _, start in { `^{first}_land`, `^{first}_deck1`, `^{second}_land` } do
			if string.find(name, start) then
				table.insert(bad, `bogey://mesh/{name}`)
			end
		end
	end
	check(#bad >= 3, `there is something to take away on {first} and {second}`)

	local game = Game.launch({ seed = 7, place = place, badAssets = bad })
	local ana = game:join("Ana")
	local took = arrive(game, ana, 30)
	check(took < 12, `it does not take much longer: {took} s`)
	local function checkHole(id)
		equal(ana:hole().id, id)
		check(ana:hole().built.done, `{id} is not finished`)
		local names, parts = meshesOf(ana)
		for name, content in names do
			check(not table.find(bad, content), `{id}: nobody would see {name}`)
		end
		check(parts > 20, `{id}: plain parts stand in for them`)
	end
	checkHole(first)
	check(
		game:runUntil(function()
			ana:putt()
			return ana:hole() ~= nil and ana:hole().id == second
		end, 120),
		"on to the next hole"
	)
	game:run(1)
	checkHole(second)
end)

test("a slow connection waits a while and not longer", function()
	local place = realPlace()
	local game = Game.launch({ seed = 5, place = place })
	local ana = game:join("Ana")
	local quick = arrive(game, ana, 30)
	equal(camera(ana), "Fly")
	game.session.options.assetLatency = 60
	local ben = game:join("Ben")
	local slow = arrive(game, ben, 30)
	check(slow > quick + 1, `pictures that are on their way are waited for: {quick} s, {slow} s`)
	check(slow < 13, `but nobody waits forever: {slow} s`)
	check(ben:hole() ~= nil, "Ben can play")
end)

test("the screen goes away by itself when the game behind it is broken", function()
	local game = Game.launch({ seed = 6 })
	game.server:exec(function(env)
		env.game:GetService("StarterPlayer").StarterPlayerScripts.Client:Destroy()
	end)
	local ana = game:join("Ana")
	game:run(8)
	check(screen(ana), "it waits for the game")
	game:run(9)
	check(not screen(ana), "nobody gets stuck")
end)

test("with less motion nothing hops", function()
	local game = Game.launch({ seed = 7 })
	local ana = game:join("Ana", { loadTime = 3, reducedMotion = true })
	game:run(0.5)
	local letter = screen(ana).Sheet.Stage.Bogey.B.Front
	local before = letter.AbsolutePosition
	game:run(0.4)
	equal(letter.AbsolutePosition, before)
	game:finish()
end)

T.finish()
