-- The first seconds: our loading screen, what it waits for, and what a newcomer sees when it goes up.
-- Run from the project root:
--   tools/test_place.sh && tools/test_place.sh --real && rosim tests/arrival.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local test, check, equal, Vector3 = T.test, T.check, T.equal, Game.Vector3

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

-- Everything on this device that shows one of these files, and would therefore be invisible: "Workspace.Ball101.Ball.x".
local function shows(person, files)
	return person.client:exec(function(env)
		local found = {}
		local function look(root)
			for _, item in root:GetDescendants() do
				local content = nil
				if item:IsA("MeshPart") then
					content = item.MeshId
				elseif item:IsA("ImageLabel") or item:IsA("ImageButton") then
					content = item.Image
				elseif item:IsA("ParticleEmitter") or item:IsA("Trail") or item:IsA("Beam") then
					content = item.Texture
				end
				if content and files[content] then
					table.insert(found, item:GetFullName())
				end
			end
		end
		look(env.workspace)
		look(person.client.player.PlayerGui)
		return found
	end)
end

local function plainParts(person)
	local count = 0
	for _, part in person:hole().built.model:GetDescendants() do
		if part:IsA("Part") then
			count += 1
		end
	end
	return count
end

-- The files whose name begins with one of these, as { [content] = true } and as a list. Nothing given: all of them.
local function files(starts)
	local set, list = {}, {}
	local index = load("sim/lib/shot.luau").artIndex()
	for kind, names in { mesh = index.meshes, image = index.images, look = index.looks } do
		for name in names do
			local isWanted = starts == nil
			for _, start in starts or {} do
				isWanted = isWanted or string.sub(name, 1, #start) == start
			end
			if isWanted then
				set[`bogey://{kind}/{name}`] = true
				table.insert(list, `bogey://{kind}/{name}`)
			end
		end
	end
	return set, list
end

local function nothingMissing(person, set, when)
	local found = shows(person, set)
	check(#found == 0, `{when}: {#found} things are invisible, such as {found[1]}`)
end

-- Roblox checks uploads for hours, and until then other players do not get them. Without them there must still be a game.
local SEED = 7
local function firstHoles(place)
	local game = Game.launch({ seed = SEED, place = place })
	game:join("Ana")
	game:reach("Play")
	return game:state("HoleId"), game:state("NextHoleId")
end

local function playOn(game, person, id)
	check(
		game:runUntil(function()
			person:putt()
			return person:hole() ~= nil and person:hole().id == id
		end, 120),
		`{person.name} gets to {id}`
	)
end

test("what Roblox does not hand out is replaced by its simple version", function()
	local place = realPlace()
	local first, second = firstHoles(place)
	local props = {}
	for _, id in { first, second } do
		for _, entry in host.jsonDecode(host.readFile(`assets/holes/{id}.json`)).art.props do
			props[entry.prop] = true
		end
	end
	local starts = { `{first}_land`, `{first}_deck1`, `{second}_land`, "ball_classic", "icons", "sprite_dot" }
	for name in props do
		table.insert(starts, `{name}_`)
	end
	local set, list = files(starts)
	local game = Game.launch({ seed = SEED, place = place, badAssets = list })
	local ana = game:join("Ana")
	local took = arrive(game, ana, 30)
	check(took < 12, `it does not take much longer: {took} s`)
	game:run(1)
	equal(ana:hole().id, first)
	check(ana:hole().built.done, "the hole is finished")
	check(plainParts(ana) > 20, "plain parts stand in")
	nothingMissing(ana, set, "first hole")
	playOn(game, ana, second)
	game:run(1)
	nothingMissing(ana, set, "second hole")
	check(plainParts(ana) > 20, "plain parts stand in on the second hole, too")
end)

test("a match can be played when nothing at all is handed out yet", function()
	local place = realPlace()
	local set, list = files()
	local game = Game.launch({ seed = SEED, place = place, badAssets = list })
	game:service("Match").house.holes = 2
	local ana = game:join("Ana")
	local ben = game:join("Ben", { input = "Touch", viewport = { 844, 390 } })
	arrive(game, ana, 30)
	arrive(game, ben, 30)
	check(
		game:runUntil(function()
			ana:putt()
			ben:putt()
			return game:state("Phase") == "Podium"
		end, 240),
		"the match ends"
	)
	game:run(6)
	nothingMissing(ana, set, "podium")
	nothingMissing(ben, set, "podium on a phone")
	check(
		game:runUntil(function()
			return game:state("Phase") == "Play" and ana:canShoot() and ben:canShoot()
		end, 60),
		"the next match begins"
	)
end)

test("the ground comes back when the answer arrives after the game has begun", function()
	local place = realPlace()
	local first = firstHoles(place)
	local set, list = files({ `{first}_`, "ball_classic" })
	local game = Game.launch({ seed = SEED, place = place, badAssets = list, assetLatency = 1.6 })
	local ana = game:join("Ana")
	arrive(game, ana, 30)
	local before = ana:hole()
	check(#shows(ana, set) > 0, "nobody waits for the answer")
	local serial = before.serial
	check(
		game:runUntil(function()
			return #shows(ana, set) == 0
		end, 60),
		"then they are replaced"
	)
	equal(ana:hole().serial, serial)
	game:runUntil(function()
		return ana:canShoot()
	end, 20)
	equal(ana:hole().sim, before.sim)
	ana:shoot(Vector3.new(0, 0, -1), 0.4)
	game:run(1)
	equal(ana:mine("Strokes"), 1)
	equal(camera(ana), "Play")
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
