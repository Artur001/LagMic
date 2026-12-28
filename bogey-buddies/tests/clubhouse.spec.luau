-- Avatars: the platform beside the hole, the podium, the clubhouse and reactions, over whole matches with people who
-- come and go. Run from the project root:
--   tools/test_place.sh && rosim tests/clubhouse.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local Vector3 = Game.Vector3
local test, check, equal = T.test, T.check, T.equal

local FORWARD = Vector3.new(0, 0, -1)
local CLUBHOUSE = Vector3.new(0, 100, 8000)
local SETTLED = 2 -- seconds after which every avatar stands where it belongs

local function launch(seed)
	-- How long one of the library's sounds is; the sound controller plays a part of it.
	return Game.launch({ seed = seed, assetLengths = { ["rbxassetid://9112766203"] = 80 } })
end

local function player(game, name)
	return game.server.game.Players:FindFirstChild(name)
end

-- The avatar as the server has it: root part, humanoid.
local function avatar(game, name)
	local character = player(game, name) and player(game, name).Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root, character and character:FindFirstChildOfClass("Humanoid")
end

-- The frame, width and depth of the platform of the current hole.
local function platform(game)
	return game.server:exec(function(env)
		local Content = env.require(env.game:GetService("ReplicatedStorage").Shared.Content)
		local row = Content.hole(game:state("HoleId")).gallery
		local frame = env.CFrame.new(Content.origin(game:state("Slot")))
			* env.CFrame.new(row[1], row[2], row[3])
			* env.CFrame.fromOrientation(math.rad(row[4]), math.rad(row[5]), math.rad(row[6]))
		return frame, row[7], row[8]
	end)
end

local function names(game)
	local list = {}
	for _, person in game.people do
		table.insert(list, person.name)
	end
	return list
end

-- Everybody stands on the platform, held, upright, apart from each other and looking at the hole.
local function checkGallery(game, when)
	local frame, width, depth = platform(game)
	local places = {}
	for _, name in names(game) do
		local root, humanoid = avatar(game, name)
		check(root, `{when}: {name} has no avatar`)
		local at = frame:PointToObjectSpace(root.Position)
		check(
			math.abs(at.X) < width / 2 - 1 and math.abs(at.Z) < depth / 2 - 1,
			`{when}: {name} is not on the platform but at {at}`
		)
		check(math.abs(at.Y - 3) < 0.05, `{when}: {name} floats or sinks: {at.Y}`)
		check(root.Anchored, `{when}: {name} is not held`)
		equal(humanoid.WalkSpeed, 0, `{when}: walk speed of {name}`)
		equal(humanoid.JumpHeight, 0, `{when}: jump height of {name}`)
		check(root.CFrame.LookVector:Dot(frame.LookVector) > 0.99, `{when}: {name} looks away`)
		for other, place in places do
			check((place - at).Magnitude > 2.4, `{when}: {name} stands inside {other}`)
		end
		places[name] = at
	end
	return places
end

local function checkClubhouse(game, when)
	for _, name in names(game) do
		local root, humanoid = avatar(game, name)
		check(root, `{when}: {name} has no avatar`)
		local at = root.Position - CLUBHOUSE
		check(
			math.abs(at.X) < 30 and math.abs(at.Z) < 30,
			`{when}: {name} is not in the clubhouse but at {at}`
		)
		check(at.Y > 2.9 and at.Y < 8, `{when}: {name} floats or sinks: {at.Y}`)
		check(not root.Anchored, `{when}: {name} cannot walk`)
		equal(humanoid.WalkSpeed, 16, `{when}: walk speed of {name}`)
	end
end

local function racer(game, name)
	for _, record in game.server.game.ReplicatedStorage.Match.Racers:GetChildren() do
		if record:GetAttribute("DisplayName") == name then
			return record
		end
	end
	return nil
end

