-- Effects, celebrations and the air. Run from the project root:
--   tools/test_place.sh && rosim tests/effects.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local Vector3 = Game.Vector3
local test, check, equal = T.test, T.check, T.equal

local FORWARD = Vector3.new(0, 0, -1)
local UP = Vector3.new(0, 1, 0)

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
	game:run(1)
	return game, ana
end

local function fx(person, name)
	return person:act(function(env)
		return env.require(env.game:GetService("Players").LocalPlayer.PlayerScripts.Client.Fx[name])
	end)
end

-- Bursts that this person saw since `from`: sprite name -> particles.
local function seen(game, person, from)
	local sprites, total = {}, 0
	for _, entry in game.session.vfxLog do
		if entry.peer == person.client and entry.kind == "Emit" and entry.time >= from then
			sprites[entry.name] = (sprites[entry.name] or 0) + entry.count
			total += entry.count
		end
	end
	return sprites, total
end

-- What happens to a ball, as the simulation would report it.
local function happen(person, kind, fields)
	person:act(function()
		local Holes = person:controller("Holes")
		local hole = Holes.current
		local event = {
			kind = kind,
			tick = 0,
			pos = hole.data.tee + UP,
			normal = UP,
			speed = 40,
			surface = 1,
		}
		for name, value in fields or {} do
			event[name] = value
		end
		Holes.happened:fire(fields and fields.id or 1, event, hole)
	end)
end

test("every event has its answer, and nothing is left behind", function()
	local game, ana = start()
	local expected = {
		Bounce = "confetti",
		Land = "puff",
		Kick = "star",
		Boost = "dot",
		Portal = "swirl",
		CannonLoad = "spark",
		CannonFire = "flame",
		Splash = "droplet",
		Out = "puff",
		Respawn = "ring",
		LipOut = "swirl",
		BallHit = "star",
		BubblePop = "bubble",
		Sink = "ring",
	}
	for kind, sprite in expected do
		local from = game.session.now
		happen(ana, kind)
		game:run(1)
		local sprites, total = seen(game, ana, from)
		check(sprites[sprite], `{kind} shows no {sprite}`)
		check(total < 90, `{kind} throws {total} particles`)
	end
	game:run(4)
	equal(fx(ana, "Celebrations").running(), 0, "celebrations still running")
	equal(fx(ana, "Figures").shown(), 0, "figures left")
	equal(fx(ana, "Ribbons").used(), 0, "ribbons left")
	equal(fx(ana, "Bursts").alive(), 0, "particles counted for ever")
	game:finish()
end)

-- Where this person saw something burst since `from`.
local function places(game, person, from)
	local list = {}
	for _, entry in game.session.vfxLog do
		if entry.peer == person.client and entry.kind == "Emit" and entry.time >= from then
			table.insert(list, entry.position)
		end
	end
	return list
end

local function isAmong(list, place)
	for _, other in list do
		if (other - place).Magnitude < 0.1 then
			return true
		end
	end
	return false
end

test("a new burst is not lost when one frame takes longer than it waits", function()
	-- An emitter that came into the world in the same frame shows nothing; the simulator warns about it. Every look at the
	-- clock takes a while on this device.
	local game, ana = start()
	ana.client.options.busy = 0.05
	local place = Vector3.new(0, 5, -20)
	local from = game.session.now
	ana:act(function(env)
		local Client = env.game:GetService("Players").LocalPlayer.PlayerScripts.Client
		local stop
		stop = env.require(Client.Frame).on("Input", function()
			stop()
			env.require(Client.Fx.Bursts).play("cannon", place)
		end)
	end)
	game:run(10)
	check(isAmong(places(game, ana, from), place), "nothing is seen")
	game:finish()
end)

test("two new bursts right after each other appear where they belong", function()
	local game, ana = start()
	local from = game.session.now
	local first, second = Vector3.new(0, 5, -20), Vector3.new(30, 5, -20)
	fx(ana, "Bursts").play("cannon", first)
	game:run(1 / 60)
	fx(ana, "Bursts").play("cannon", second)
	game:run(1)
	local list = places(game, ana, from)
	check(isAmong(list, second), "nothing is seen at the second place")
	check(isAmong(list, first), "the second burst has taken the first one along")
	game:finish()
end)

test("a shot gives off dust, also that of somebody else", function()
	local game, ana = start()
	local ben = game:join("Ben", { userId = 102 })
	game:runUntil(function()
		return ben:canShoot()
	end, 15)
	game:run(2)
	local from = game.session.now
	ana:shoot(FORWARD, 0.5)
	game:run(0.1)
	check(seen(game, ana, from).puff, "Ana sees no dust")
	game:run(0.5)
	check(seen(game, ben, from).puff, "Ben sees nothing of Ana's putt")
	game:finish()
end)

