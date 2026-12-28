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

test("a name of the owner's own fits on the loading picture", function()
	local function place(name)
		local copy = host.jsonDecode(host.readFile(host.getenv("TEST_PLACE") or "build/test_place.json"))
		local count = 0
		for _, service in copy.k do
			for _, item in if service.c == "ReplicatedFirst" then service.k else {} do
				local source, found =
					string.gsub(item.p.Source, 'local NAME = "Bogey Buddies"', `local NAME = "{name}"`)
				item.p.Source = source
				count += found
			end
		end
		equal(count, 1, "the line with the name")
		return copy
	end
	-- What a word covers on the screen: left, right, top, bottom.
	local function area(line)
		local left, right = math.huge, -math.huge
		for _, holder in line:GetChildren() do
			if holder:IsA("Frame") then
				left = math.min(left, holder.AbsolutePosition.X)
				right = math.max(right, holder.AbsolutePosition.X + holder.AbsoluteSize.X)
			end
		end
		return left, right, line.AbsolutePosition.Y, line.AbsolutePosition.Y + line.AbsoluteSize.Y
	end
	for _, name in
		{
			"Bogey Buddies",
			"Minigolf",
			"Our Minigolf Night",
			"Minigolf With My Friends",
			"Championship Golf",
			"Café  Olé",
		}
	do
		for _, viewport in { { 1280, 720 }, { 667, 375 }, { 1024, 768 } } do
			local game = Game.launch({ seed = 3, place = place(name) })
			local ana = game:join("Ana", { viewport = viewport })
			game:run(0.6)
			local sheet = screen(ana).Sheet
			local stage, corner = sheet.Stage, sheet.AbsolutePosition
			local when = `"{name}" on {viewport[1]} px`
			local bottom, letters = corner.Y, 0
			for word in string.gmatch(string.upper(name), "%S+") do
				local line = stage:FindFirstChild(word)
				check(line, `{when}: no line for {word}`)
				local left, right, top, ends = area(line)
				check(
					left >= corner.X and right <= corner.X + viewport[1],
					`{when}: {word} goes from {left} to {right}`
				)
				check(top >= bottom - 0.5, `{when}: {word} lies on the word above it`)
				bottom = ends
				for _, holder in line:GetChildren() do
					letters += if holder:IsA("Frame") then 1 else 0
				end
			end
			check(bottom <= stage.Lane.AbsolutePosition.Y, `{when}: the last word lies on the lane`)
			equal(letters, utf8.len((string.gsub(name, "%s", ""))), `{when}: letters`)
			game:finish()
		end
	end
end)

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
				elseif item:IsA("SurfaceAppearance") then
					content = item.ColorMapContent.Uri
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
	game:run(5) -- until the next hole is there, too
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

local function library(person)
	return person:act(function(env)
		return env.require(person.client.player.PlayerScripts.Client.Art).get(true)
	end)
end

local function checkEvening(person)
	local clock = person.client:exec(function(env)
		return env.game:GetService("Lighting").ClockTime
	end)
	check(math.abs(clock - 17.75) < 0.01, `{person.name} sees the clubhouse at {clock} o'clock`)
end

-- What this person saw of the refused files while `game` went on for some time: the longest time at a stretch.
local function longestGap(game, person, set, seconds)
	local since, longest = nil, 0
	local ends = game.session.now + seconds
	while game.session.now < ends do
		game:run(0.1)
		if #shows(person, set) > 0 then
			since = since or game.session.now
			longest = math.max(longest, game.session.now - since + 0.1)
		else
			since = nil
		end
	end
	return longest
end

local function endMatch(game, ...)
	local people = { ... }
	check(
		game:runUntil(function()
			for _, person in people do
				person:putt()
			end
			return game:state("Phase") == "Podium"
		end, 120),
		"the match ends"
	)
end

