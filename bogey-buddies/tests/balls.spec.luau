-- The balls on the screen, what they wear, and the shop's previews. Run from the project root:
--   tools/test_place.sh && rosim tests/balls.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local Vector3 = Game.Vector3
local test, check, equal = T.test, T.check, T.equal

local FORWARD = Vector3.new(0, 0, -1)

local function start(options)
	local game = Game.launch(options)
	game:service("Match").house.bots = false -- each test brings the balls it needs
	local ana = game:join("Ana", { userId = 101 })
	check(
		game:runUntil(function()
			return ana:canShoot() and ana:controller("Balls").position(1) ~= nil
		end, 15),
		"Ana has no ball after 15 s"
	)
	game:run(0.6)
	return game, ana
end

local function folderOf(person)
	return person.client.workspace:FindFirstChild("Balls")
end

local function wear(game, id, looks)
	local Racers = game:service("Racers")
	for name, value in looks do
		Racers.set(Racers.byId(id), name, value)
	end
end

local function act(game, id, kind, fields)
	game:service("Balls").act(game:service("Racers").byId(id), kind, fields)
end

local function addBot(game, name)
	local Racers = game:service("Racers")
	local bot = Racers.add(nil, name)
	game:service("Balls").tee(bot)
	Racers.setStatus(bot, "Playing")
	return bot
end

-- The parts of a ball (with hat) that can be seen.
local function visible(model)
	local parts = {}
	for _, part in model:GetChildren() do
		if part.LocalTransparencyModifier < 0.99 then
			table.insert(parts, part)
		end
	end
	return parts
end

local function core(model)
	local best
	for _, part in model:GetChildren() do
		if part.CastShadow and (best == nil or part.Size.Magnitude > best.Size.Magnitude) then
			best = part
		end
	end
	return best
end