-- Everybody putts until the condition holds.
local function playUntil(game, condition, timeout)
	local finish = game.session.now + timeout
	while not condition() do
		if game.session.now > finish then
			return false
		end
		game:run(0.25)
		for _, person in game.people do
			if not person.asleep then
				person:putt()
			end
		end
	end
	return true
end

-- Short matches, as a private room can have them.
local function holes(game, count)
	game.server:exec(function()
		game:service("Match").house.holes = count
	end)
end

local function noBots(game)
	game.server:exec(function()
		game:service("Match").house.bots = false
	end)
end

local function phaseIs(game, phase)
	return function()
		return game:state("Phase") == phase
	end
end

local function played(session, person, name)
	local count = 0
	for _, entry in session.animationLog do
		if entry.peer == person.client and entry.name == name then
			count += 1
		end
	end
	return count
end

-- The simulated avatars have no Animate script: this gives them the part of it that the game uses.
local function teachEmotes(game)
	game.server:exec(function(env)
		for _, each in env.game:GetService("Players"):GetPlayers() do
			local character = each.Character
			if character and not character:FindFirstChild("Animate") then
				local animate = env.Instance.new("Folder")
				animate.Name = "Animate"
				for index, name in { "wave", "cheer", "dance", "dance2", "dance3", "laugh", "point" } do
					local group = env.Instance.new("StringValue")
					group.Name = name
					local animation = env.Instance.new("Animation")
					animation.Name = name
					animation.AnimationId = `rbxassetid://{index}`
					animation.Parent = group
					group.Parent = animate
				end
				animate.Parent = character
			end
		end
	end)
end