test("all celebrations, big and small, on every quality level", function()
	local game, ana = start()
	local Effects = ana:controller("Effects")
	local ids = ana:act(function(env)
		local ids = {}
		local shared = env.game:GetService("ReplicatedStorage").Shared
		for _, entry in env.require(shared.Catalog).list("Celebration") do
			table.insert(ids, entry.id)
		end
		return ids
	end)
	check(#ids >= 9, "the catalog has lost celebrations")
	for level = 1, 3 do
		ana:act(function(env)
			env.require(env.game:GetService("Players").LocalPlayer.PlayerScripts.Client.Quality).level = level
		end)
		for index, id in ids do
			local from = game.session.now
			ana:act(function()
				Effects.celebrate(id, Vector3.new(0, 5, -20), { ace = index % 3 == level - 1 })
			end)
			game:run(0.6)
			local _, total = seen(game, ana, from)
			check(fx(ana, "Figures").shown() + total > 0, `{id} shows nothing`)
			check(level > 1 or fx(ana, "Bursts").alive() <= 300, `{id} is too much for a small phone`)
			game:run(1)
		end
		check(fx(ana, "Bursts").alive() < 900, "too many particles")
	end
	ana:act(function()
		Effects.celebrate("something nobody made", Vector3.new(0, 5, -20))
	end)
	game:run(5)
	equal(fx(ana, "Figures").shown(), 0, "figures left")
	equal(fx(ana, "Ribbons").used(), 0, "ribbons left")
	local world = ana.client.game.Workspace
	for _, part in world:GetDescendants() do
		check(
			not part:IsA("BasePart") or part.Position.Y > world.FallenPartsDestroyHeight,
			`{part:GetFullName()} waits where Roblox takes parts away`
		)
	end
	game:finish()
end)

test("twelve balls drop at once", function()
	local game, ana = start()
	local Racers = game:service("Racers")
	for index = 1, 11 do
		local bot = Racers.add(nil, `Bot {index}`)
		game:service("Balls").tee(bot)
		Racers.setStatus(bot, "Playing")
	end
	game:run(1)
	local from = game.session.now
	for id = 1, 12 do
		happen(ana, "Sink", { id = id })
	end
	game:run(0.5)
	check(fx(ana, "Celebrations").running() <= 5, "too many celebrations at once")
	local _, total = seen(game, ana, from)
	check(total < 900, `{total} particles`)
	game:run(5)
	equal(fx(ana, "Figures").shown(), 0, "figures left")
	game:finish()
end)

test("two friends who finish together get their ribbon, strangers do not", function()
	local game, ana = start()
	local ben = game:join("Ben", { userId = 102, friends = { 101 } })
	local cleo = game:join("Cleo", { userId = 103 })
	game:run(6)
	local Celebrations = fx(ana, "Celebrations")
	local duos = 0
	local real = Celebrations.duo
	Celebrations.duo = function(...)
		duos += 1
		return real(...)
	end
	local ids = {}
	for index, person in { ana, ben, cleo } do
		ids[index] = person:controller("State").myId()
	end
	happen(ana, "Sink", { id = ids[1] })
	game:run(1)
	happen(ana, "Sink", { id = ids[3] })
	game:run(1)
	equal(duos, 0, "a duo of strangers")
	happen(ana, "Sink", { id = ids[2] })
	game:run(2)
	equal(duos, 1, "Ana and Ben are friends")
	game:run(4)
	equal(fx(ana, "Ribbons").used(), 0, "ribbons left")
	game:finish()
end)

test("a hole in one takes the camera and gives it back", function()
	local game, ana = start()
	local Camera = ana:controller("Camera")
	game:service("Racers").set(game:service("Racers").byId(1), "Strokes", 1)
	game:run(0.3)
	happen(ana, "Sink")
	game:run(0.6)
	equal(Camera.mode, "Show", "no slow moment")
	check(ana.client.workspace.CurrentCamera:FindFirstChild("Ace"), "the light does not change")
	game:run(3.5)
	check(Camera.mode ~= "Show", "the camera never came back")
	check(not ana.client.workspace.CurrentCamera:FindFirstChild("Ace"), "the light stays strange")

	ana:controller("Settings").set("reduceMotion", true)
	game:run(0.7)
	happen(ana, "Sink")
	game:run(0.6)
	check(Camera.mode ~= "Show", "a camera move for somebody who wants none")
	game:run(3)
	game:finish()
end)

test("the air belongs to the course and follows the camera", function()
	local game, ana = start()
	local function air()
		for _, part in ana.client.workspace.Weather:GetChildren() do
			if string.find(part.Name, "^Air_") then
				return part
			end
		end
		return nil
	end
	local part = air()
	check(part and part.Name == "Air_pollen", "Clover Hills without pollen")
	local away = part.Position - ana.client.workspace.CurrentCamera.CFrame.Position
	check(away.Magnitude < 40, `the air is {away.Magnitude} studs away`)
	local high = part:FindFirstChildOfClass("ParticleEmitter").Rate
	ana:act(function(env)
		env.require(env.game:GetService("Players").LocalPlayer.PlayerScripts.Client.Quality).level = 1
	end)
	game:run(1)
	check(part:FindFirstChildOfClass("ParticleEmitter").Rate < high / 2, "as much pollen as before")
	for _, name in { "snow", "spray", "fireflies", "stardust" } do
		ana:controller("Weather").air(name)
		game:run(0.5)
		equal(air().Name, `Air_{name}`)
	end
	ana:controller("Weather").air(nil)
	game:run(0.5)
	equal(air().Name, "Air_pollen")
	game:finish()
end)

test("a prop that was hit swells and stands as before", function()
	local game, ana = start()
	local parts, marker = {}, nil
	ana:act(function(env)
		local model = env.Instance.new("Model")
		for index = 1, 2 do
			local part = env.Instance.new("Part")
			part.Name = "tint"
			part.Size = Vector3.new(2, 1, 2)
			part.CFrame = env.CFrame.new(3, index, -5)
			part.Parent = model
			parts[index] = part
		end
		model.Parent = env.workspace
		marker = { prop = "bumper", model = model, cframe = env.CFrame.new(3, 0, -5), moving = false }
	end)
	local Pops = fx(ana, "Pops")
	ana:act(function()
		equal(Pops.find({ marker }, Vector3.new(4.2, 1, -5), 0.5), marker, "not found")
		equal(Pops.find({ marker }, Vector3.new(9, 1, -5), 0.5), nil, "found far away")
		Pops.play(marker, 0.2, Vector3.new(0, 0, 1))
	end)
	game:run(0.08)
	check(parts[1].Size.X > 2.05, "it does not swell")
	check(parts[1].Position.Z > -5, "it does not jump back")
	game:run(1)
	equal(parts[1].Size, Vector3.new(2, 1, 2))
	check((parts[2].Position - Vector3.new(3, 2, -5)).Magnitude < 1e-3, "it stands somewhere else")
	game:finish()
end)

test("every effect that a hole may ask for exists, also on things that move", function()
	local game, ana = start()
	local Weather = ana:controller("Weather")
	local names = "torch candle chimney_smoke steam sparks embers fireflies pollen leaves bubbles mist splash_idle "
		.. "snow_gust ice_glitter magic_dust portal wind cannon_fuse stardust ghost_wisp confetti_idle"
	local camera = ana.client.workspace.CurrentCamera
	local built = { done = true, effects = {}, props = {}, hole = { id = "test" } }
	for name in string.gmatch(names, "%S+") do
		table.insert(
			built.effects,
			{ effect = name, scale = 1, cframe = camera.CFrame, moving = name == "torch" }
		)
	end
	local before = #ana.client.workspace.Weather:GetChildren()
	local undress = ana:act(function()
		return Weather.dress(built)
	end)
	game:run(1)
	local folder = ana.client.workspace.Weather
	equal(#folder:GetChildren() - before, #built.effects, "markers without an effect")
	for _, part in folder:GetChildren() do
		check(part:FindFirstChildOfClass("ParticleEmitter").Enabled, `{part.Name} is off although it is near`)
	end
	built.effects[1].cframe += Vector3.new(0, 3, 0)
	game:run(0.1)
	check(
		(folder.torch.Position - built.effects[1].cframe.Position).Magnitude < 0.01,
		"the torch stays behind"
	)
	ana:act(undress)
	equal(#folder:GetChildren(), before, "effects left behind")
	game:finish()
end)

test("a whole hole with real shots, then the next one", function()
	local game, ana = start()
	local ben = game:join("Ben", { userId = 102, input = "Touch", viewport = { 851, 392 } })
	game:runUntil(function()
		return ben:canShoot()
	end, 15)
	for turn = 1, 8 do
		for _, person in { ana, ben } do
			if person:canShoot() then
				local angle = turn * 1.3
				person:shoot(Vector3.new(math.sin(angle), 0, -math.cos(angle)), 0.35 + turn % 3 * 0.3)
			end
		end
		game:run(3)
	end
	local serial = game:state("HoleSerial")
	game.session:removeClient(ben.client)
	game:service("Match").cut = "Hole"
	check(
		game:runUntil(function()
			return game:state("HoleSerial") > serial and ana:canShoot()
		end, 30),
		"the next hole never came"
	)
	game:run(1)
	equal(fx(ana, "Figures").shown(), 0, "figures of the last hole")
	game:finish()
end)

T.finish()