test("the catalog is complete and consistent", function()
	local game, ana = start()
	ana:act(function(env)
		local shared = env.game:GetService("ReplicatedStorage").Shared
		local Catalog = env.require(shared.Catalog)
		local Profile = env.require(shared.Profile)
		local least = { Skin = 28, Hat = 14, Trail = 14, Celebration = 8 }
		local seen = {}
		for _, kind in Catalog.KINDS do
			local list = Catalog.list(kind)
			check(#list >= least[kind], `only {#list} of kind {kind}`)
			check(#Catalog.free(kind) >= 2, `{kind}: nothing to start with`)
			for _, entry in list do
				local key = entry.key
				check(not seen[key] and not seen[entry.name], `{key} exists twice`)
				seen[key], seen[entry.name] = true, true
				equal(Catalog.get(kind, entry.id), entry, `get {key}`)
				equal(Catalog.byKey(key), entry, `byKey {key}`)
				check(entry.tier >= 1 and entry.tier <= 4 and entry.level >= 1, `{key}: tier or level`)
				local ways = (if entry.free then 1 else 0)
					+ (if entry.price > 0 then 1 else 0)
					+ (if entry.unlock then 1 else 0)
				equal(ways, 1, `ways to get {key}`)
				check(entry.price == 0 or (entry.price >= 100 and entry.price <= 3000), `{key}: price`)
				check(not entry.unlock or #entry.unlock.text > 5, `{key}: nobody knows how to get it`)
				for _, colour in entry.colours do
					check(string.match(colour, "^%x%x%x%x%x%x$"), `{key}: colour {colour}`)
				end
				if kind == "Skin" or kind == "Hat" then
					check(#entry.look > 80, `{key}: the artist needs more words`)
				end
			end
		end

		local fresh = Profile.new()
		for kind, id in fresh.equipped do
			local entry = Catalog.get(kind, id)
			check(id == "" or (entry and Catalog.owned(entry, fresh)), `a newcomer wears {kind} {id}`)
		end
		equal(Catalog.get("Skin", "nonsense"), nil, "something unknown")
		local duo, gold = Catalog.get("Trail", "duo"), Catalog.get("Skin", "gold")
		check(not Catalog.owned(duo, fresh), "duo needs a friend")
		fresh.stats.friendMatches = 3
		check(Catalog.reached(duo, fresh), "duo was earned")
		fresh.best = {
			clover = { strokes = 20, medal = "gold" },
			cove = { strokes = 20, medal = "gold" },
			frost = { strokes = 30, medal = "silver" },
		}
		local done, have, need = Catalog.reached(gold, fresh)
		check(not done and have == 2 and need == 3, "two of three gold medals")
		check(Catalog.reached(Catalog.get("Skin", "snowglobe"), fresh), "silver in Frosty Hollow")
		check(not Catalog.reached(Catalog.get("Trail", "ghost"), fresh), "nothing in Midnight Manor")
		fresh.xp = 100
		check(Catalog.reached(Catalog.get("Hat", "cone"), fresh), "level 2")
	end)
	game:finish()
end)

test("a ball rolls as far as it moves and carries its hat upright", function()
	local game, ana = start()
	game:join("Ben").asleep = true -- so that the hole goes on when Ana's ball is in the cup
	wear(game, 1, { Skin = "wood", Hat = "tophat" })
	game:run(0.6)
	local model = ana:controller("Balls").model(1)
	local ball = core(model)
	local hat
	for _, part in model:GetChildren() do
		hat = if part.Position.Y > ball.Position.Y + 0.6 then part else hat
	end
	check(hat, "no hat on the ball")
	check(ana:shoot(FORWARD, 0.3), "the ball was not hit")
	game:run(0.6) -- the first moment is squashed
	local from, turned, before = ball.Position, 0, ball.CFrame
	for _ = 1, 20 do
		game:run(1 / 60)
		local _, angle = (ball.CFrame * before:Inverse()):ToAxisAngle()
		turned += angle
		before = ball.CFrame
		check(hat.Position.Y > ball.Position.Y + 0.4, "the hat rolled off")
		check(math.abs(hat.CFrame.RightVector.Y) > 0.85, "the hat does not stand upright")
	end
	local way = (ball.Position - from).Magnitude
	check(way > 1.5, `the ball rolled only {way} studs`)
	T.near(turned * 0.5, way, way * 0.05, "rolled length")
	check((ana:controller("Balls").position(1) - ball.Position).Magnitude < 1e-3, "Balls.position")
	check(ana:controller("Balls").velocity(1).Z < -1, "Balls.velocity")

	game:run(6)
	local writes = 0
	for _, part in folderOf(ana):GetDescendants() do
		if part:IsA("BasePart") then
			part.Changed:Connect(function()
				writes += 1
			end)
		end
	end
	game:run(1)
	equal(writes, 0, "changes while everything lies still")
	equal(ana:controller("Balls").velocity(1).Magnitude, 0, "speed at rest")
	game:finish()
end)

test("everything in the catalog can be worn, also what does not exist", function()
	local game, ana = start()
	addBot(game, "Bolt")
	local names = { Skin = {}, Hat = {}, Trail = {} }
	ana:act(function(env)
		local Catalog = env.require(env.game:GetService("ReplicatedStorage").Shared.Catalog)
		for kind, list in names do
			for _, entry in Catalog.list(kind) do
				table.insert(list, entry.id)
			end
			table.insert(list, "nonsense")
			table.insert(list, "")
		end
	end)
	local Balls = ana:controller("Balls")
	for index = 1, #names.Skin do
		local looks = {}
		for kind, list in names do
			looks[kind] = list[(index - 1) % #list + 1]
		end
		wear(game, 1 + index % 2, looks)
		if index % 6 == 0 then
			act(game, 1, "Push", { yaw = index * 9000 % 65536, power = 24 })
			act(game, 2, "Hop", { power = 25 })
		end
		game:run(0.2)
		for id = 1, 2 do
			local ball = core(Balls.model(id))
			check(ball, `no ball with {looks.Skin}`)
			local size = ball.Size
			check(math.max(size.X, size.Y, size.Z) < 1.6, `{looks.Skin} is {size} big`)
			check((ball.Position - Balls.position(id)).Magnitude < 0.3, `{looks.Skin} is somewhere else`)
		end
	end
	check(#folderOf(ana):GetChildren() == 2, "one folder per ball")
	game:run(1)
	game:finish()
end)

test("in the cup, lost, frozen, in a bubble, big and odd", function()
	local game, ana = start()
	local bot = addBot(game, "Bolt")
	wear(game, 2, { Hat = "party" })
	game:run(0.6)
	local Balls = ana:controller("Balls")
	local model = Balls.model(2)
	local normal = #visible(model)
	check(normal > 1, "the ball of the bot cannot be seen")
	local plain = core(model).Size.X

	act(game, 2, "Set", { field = "radius", value = 0.8 })
	game:run(1)
	T.near(core(model).Size.X, plain * 1.6, 0.02, "a big ball")
	act(game, 2, "Set", { field = "radius", value = 0.5 })
	act(game, 2, "Set", { field = "bubble", value = 1 })
	game:run(1)
	check(#visible(model) > normal, "no bubble")
	act(game, 2, "Set", { field = "bubble", value = 0 })
	act(game, 2, "Set", { field = "wobble", value = 30 })
	game:run(0.5)
	equal(core(model).LocalTransparencyModifier, 1, "the ball itself while it has another shape")
	act(game, 2, "Set", { field = "wobble", value = 0 })
	game:run(0.5)
	equal(#visible(model), normal, "parts after all that")
	T.near(core(model).Size.X, plain, 1e-3, "size after all that")

	-- Ice Lock stops a ball in the air.
	act(game, 2, "Hop", { power = 40 })
	game:run(0.25)
	act(game, 2, "Freeze")
	game:run(0.4)
	check(#visible(model) > normal, "no ice")
	local shadows = 0
	for _, part in folderOf(ana).Ball2:GetChildren() do
		shadows += if part.Name == "Shadow" and part.Transparency < 0.95 then 1 else 0
	end
	check(shadows > 0, "no shadow below a ball in the air")

	-- Over the wall and away: it shrinks, and comes back at the last place.
	act(game, 2, "Place", { pos = game:service("Balls").hole.data.tee + Vector3.new(0, 0.5, 0) })
	game:run(0.5)
	act(game, 2, "Hop", { power = 60 })
	act(game, 2, "Push", { yaw = 16384, power = 60 })
	local BallSim = ana:act(function(env)
		return env.require(env.game:GetService("ReplicatedStorage").Shared.Physics.BallSim)
	end)
	local Service = game:service("Balls")
	check(
		game:runUntil(function()
			return Service.of(bot).state == BallSim.HAZARD
		end, 8),
		"the ball was not lost"
	)
	game:run(0.4)
	equal(#visible(model), 0, "parts of a lost ball")
	game:run(1.2)
	equal(#visible(model), normal, "parts of a ball that came back")

	local cup = Service.hole.data.cupPos
	act(game, 2, "Place", { pos = cup + Vector3.new(0, 0.6, 1.4) })
	game:run(0.2)
	act(game, 2, "Push", { yaw = 0, power = 4 })
	check(
		game:runUntil(function()
			return Service.of(bot).state == BallSim.SUNK
		end, 5),
		"the ball did not sink"
	)
	game:run(0.4)
	check(#visible(model) > 0, "one wants to see it drop")
	game:run(1.5)
	equal(#visible(model), 0, "parts of a ball that is done")

	-- Somebody who joins now does not see it either.
	local ben = game:join("Ben", { userId = 102 })
	game:runUntil(function()
		return ben:canShoot()
	end, 10)
	game:run(1)
	equal(#visible(ben:controller("Balls").model(2)), 0, "parts of a ball that was done before")
	game:finish()
end)

test("names, friends and robots", function()
	local game, ana = start()
	local ben = game:join("Ben", { userId = 102, friends = { 101 } })
	local cem = game:join("Cem", { userId = 103 })
	addBot(game, "A bot with a very long name")
	game:run(3)
	local function tagOf(id)
		local folder = folderOf(ana):FindFirstChild(`Ball{id}`)
		return folder and folder.Carrier:FindFirstChild("NameTag")
	end
	equal(tagOf(1), nil, "a name above the own ball")
	local ids = {}
	for _, racer in game:service("Racers").list do
		ids[racer.name] = racer.id
	end
	for _, name in { "Ben", "Cem" } do
		check(tagOf(ids[name]), `no name above {name}`)
		equal(tagOf(ids[name]).Pill.Label.Text, name, "name")
	end
	check(tagOf(ids.Ben).Pill:FindFirstChild("Sign"), "Ben is a friend")
	check(not tagOf(ids.Cem).Pill:FindFirstChild("Sign"), "Cem is not")
	local robot = tagOf(ids["A bot with a very long name"])
	check(robot.Pill:FindFirstChild("Sign"), "no robot")
	check(utf8.len(robot.Pill.Label.Text) <= 16, "long names are cut")

	cem:leave()
	game:run(1)
	equal(ana:controller("Balls").position(ids.Cem), nil, "the ball of somebody who left")
	equal(folderOf(ana):FindFirstChild(`Ball{ids.Cem}`), nil, "what is left of it")
	local dan = game:join("Dan", { userId = 104 })
	game:run(3)
	equal(tagOf(ids.Cem).Pill.Label.Text, "Dan", "the next one with that number")
	check(dan:canShoot() and ben:canShoot(), "both can play")
	game:finish()
end)

test("nothing breaks when Roblox does not say who is a friend", function()
	local game, ana = start({ friends = { fail = true } })
	game:join("Ben", { userId = 102, friends = { 101 } })
	game:run(3)
	check(folderOf(ana):FindFirstChild("Ball2").Carrier.NameTag, "Ben has no name")
	game:finish()
end)

test("reduced motion: no squashing, no swinging", function()
	local game, ana = start()
	wear(game, 1, { Hat = "tophat" })
	ana:controller("Settings").set("reduceMotion", true)
	game:run(1)
	local ball = core(ana:controller("Balls").model(1))
	local soft = 0
	ball.ChildAdded:Connect(function()
		soft += 1
	end)
	act(game, 1, "Hop", { power = 60 })
	game:run(2)
	equal(soft, 0, "times the ball was squashed")
	ana:controller("Settings").set("reduceMotion", false)
	act(game, 1, "Hop", { power = 60 })
	game:run(2)
	check(soft > 0, "a ball that lands hard is squashed")
	game:run(4) -- until it has stopped bouncing
	equal(#ball:GetChildren(), 0, "round again afterwards")
	game:finish()
end)

test("reduced motion: a ball that is put back while it rolls is drawn where it lies", function()
	local game, ana = start()
	ana:controller("Settings").set("reduceMotion", true)
	game:run(1)
	local function rests()
		return ana:canShoot()
	end
	check(ana:shoot(-FORWARD, 0.1), "a short shot")
	game:run(0.5)
	check(game:runUntil(rests, 8), "it does not come to rest")
	local before = ana:ball().pos
	check(ana:shoot(FORWARD, 0.3), "a longer one")
	game:run(1.1) -- it has hit nothing: after a bounce it is drawn in any case
	check(
		before.Z - ana:ball().pos.Z > 12 and not rests(),
		"it does not roll, or a jump back would be too short"
	)
	game:service("Balls").putBack(game:service("Racers").byId(1))
	game:run(1.5)
	check((ana:ball().pos - before).Magnitude < 0.1, "it is not where it was before the shot")
	local model = ana:controller("Balls").model(1)
	for _, part in { core(model), folderOf(ana):FindFirstChild("Ball1").Carrier } do
		local apart = (part.Position - ana:hole().origin - ana:ball().pos).Magnitude
		check(apart < 1, `{part.Name} is drawn {apart} studs away`)
	end
	game:finish()
end)

test("previews for the shop turn while somebody looks at them", function()
	local game, ana = start()
	local Balls = ana:controller("Balls")
	local kinds = { Skin = "marble", Hat = "propeller", Trail = "duo", Celebration = "planes" }
	local previews, list = {}, nil
	ana:act(function(env)
		local gui = env.Instance.new("ScreenGui")
		list = env.Instance.new("ScrollingFrame")
		list.Size = env.UDim2.fromOffset(200, 200)
		list.CanvasSize = env.UDim2.fromOffset(200, 2000)
		list.Parent = gui
		for kind, id in kinds do
			local cell = env.Instance.new("Frame")
			cell.Size = env.UDim2.fromOffset(100, 100)
			previews[kind] = Balls.preview(kind, id)
			previews[kind].Parent = cell
			cell.Parent = list
		end
		Balls.preview("Skin", "nonsense").Parent = list
		Balls.preview("Trail", "nonsense").Parent = list
		gui.Parent = env.game:GetService("Players").LocalPlayer.PlayerGui
	end)
	game:run(0.5)
	local view = previews.Skin:FindFirstChildWhichIsA("ViewportFrame", true)
	local function moves()
		local before = view.CurrentCamera.CFrame
		game:run(0.5)
		return view.CurrentCamera.CFrame ~= before
	end
	check(moves(), "the ball does not turn")
	previews.Skin:SetAttribute("Still", true)
	check(not moves(), "it was told to keep still")
	previews.Skin:SetAttribute("Still", nil)
	previews.Skin.Parent.Position = list.Position
		+ ana:act(function(env)
			return env.UDim2.fromOffset(0, 1500)
		end)
	game:run(0.5)
	check(not moves(), "nobody can see it")
	previews.Skin.Parent.Position = list.Position
	list.Visible = false
	game:run(0.5)
	check(not moves(), "the list is hidden")
	list.Visible = true
	game:run(0.5)
	check(moves(), "it turns again")
	for _, preview in previews do
		preview:Destroy()
	end
	list.Parent:Destroy()
	game:run(0.5)
	game:finish()
end)

test("twelve balls over several holes leave nothing behind", function()
	local game, ana = start({ seed = 5 })
	local trails = { "ribbon", "rainbow", "stitches", "paint", "footprints", "bubbles", "duo", "aurora" }
	for number = 2, 12 do
		local bot = addBot(game, `Bot {number}`)
		wear(game, bot.id, { Trail = trails[number % #trails + 1], Hat = "party" })
	end
	game:run(1)
	local function count()
		return #folderOf(ana):GetDescendants()
	end
	local before = nil
	for _ = 1, 3 do
		local number = game:state("HoleNumber")
		for id = 1, 12 do
			act(game, id, "Push", { yaw = id * 5461, power = 30 })
			act(game, id, "Hop", { power = 30 })
		end
		game:run(1.5)
		local Racers = game:service("Racers")
		for _, racer in Racers.list do
			act(
				game,
				racer.id,
				"Place",
				{ pos = game:service("Balls").hole.data.cupPos + Vector3.new(0, 0.7, 0) }
			)
			act(game, racer.id, "Push", { yaw = 0, power = 3 })
		end
		check(
			game:runUntil(function()
				return game:state("HoleNumber") ~= number and game:state("Phase") == "Play"
			end, 40),
			`hole {number} did not end`
		)
		game:run(1)
		local now = count()
		check(before == nil or now <= before + 24, `{now} instances after a hole, {before} before`) -- shadows are made once
		before = math.max(before or 0, now)
	end
	game:finish()
end)

T.finish()