test("a match: platform, podium, clubhouse and back again", function()
	local game = launch(11)
	holes(game, 2)
	-- Roblox's player scripts listen to Space and the sticks with input actions of their own. One of them comes late.
	local function keysOfRoblox(home)
		game.server:exec(function(env)
			local parent = home(env)
			for _, step in { { "Folder", "InputContexts" }, { "InputContext", "CharacterContext" } } do
				local made = env.Instance.new(step[1])
				made.Name = step[2]
				made.Parent = parent
				parent = made
			end
		end)
	end
	local function checkKeys(when, on)
		for _, person in game.people do
			local player = person.client.player
			for _, home in { person.client.game.StarterPlayer:FindFirstChild("PlayerModule"), player } do
				local contexts = home:FindFirstChild("InputContexts")
				if contexts then
					equal(
						contexts.CharacterContext.Enabled,
						on,
						`{when}: Roblox listens to the keys of {person.name}`
					)
				end
			end
		end
	end
	keysOfRoblox(function(env)
		local module = env.Instance.new("Folder")
		module.Name = "PlayerModule"
		module.Parent = env.game.StarterPlayer
		return module
	end)
	local ana = game:join("Ana", { viewport = { 844, 390 }, input = "Touch" })
	local ben = game:join("Ben", { latency = 0.12 })
	local cem = game:join("Cem")
	local dora = game:join("Dora")
	game:run(4)
	checkGallery(game, "first hole")
	checkKeys("first hole", false)
	keysOfRoblox(function(env)
		return env.game.Players.Ana
	end)
	check(
		playUntil(game, function()
			return game:state("HoleNumber") == 2
		end, 90),
		"the second hole never came"
	)
	game:run(SETTLED)
	checkGallery(game, "second hole")
	checkKeys("second hole", false)

	check(playUntil(game, phaseIs(game, "Podium"), 90), "no podium")
	game:run(0.5)
	checkClubhouse(game, "podium")
	local steps = {}
	for _, person in game.people do
		local step = racer(game, person.name):GetAttribute("Podium") or 0
		if step > 0 then
			check(not steps[step], `two people on step {step}`)
			steps[step] = person.name
			local root = avatar(game, person.name)
			local far = root.Position.Z - 7990 -- the real clubhouse has its steps a little further back
			check(math.abs(far) < 2, `{person.name} stands on step {step}, not at {root.Position}`)
		end
	end
	check(steps[1] and steps[2] and steps[3], "a step of the podium is empty")
	-- Whoever comes fourth stands on a small step beside the others, so that four friends are together in the picture.
	for _, person in game.people do
		if (racer(game, person.name):GetAttribute("Podium") or 0) == 0 then
			local at = avatar(game, person.name).Position - CLUBHOUSE
			check(
				math.abs(math.abs(at.X) - 9) < 1.2 and math.abs(at.Z + 9.4) < 1.2,
				`{person.name} came fourth and stands at {at}`
			)
		end
	end
	local best = racer(game, steps[1]):GetAttribute("Place")
	equal(best, 1, "place of whoever stands on the highest step")

	-- What the clients see.
	for _, person in game.people do
		equal(person:controller("Camera").mode, "Show", `{person.name}: first the winners`)
		check(person:controller("Clubhouse").built, `{person.name}: no clubhouse`)
		local eye = person.client.game.Workspace.CurrentCamera.CFrame.Position
		check((eye - CLUBHOUSE).Magnitude < 60, `{person.name} looks at something else`)
	end
	game:run(2)
	check(ana.client:findText("Tonight"), "the board does not say who won tonight")
	game:run(6)
	equal(ana:controller("Camera").mode, "Show", "a phone shows the winners as long as the cards are there")
	ana.client:tap(ana.client:findText("Walk around"))
	game:run(0.5)
	for _, person in game.people do
		equal(person:controller("Camera").mode, "Avatar", `{person.name}: then walking around`)
	end
	checkKeys("clubhouse", true)
	-- Walking works and reaches the server.
	local before = avatar(game, "Ben").Position
	ben:act(function(env)
		env.game:GetService("Players").LocalPlayer.Character.Humanoid:Move(Vector3.new(1, 0, 0))
	end)
	game:run(0.4)
	local after = avatar(game, "Ben").Position
	check((after - before).Magnitude > 3, "Ben cannot walk")
	-- Whoever falls off comes back.
	game:run(3)
	ben:act(function(env)
		local character = env.game:GetService("Players").LocalPlayer.Character
		character.Humanoid:Move(Vector3.zero)
		character:PivotTo(env.CFrame.new(100, 40, 8000))
	end)
	game:run(1.5)
	checkClubhouse(game, "after a fall")

	check(game:reach("Play", 30), "no next match")
	game:run(SETTLED)
	checkGallery(game, "next match")
	checkKeys("next match", false)
	for _, person in game.people do
		check(not person:controller("Clubhouse").built, `{person.name}: the old clubhouse is still there`)
		check(person:canShoot(), `{person.name} cannot play`)
		local mode = person:controller("Camera").mode
		check(mode == "Play" or mode == "Fly", `{person.name}: the camera is still in the clubhouse ({mode})`)
		check(
			not person.client.game.Workspace:FindFirstChild("ClubhouseExtras"),
			`{person.name}: board and balls are still there`
		)
	end
	for _, record in game.server.game.ReplicatedStorage.Match.Racers:GetChildren() do
		equal(record:GetAttribute("Podium"), 0, "nobody is on the podium any more")
	end
	cem:leave()
	dora:leave()
	game:run(1)
	game:finish()
end)

test("friends stand together, twelve fit, people come and go", function()
	local game = launch(12)
	noBots(game)
	local people = {}
	for index = 1, 12 do
		-- The first and the last are friends.
		local friends = if index == 1 then { 112 } elseif index == 12 then { 101 } else {}
		people[index] = game:join(`P{index}`, { friends = friends })
		game:run(0.15)
	end
	game:run(4)
	checkGallery(game, "twelve")
	check(game:reach("Play", 1), "not playing")
	people[5]:leave()
	people[6]:leave()
	people[7].asleep = true
	game:run(1)
	checkGallery(game, "two left")
	game.server:exec(function()
		game:service("Match").cut = "Hole"
	end)
	check(game:reach("HoleResult", 10), "the hole goes on")
	check(game:reach("Play", 15), "no second hole")
	game:run(SETTLED)
	local places = checkGallery(game, "second hole")
	check((places.P1 - places.P12).Magnitude < 5, `friends stand apart: {places.P1} and {places.P12}`)
	local late = game:join("Late")
	game:run(3)
	checkGallery(game, "somebody new")

	game.server:exec(function()
		game:service("Match").cut = "Match"
	end)
	check(game:reach("Podium", 15), "no podium")
	game:run(1)
	checkClubhouse(game, "eleven")
	late:leave()
	people[1]:leave()
	game:join("Later")
	game:run(4)
	checkClubhouse(game, "with somebody new")
	game:finish()
end)