test("the first hole of the next match is whole when it opens, however slow the answers are", function()
	local place = realPlace()
	local starts = {}
	for _, course in { "clover", "cove", "frost", "manor", "nebula" } do
		table.insert(starts, `{course}_1_deck`)
		table.insert(starts, `{course}_1_rail`)
	end
	local set, list = files(starts)
	for _, latency in { 0.3, 1.5 } do
		local game = Game.launch({ seed = 3, place = place, badAssets = list, assetLatency = latency })
		game:service("Match").house.holes = 1
		local ana, ben = game:join("Ana"), game:join("Ben")
		arrive(game, ana, 30)
		arrive(game, ben, 30)
		game:run(15)
		endMatch(game, ana, ben)
		-- Everybody votes at once, so the podium is short.
		game:run(7)
		for index, person in { ana, ben } do
			person:act(function()
				person:controller("State").act("Vote", index)
			end)
		end
		check(
			game:runUntil(function()
				return game:state("Phase") == "Play" and ana:hole().id == game:state("HoleId")
			end, 60),
			"the next match begins"
		)
		local gap = longestGap(game, ana, set, 6)
		check(gap == 0, `answers after {latency} s: the lane was invisible for {gap} s`)
	end
end)

test("whoever joins at the podium does not see winners who float in the air", function()
	local set, list = files({ "club_podium", "club_terrace", "club_stage", "clubhouse_land" })
	local game = Game.launch({ seed = 4, place = realPlace(), badAssets = list, assetLatency = 1 })
	game:service("Match").house.holes = 1
	local ana = game:join("Ana")
	arrive(game, ana, 30)
	game:join("Ben")
	endMatch(game, ana)
	game:run(1)
	local cem = game:join("Cem")
	arrive(game, cem, 30)
	equal(game:state("Phase"), "Podium")
	check(
		game:runUntil(function()
			return game:state("Phase") ~= "Podium" or #shows(cem, set) == 0
		end, 30),
		"nothing happened"
	)
	equal(game:state("Phase"), "Podium", "it was only repaired after the podium:")
	local Clubhouse = cem:controller("Clubhouse")
	check(Clubhouse.open and Clubhouse.built.done, "the clubhouse is gone")
	checkEvening(cem)
	-- Toys and particles belong to what stands there now.
	local gap = longestGap(game, cem, set, 2)
	equal(gap, 0, "seconds with invisible steps")
end)

test("a slow phone that joins just before the next match gets every hole once", function()
	-- Building takes many frames there, and some rails are refused, so holes are built again. The first hole is being prepared
	-- when the new match opens it behind the loading screen.
	local list = {}
	for _, course in { "clover", "cove", "frost", "manor", "nebula" } do
		table.insert(list, `{course}_1_rail`)
	end
	local set, refused = files(list)
	local place = realPlace()
	local function holesOf(person)
		return person.client:exec(function(env)
			local names = {}
			for _, item in env.workspace:GetChildren() do
				if item:IsA("Model") and string.find(item.Name, "^%a+_%d$") then
					table.insert(names, item.Name)
				end
			end
			table.sort(names)
			return names
		end)
	end
	for _, before in { 1, 1.5 } do
		for _, busy in { 0.0002, 0.0006 } do
			local game = Game.launch({ seed = 4, place = place, badAssets = refused, assetLatency = 1 })
			game:service("Match").house.holes = 2
			local ana = game:join("Ana")
			arrive(game, ana, 30)
			endMatch(game, ana)
			game:runUntil(function()
				return game:state("PhaseEnds") - game.server.game.Workspace:GetServerTimeNow() < before
			end, 40)
			equal(game:state("Phase"), "Podium")
			local cem = game:join("Cem", { viewport = { 844, 390 }, input = "Touch", fps = 30, busy = busy })
			arrive(game, cem, 40)
			game:run(12)
			local when = `{before} s before the match, {busy * 1000} ms per piece`
			local names, once = holesOf(cem), {}
			for _, name in names do
				check(not once[name], `{when}: {name} stands there twice ({table.concat(names, " ")})`)
				once[name] = true
			end
			check(once[game:state("HoleId")], `{when}: the hole that is played is not there`)
			nothingMissing(cem, set, when)
			game:finish({ "Roblox does not show", "Failed to load" })
		end
	end
end)