test("avatars that do not load, die or disappear", function()
	local game = launch(13)
	noBots(game)
	-- The first two tries for everybody fail.
	local tries = 0
	game.server:exec(function(env)
		local Gallery = game:service("Gallery")
		Gallery.load = function(who)
			tries += 1
			if tries <= 2 then
				error("HTTP 500")
			end
			env.task.wait(1)
			who:LoadCharacterAsync()
		end
	end)
	local ana = game:join("Ana")
	check(
		game:runUntil(function()
			return ana:canShoot()
		end, 5),
		"nobody can play without an avatar"
	)
	check(not avatar(game, "Ana"), "that was too easy")
	game:run(7)
	check(tries >= 3, "it gave up")
	checkGallery(game, "at last")

	local _, humanoid = avatar(game, "Ana")
	humanoid.Health = 0
	game:run(6)
	checkGallery(game, "after a reset")
	player(game, "Ana").Character:Destroy()
	game:run(6)
	checkGallery(game, "after the avatar was removed")

	local ben = game:join("Ben")
	game:run(0.1)
	ben:leave() -- while the avatar is on its way
	game:run(3)
	checkGallery(game, "Ben is gone")
	game:finish()
end)

test("the podium with one player, and with practice opponents", function()
	local game = launch(14)
	holes(game, 1)
	noBots(game)
	local ana = game:join("Ana")
	game:run(4)
	check(playUntil(game, phaseIs(game, "Podium"), 90), "no podium")
	game:run(1)
	equal(ana:mine("Podium"), 1, "alone on the podium")
	checkClubhouse(game, "alone")
	check(game:reach("Play", 40), "no next match")

	-- Two opponents who are better than Ana.
	game.server:exec(function()
		local Racers = game:service("Racers")
		for index = 1, 2 do
			local bot = Racers.add(nil, `Bot {index}`)
			bot.holes[1] = { outcome = "Holed", strokes = 1, score = 1 }
		end
	end)
	ana:shoot(FORWARD, 0.05)
	game:run(3)
	check(playUntil(game, phaseIs(game, "Podium"), 200), "no second podium")
	game:run(1.5)
	local extras = ana.client.game.Workspace:FindFirstChild("ClubhouseExtras")
	local balls = 0
	for _, record in game.server.game.ReplicatedStorage.Match.Racers:GetChildren() do
		if record:GetAttribute("Bot") and (record:GetAttribute("Podium") or 0) > 0 then
			balls += 1
		end
	end
	equal(balls, 2, "opponents on the podium")
	local high = 0
	for _, part in extras:GetChildren() do
		if part:IsA("BasePart") and part.Size.X > 3 and part.Name ~= "Board" then
			high += 1
			check((part.Position - CLUBHOUSE).Magnitude < 20, "a ball is not on the podium")
		end
	end
	check(high >= 2, "no balls on the podium")
	game:finish()
end)

test("somebody joins while the winners are celebrated", function()
	local game = launch(15)
	holes(game, 1)
	noBots(game)
	local ana = game:join("Ana")
	game:run(4)
	check(playUntil(game, phaseIs(game, "Podium"), 90), "no podium")
	game:run(3)
	local ben = game:join("Ben", { viewport = { 844, 390 }, input = "Touch" })
	game:run(4)
	checkClubhouse(game, "Ben is here")
	check(ben:controller("Clubhouse").open, "Ben does not see the clubhouse")
	local lighting = ben.client.game.Lighting
	local evening = lighting.ClockTime
	equal(evening, ana.client.game.Lighting.ClockTime, "the same evening for both")
	check(game:reach("Play", 40), "no next match")
	game:run(3)
	checkGallery(game, "both play")
	check(ben:canShoot(), "Ben cannot play")
	check(math.abs(lighting.ClockTime - evening) > 0.5, "it is still evening")
	game:finish()
end)

test("reactions: seen by all, not too many, no nonsense", function()
	local game = launch(16)
	local ana, ben = game:join("Ana"), game:join("Ben")
	game:run(4)
	teachEmotes(game)
	game:run(0.5)
	local heard = {}
	ben:controller("State").told:connect(function(name, payload)
		if name == "React" and payload.id == ana:controller("State").myId() then
			table.insert(heard, payload.kind)
		end
	end)
	local act = ana:controller("State").act
	for _ = 1, 7 do
		act("React", "wave")
	end
	game:run(0.5)
	equal(#heard, 4, "four in a row, then a pause")
	check(played(game.session, ana, "wave") >= 1, "Ana waves")
	equal(played(game.session, ben, "wave"), 0, "Ben does not")
	local bubble = ben.client.game.Workspace.Terrain:FindFirstChild("Reaction")
	check(bubble, "Ben sees no bubble")
	local ball = ben:controller("Balls").position(ana:controller("State").myId())
	check((bubble.WorldPosition - ball).Magnitude < 3, "the bubble is not above the ball")

	for _, junk in { "nonsense", 5, {}, true, "Wave", string.rep("x", 5000) } do
		act("React", junk)
		game:run(1)
	end
	act("React")
	equal(#heard, 4, "nonsense was passed on")
	for _, kind in { "confetti", "horn", "clap", "dance", "aww" } do
		act("React", kind)
		game:run(4.1)
	end
	equal(#heard, 9, "one of the reactions does not work")
	-- Whoever holds the button is heard now and then, and no more.
	for _ = 1, 80 do
		act("React", "horn")
		game:run(0.1)
	end
	check(#heard >= 10 and #heard <= 13, `{#heard - 9} of 80 reactions in 8 seconds`)
	game:run(4)
	check(not ben.client.game.Workspace.Terrain:FindFirstChild("Reaction"), "bubbles stay for ever")

	-- Cheering by themselves. One of the two claps or cheers when the other holes out.
	local function moves()
		return played(game.session, ana, "cheer") + played(game.session, ben, "cheer")
	end
	local before = moves()
	check(
		playUntil(game, function()
			return ana:mine("Status") == "Holed" or ben:mine("Status") == "Holed"
		end, 60),
		"nobody holes out"
	)
	game:run(1.5)
	check(
		moves() > before or played(game.session, ana, "dance2") + played(game.session, ben, "dance2") > 0,
		"nobody cheers"
	)
	game:finish()
end)

test("heads follow the ball, hands clap", function()
	local game = launch(17)
	noBots(game)
	local ana, ben = game:join("Ana"), game:join("Ben")
	game:run(5)
	local character = ana.client.game.Players:FindFirstChild("Ben").Character
	local neck = character:FindFirstChild("Neck", true)
	local ball = ana:controller("Balls").position(ben:controller("State").myId())
	local head = character.Head.Position
	local rest = character.HumanoidRootPart.CFrame.LookVector
	local look = character.UpperTorso.CFrame:VectorToWorldSpace(neck.C0.LookVector)
	local way = (ball - head).Unit
	check(look:Dot(way) > rest:Dot(way) + 0.05, "Ben does not look at his ball")
	ben:controller("State").act("React", "clap")
	game:run(0.7)
	local shoulder = character:FindFirstChild("LeftShoulder", true)
	check(shoulder.C0.UpVector.Y < 0.6, "Ben does not clap")
	game:run(3)
	check(shoulder.C0.UpVector.Y > 0.999, "the arm stays up")
	game:finish()
end)

test("tall, tiny and old-fashioned avatars stand on their feet", function()
	local game = launch(19)
	game:run(1)
	game.server:exec(function(env)
		local Body = env.require(env.game:GetService("ServerScriptService").Server.Services.Gallery.Body)
		-- scale of the body, R6 or R15
		for _, kind in { { 1, "R6" }, { 0.6, "R15" }, { 1, "R15" }, { 2, "R15" } } do
			local scale, rig = kind[1], kind[2]
			local model = env.Instance.new("Model")
			local function part(name, size, y)
				local new = env.Instance.new("Part")
				new.Name, new.Size, new.CFrame = name, size * scale, env.CFrame.new(5, 50 + y * scale, 0)
				new.Parent = model
				return new
			end
			local root = part("HumanoidRootPart", Vector3.new(2, 2, 1), 3)
			part("Head", Vector3.new(1.2, 1.2, 1.2), 4.6)
			local humanoid = env.Instance.new("Humanoid")
			humanoid.RigType = env.Enum.HumanoidRigType[rig]
			humanoid.HipHeight = if rig == "R6" then 0 else 2 * scale
			if rig == "R6" then
				part("Left Leg", Vector3.new(1, 2, 1), 1)
			end
			local height = env.Instance.new("NumberValue")
			height.Name, height.Value = "BodyHeightScale", scale
			height.Parent = humanoid
			humanoid.Parent = model
			model.PrimaryPart = root
			model.Parent = env.workspace
			local body = Body.of(model)
			Body.prepare(body)
			check((height.Value < scale) == (scale == 2), `wrong size for {scale}: {height.Value}`)
			Body.stand(body, env.CFrame.new(10, 20, 30))
			local soles = root.Position.Y - 3 * scale
			check(math.abs(soles - 20) < 0.01, `{rig} {scale}: the soles are at {soles}`)
			equal(root.Position.X, 10, "place")
		end
	end)
	game:finish()
end)

test("toys answer when somebody touches them", function()
	local game = launch(18)
	local ana = game:join("Ana")
	game:run(4)
	ana:act(function(env)
		local Toys =
			env.require(env.game:GetService("Players").LocalPlayer.PlayerScripts.Client.Avatars.Club.Toys)
		local function prop(name, x)
			local model = env.Instance.new("Model")
			local part = env.Instance.new("Part")
			part.Size = Vector3.new(4, 1, 4)
			part.Anchored = true
			part.CFrame = env.CFrame.new(x, 0.5, 0)
			part.Parent = model
			model.WorldPivot = env.CFrame.new(x, 0, 0)
			model.Parent = env.workspace
			return { prop = name, model = model, moving = false }
		end
		local box, spring = prop("crate", 0), prop("trampoline", 20)
		local toys = Toys.new({ props = { box, spring } })
		local root = env.Instance.new("Part")
		root.Parent = env.workspace
		root.CFrame = env.CFrame.new(-9, 3, 0)
		toys:step(root, 0.1, false)
		equal(box.model:GetPivot().UpVector.Y, 1, "nobody is near")
		root.CFrame = env.CFrame.new(-2.5, 3, 0)
		toys:step(root, 0.05, false)
		local tilt = box.model:GetPivot().UpVector.Y
		check(tilt < 0.9999, `the crate does not wobble: {tilt}`)
		for _ = 1, 30 do
			toys:step(root, 0.05, false)
		end
		check(box.model:GetPivot().UpVector.Y > 0.99999, "the crate stays crooked")
		root.CFrame = env.CFrame.new(20, 4, 0)
		toys:step(root, 0.05, false)
		check(root.AssemblyLinearVelocity.Y > 50, "the trampoline does not throw")
	end)
	game:finish()
end)

T.finish()