test("a late answer about the last hole does not end the evening at the clubhouse", function()
	-- The answer about the barn comes with the fourth load of files, five seconds after the end of this short match.
	local _, list = files({ "barn_" })
	local game = Game.launch({ seed = 3, place = realPlace(), badAssets = list, assetLatency = 7 })
	game:service("Match").house.holes = 1
	local ana = game:join("Ana")
	arrive(game, ana, 30)
	endMatch(game, ana)
	game:run(3)
	local before = library(ana).edition
	check(
		game:runUntil(function()
			checkEvening(ana)
			return library(ana).edition > before or game:state("Phase") ~= "Podium"
		end, 30),
		"there was no late answer"
	)
	equal(game:state("Phase"), "Podium")
	game:run(2)
	checkEvening(ana)
end)

test("a ball that is refused is replaced at once, not after the last hat", function()
	local place = realPlace()
	local set, list = files({ "ball_classic" })
	for _, option in { "badAssets", "slowAssets" } do
		local game = Game.launch({ seed = SEED, place = place, [option] = list, assetLatency = 2 })
		local ana = game:join("Ana")
		arrive(game, ana, 30)
		local gap = longestGap(game, ana, set, 14)
		check(gap <= 0.5, `{option}: the ball was invisible for {gap} s`)
		check(not library(ana):has("ball_classic_gloss"), `{option}: nobody noticed`)
	end
end)

test("icons and particles change when the answer about their pictures comes late", function()
	local set, list = files({ "icons", "sprite_" })
	local game = Game.launch({ seed = SEED, place = realPlace(), badAssets = list, assetLatency = 3 })
	local ana = game:join("Ana")
	arrive(game, ana, 30)
	check(
		game:runUntil(function()
			return library(ana):image("icons") == nil
		end, 30),
		"nobody noticed"
	)
	game:run(6) -- until the last sparks of before are gone
	nothingMissing(ana, set, "after the answers")
	local drawn = ana.client:exec(function()
		local count = 0
		for _, item in ana.client.player.PlayerGui:GetDescendants() do
			if item.Name == "Icon" and item:FindFirstChildWhichIsA("Frame") then
				count += 1
			end
		end
		return count
	end)
	check(drawn > 5, `only {drawn} icons are drawn in the simple way`)
end)

test("the ground comes back when the answer arrives after the game has begun", function()
	local place = realPlace()
	local first = firstHoles(place)
	local set, list = files({ `{first}_`, "ball_classic" })
	local game = Game.launch({ seed = SEED, place = place, badAssets = list, assetLatency = 10 })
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

-- Whether the land and water of something built are really in the world: then writing them once more changes nothing.
local function checkLand(person, built, what)
	local function cells()
		return person.client:exec(function(env)
			return env.workspace.Terrain:CountCells()
		end)
	end
	local before = cells()
	person.client:exec(function()
		built._land:write(function() end)
	end)
	check(before > 0, `{what}: there is no land and no water at all`)
	equal(cells(), before, `{what}: voxels`)
end

test("land and water stay when something is built again", function()
	local place = realPlace()
	for course, refused in { clover = "clover_1_land", cove = "cove_1_rail" } do
		local _, list = files({ refused })
		local game = Game.launch({ seed = SEED, place = place, badAssets = list })
		game:service("Match").chosen = { course = course, mode = "Classic" }
		local ana = game:join("Ana")
		arrive(game, ana, 30)
		game:run(0.5)
		equal(ana:hole().id, `{course}_1`)
		check(library(ana).edition > 0, `{course}: nothing was refused`)
		checkLand(ana, ana:hole().built, course)
	end

	local _, list = files({ "clubhouse_land" })
	local game = Game.launch({ seed = SEED, place = place, badAssets = list })
	game:service("Match").house.holes = 1
	local ana = game:join("Ana")
	arrive(game, ana, 30)
	check(
		game:runUntil(function()
			ana:putt()
			return game:state("Phase") == "Podium"
		end, 120),
		"the match ends"
	)
	game:run(3)
	local Clubhouse = ana:controller("Clubhouse")
	check(Clubhouse.open, "nobody sees the clubhouse")
	checkLand(ana, Clubhouse.built, "clubhouse")
end)

test("whoever plays does not notice that the hole is built again", function()
	-- The answer about the barn comes with the fourth load of files, about 40 seconds after the first request.
	local _, list = files({ "barn_" })
	local game = Game.launch({ seed = SEED, place = realPlace(), badAssets = list, assetLatency = 10 })
	local ana, ben = game:join("Ana"), nil
	arrive(game, ana, 30)
	ben = game:join("Ben", { viewport = { 1280, 720 } })
	arrive(game, ben, 40)
	local Camera, Controls, Holes =
		ana:controller("Camera"), ana:controller("Controls"), ana:controller("Holes")
	local first = ana:hole().built
	check(
		game:runUntil(function()
			return ana:canShoot() and Camera.mode == "Play"
		end, 20),
		"Ana cannot play"
	)
	check(ana:hole().built == first, "it was built again before anybody could play")
	-- Looks another way and holds the ball back.
	ana:act(function()
		Camera.yaw = 2
	end)
	game:run(1)
	ana.client:mouseMove(640, 300)
	ana.client:mouseDown()
	for step = 1, 10 do
		ana.client:mouseMove(640, 300 + step * 9)
		game:run(1 / 60)
	end
	check(Controls.aiming, "Ana does not aim")
	-- Ben has finished and plays for fun.
	local bensFirst = ben:hole().built
	ben:act(function()
		ben:controller("Holes").practise(ben:hole().data.tee + Vector3.new(0, 0.5, 0))
	end)
	local eye, jump = nil, 0
	local power = Controls.power
	check(
		game:runUntil(function()
			local now = ana.client:exec(function(env)
				return env.workspace.CurrentCamera.CFrame.Position
			end)
			jump = math.max(jump, if eye then (now - eye).Magnitude else 0)
			eye = now
			return ana:hole().built ~= first and ben:hole().built ~= bensFirst
		end, 60),
		"the hole was never built again"
	)
	game:run(0.5)
	check(jump < 0.5, `the camera jumped {jump} studs`)
	check(math.abs(Camera.yaw - 2) < 0.05, `it looks another way: {Camera.yaw}`)
	check(Controls.aiming, "the pull was dropped")
	check(math.abs(Controls.power - power) < 0.01, "the pull changed")
	equal(ana:mine("Strokes"), 0, "strokes")
	local practice = ben:controller("Holes").practice
	check(practice, "the practice ball is gone")
	check(practice.built == ben:hole().built, "the practice ball lies on the hole that is gone")
	ana.client:mouseUp()
	game:run(1)
	equal(ana:mine("Strokes"), 1, "strokes after letting go")
	check(Holes.current.built.done, "the hole is not finished")
end)

test("pictures of materials that are refused are not used either", function()
	local index = load("sim/lib/shot.luau").artIndex()
	local set, list = {}, {}
	for name in index.looks do
		set[`bogey://look/{name}`] = true
		table.insert(list, `bogey://look/{name}`)
	end
	local game = Game.launch({ seed = SEED, place = realPlace(), badAssets = list })
	local ana = game:join("Ana")
	arrive(game, ana, 30)
	game:run(1)
	check(not library(ana):hasLook("turf") and not library(ana):hasLook("shade"), "nobody noticed")
	nothingMissing(ana, set, "first hole")
end)

test("the interface shows our own icons, and nobody forgot to paint one", function()
	local game = Game.launch({ seed = SEED, place = realPlace() })
	local ana = game:join("Ana")
	arrive(game, ana, 30)
	game:run(5)
	local boxes = ana.client:exec(function(env)
		local found = {}
		for _, item in ana.client.player.PlayerGui:GetDescendants() do
			if item.Name == "Icon" and item:FindFirstChildWhichIsA("Frame") then
				table.insert(found, item:GetFullName())
			end
		end
		local Shapes = env.require(ana.client.player.PlayerScripts.Client.UI.Kit.Shapes)
		for name in Shapes do
			if not library(ana):icon(name) or not library(ana):icon(name, true) then
				table.insert(found, name)
			end
		end
		return found
	end)
	equal(table.concat(boxes, ", "), "", "still drawn from boxes")
	check(#shows(ana, { ["bogey://image/icons"] = true }) > 10, "nobody sees our icons")

	-- A sign for a sound shows the same picture as the button that makes it.
	for _, leftHanded in { false, true } do
		ana:act(function()
			ana:controller("Settings").set("captions", true)
			ana:controller("Settings").set("leftHanded", leftHanded)
		end)
		for _, kind in { "confetti", "horn", "clap", "wave", "dance", "aww" } do
			game:service("Channel").tellAll("React", { id = 1, kind = kind })
			game:run(0.4)
			local sign = ana.client.player.PlayerGui.Captions.Root:FindFirstChild("Caption")
			check(sign, `no sign for {kind}`)
			local picture = sign.Icon:FindFirstChildWhichIsA("ImageLabel")
			equal(picture.ImageRectOffset, library(ana):icon(kind).offset, kind)
			for _, problem in ana.client:checkLayout() do
				local text = `{problem.path} {problem.message}`
				check(not string.find(text, "Caption", 1, true), `left-handed {leftHanded}: {text}`)
			end
			game:run(2.5)
		end
	end
end)

test("the sign of a robot can be seen on every colour", function()
	local game = Game.launch({ seed = SEED, place = realPlace() })
	local ana = game:join("Ana")
	arrive(game, ana, 30)
	local function signs()
		local found = {}
		for _, item in ana.client.game.Workspace:GetDescendants() do
			if item.Name == "Sign" and item:FindFirstChildWhichIsA("ImageLabel") then
				table.insert(found, item:FindFirstChildWhichIsA("ImageLabel"))
			end
		end
		return found
	end
	check(
		game:runUntil(function()
			return #signs() > 0
		end, 30),
		"no robots, or without a sign"
	)
	for _, image in signs() do
		check(image.ImageColor3.G < 0.3, `a light picture on the coloured name: {image.ImageColor3}`)
	end
end)

test("one bad moment costs nobody the art, and what is approved later comes back", function()
	local place = realPlace()
	local _, list = files({ "clover_1_", "ball_classic", "icons" })
	local options = { seed = SEED, place = place, badAssets = list }
	local game = Game.launch(options)
	local ana = game:join("Ana")
	local function refusedOnce()
		return ana.client.player ~= nil
			and ana.client:exec(function(env)
				local provider = env.game:GetService("ContentProvider")
				return provider:GetAssetFetchStatus(list[1]).Name == "Failure"
			end)
	end
	check(game:runUntil(refusedOnce, 20), "nothing was refused")
	game.session.options.badAssets = {}
	arrive(game, ana, 30)
	game:run(3)
	local held = library(ana).held
	equal(next(held.meshes) or next(held.carriers), nil, "something was taken out")
	equal(#shows(ana, { ["bogey://mesh/clover_1_deck1_felt"] = true }), 1, "the lane that everybody sees")
	check(#shows(ana, { ["bogey://image/icons"] = true }) > 0, "nobody sees our icons")
	check(#shows(ana, { ["bogey://mesh/ball_classic_gloss"] = true }) > 0, "nobody sees our ball")

	game = Game.launch({ seed = SEED, place = place, badAssets = list })
	game:service("Match").house.holes = 1
	ana = game:join("Ana")
	arrive(game, ana, 30)
	game:run(1)
	local art = library(ana)
	check(not art:has("clover_1_deck1_felt") and art:image("icons") == nil, "nothing was taken out")
	game.session.options.badAssets = {}
	check(
		game:runUntil(function()
			ana:putt()
			return game:state("Phase") == "Podium"
		end, 120),
		"the match ends"
	)
	game:run(8)
	check(art:has("clover_1_deck1_felt") and art:image("icons") ~= nil, "it did not come back")
	equal(next(art.held.meshes), nil, "meshes that are still held back")
	equal(next(art.held.carriers), nil, "pictures that are still held back")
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
	local letter = screen(ana).Sheet.Stage.BOGEY.B.Front
	local before = letter.AbsolutePosition
	game:run(0.4)
	equal(letter.AbsolutePosition, before)
	game:finish()
end)

T.finish()
