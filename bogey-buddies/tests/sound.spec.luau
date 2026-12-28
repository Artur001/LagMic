-- What the players hear, in the simulated engine. Run from the project root:
--   tools/test_place.sh && rosim tests/sound.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local Vector3 = Game.Vector3
local test, check, equal = T.test, T.check, T.equal

local index = host.jsonDecode(host.readFile("audio/out/sfx_index.json"))

-- Our own files as the owner may have left them in the place: name in the world, id, length.
local OWN = {
	{ "sfx_main.ogg", 9001, index.files.sfx_main.duration },
	{ "sfx_loops", 9002, index.files.sfx_loops.duration },
	{ "Ambience (1)", 9003, index.files.ambience.duration },
	{ "music_clover", 9004, 85.8 },
	{ "music_clubhouse", 9005, 90.5 },
	{ "music_podium.ogg", 9006, 83 },
}
-- The engine reports ids that do not load by itself; nobody can prevent that.
local NOT_LOADED = { "Failed to load" }

local function freeIds(): { string }
	local ids = {}
	for number in string.gmatch(host.readFile("src/client/Audio/FreeSounds.luau"), "%d%d%d%d%d%d%d%d+") do
		table.insert(ids, number)
	end
	return ids
end

-- options: own (our files are in the world), bots, holes, and those of Game.launch.
local function start(options)
	options = options or {}
	if options.own then
		options.assetLengths = {}
		for _, file in OWN do
			options.assetLengths[tostring(file[2])] = file[3]
		end
	end
	local game = Game.launch(options)
	game.server:exec(function(env)
		env.require(env.game:GetService("ReplicatedStorage").Shared.Config).BOTS = options.bots == true
		for _, file in if options.own then OWN else {} do
			local sound = env.Instance.new("Sound")
			sound.Name = file[1]
			sound.SoundId = `rbxassetid://{file[2]}`
			sound.Parent = env.workspace
		end
	end)
	game:service("Match").house.holes = options.holes or 9
	return game
end

-- Everything this person heard since `from`, without the silent copies of the loader.
local function heard(game, person, from: number?)
	local list = {}
	for _, entry in game.session.soundLog do
		if entry.peer == person.client and entry.soundName ~= "Probe" and entry.time >= (from or 0) then
			table.insert(list, entry)
		end
	end
	return list
end

local function count(list, name: string): number
	local found = 0
	for _, entry in list do
		found += if string.find(entry.soundName, `^{name}$`) then 1 else 0
	end
	return found
end

local function audio(person, name: string)
	return person:act(function(env)
		local client = env.game:GetService("Players").LocalPlayer.PlayerScripts.Client
		return env.require(client.Audio[name])
	end)
end

local function groupVolume(person, name: string): number
	return person:act(function(env)
		return env.game:GetService("SoundService")[name].Volume
	end)
end

-- Sound instances that exist, and how many of them play.
local function instances(person): (number, number)
	return person:act(function(env)
		local all, playing = 0, 0
		for _, place in { env.workspace.Sounds, env.game:GetService("SoundService").ScreenSounds } do
			for _, item in place:GetDescendants() do
				if item:IsA("Sound") then
					all += 1
					playing += if item.Playing then 1 else 0
				end
			end
		end
		return all, playing
	end)
end

-- Plays until the podium. each: called three times a second.
local function playMatch(game, seconds: number, each: (() -> ())?)
	local limit = game.session.now + seconds
	while game:state("Phase") ~= "Podium" and game.session.now < limit do
		game:run(0.33)
		for number, person in game.people do
			person:putt(1 - 0.15 * number)
		end
		if each then
			each()
		end
	end
	equal(game:state("Phase"), "Podium", "phase")
	game:run(6)
end

test("every name has a cue, every stand-in exists, and there are fewer tracks than Roblox allows", function()
	local game = start({ own = true })
	local ana = game:join("Ana")
	game:run(3)
	local Cues, Regions, Free =
		audio(ana, "Cues"), audio(ana, "Regions").sounds, audio(ana, "FreeSounds").sounds
	for name, region in Regions do
		check(Cues[name] ~= nil, `our sound {name} has no cue`)
		equal(
			region.regions[1][1],
			index.sounds[name].regions[1][1],
			`{name}: run audio/make_sounds_module.py`
		)
	end
	for name, cue in Cues do
		check(Regions[name] ~= nil, `{name} is not one of our sounds`)
		check(not cue.free or Free[cue.free] ~= nil, `{name}: there is no stand-in {cue.free}`)
	end
	local different, total = {}, 0
	for _, id in freeIds() do
		total += if different[id] then 0 else 1
		different[id] = true
	end
	check(total <= 250, `{total} library tracks`)

	-- Names used anywhere in the game.
	local function look(folder: string)
		for _, name in host.listDir(folder) do
			local path = `{folder}/{name}`
			if host.isDir(path) then
				look(path)
			elseif string.find(name, "%.luau$") then
				local text = host.readFile(path)
				for _, pattern in
					{
						'Kit%.sound%("([%w_]+)"',
						'playSound%("([%w_]+)"',
						'Sounds%.play%("([%w_]+)"',
						'Sounds%.loop%("([%w_]+)"',
					}
				do
					for used in string.gmatch(text, pattern) do
						check(Cues[used] ~= nil, `{path} plays {used}, which does not exist`)
					end
				end
			end
		end
	end
	look("src/client")

	-- All of them can be played.
	local Sounds = ana:controller("Sounds")
	for name, cue in Cues do
		if not string.find(name, "^roll_") and cue.group ~= "Ambience" then
			local from = game.session.now
			Sounds.play(name)
			game:run(1.2)
			check(count(heard(game, ana, from), name) >= 1, `{name} was not heard`)
		end
	end
	game:finish()
end)

test("a match with our own files", function()
	local game = start({ own = true, holes = 3, seed = 4 })
	local ana, ben = game:join("Ana"), game:join("Ben", { latency = 0.12 })
	game:run(1)
	local late, most = nil, 0
	playMatch(game, 240, function()
		if game:state("HoleNumber") == 2 and game:state("Phase") == "HoleResult" and not late then
			late = game:join("Cem", { input = "Touch" })
		end
		local _, playing = instances(ana)
		most = math.max(most, playing)
	end)
	local list = heard(game, ana)
	for _, name in { "putt_%a+", "roll_turf", "cup_drop", "cup_ding", "hole_start", "meadow", "scorecard" } do
		check(count(list, name) >= 1, `no {name}`)
	end
	equal(count(list, "hole_start"), 3, "starts of a hole")
	equal(
		count(list, "hole_ace")
			+ count(list, "hole_eagle")
			+ count(list, "hole_birdie")
			+ count(list, "hole_par")
			+ count(list, "hole_over")
			+ count(list, "hole_fail")
			+ count(list, "time_up"),
		3,
		"jingles for three holes"
	)
	equal(count(list, "music_clover"), 1, "the course music goes on from hole to hole")
	equal(count(list, "music_podium"), 1, "podium music")
	equal(count(list, "clubhouse"), 1, "air of the clubhouse")
	equal(count(list, "player_join"), 1, "somebody came")
	check(count(heard(game, late), "player_join") == 0, "the late joiner hears a welcome for everybody")
	check(most <= 22 + 4 + 6 + 2, `{most} sounds at once`)

	local before = {}
	for _, entry in list do
		check(entry.volume <= 1.7, `{entry.soundName} is much too loud: {entry.volume}`)
		if entry.time > 4 then
			check(string.find(entry.id, "://900%d$") ~= nil, `{entry.soundName} comes from {entry.id}`)
		end
		if not entry.distance and not entry.looped then
			local last = before[entry.soundName]
			check(not last or entry.time - last > 0.05, `{entry.soundName} played twice at {entry.time}`)
			before[entry.soundName] = entry.time
		end
	end
	-- Ben hears the shots of Ana, quieter than his own.
	local others = 0
	for _, entry in heard(game, ben) do
		if string.find(entry.soundName, "^putt") and entry.volume < 0.4 then
			others += 1
		end
	end
	check(others >= 3, `Ben heard {others} shots of the others`)
	game:finish()
end)

test("a match with Roblox's library, some of it broken", function()
	local broken = { "9120907213", "1843640051", "9116746015" } -- first choices: putt, course music, cup
	local game = start({ holes = 2, seed = 5, badAssets = broken })
	local ana, ben = game:join("Ana"), game:join("Ben")
	playMatch(game, 200)
	local music, second = false, false
	for _, entry in heard(game, ana) do
		check(not table.find(broken, string.match(entry.id, "%d+$") or ""), "a broken sound was played")
		music = music or entry.id == "rbxassetid://1839857296"
		second = second or entry.id == "rbxassetid://9113304581"
	end
	check(music, "the second track of the playlist does not play")
	check(second, "the second choice for a putt does not play")
	check(count(heard(game, ben), "cup_drop") >= 2, "no cup")
	game:finish(NOT_LOADED)
end)

test("a match without a single id that works", function()
	local game = start({ holes = 1, seed = 6, badAssets = freeIds() })
	local ana = game:join("Ana")
	game:join("Ben")
	playMatch(game, 100)
	local list = heard(game, ana)
	check(
		count(list, "putt_%a+") >= 1 and count(list, "cup_drop") >= 1,
		"the built-in sounds do not help out"
	)
	for _, entry in list do
		check(string.find(entry.id, "^rbxasset://sounds/") ~= nil, `{entry.id} cannot work`)
	end
	-- Broken ids are tried now and then, not all the time.
	local tries = {}
	for _, warning in game.session.warnings do
		local key = `{warning.peer} {warning.message}`
		tries[key] = (tries[key] or 0) + 1
		check(tries[key] <= 2, `tried too often: {key}`)
	end
	game:finish(NOT_LOADED)
end)

test("everything a ball does can be heard", function()
	local game = start({ own = true, seed = 7 })
	local ana = game:join("Ana")
	game:run(8)
	local hole = ana:hole()
	local Holes, Surfaces =
		ana:controller("Holes"), ana:act(function(env)
			return env.require(env.game:GetService("ReplicatedStorage").Shared.Physics.Surfaces)
		end)
	local tick = 5000
	local function happen(kind, surface, speed)
		tick += 60
		local from = game.session.now
		Holes.happened:fire(hole.sim.me, {
			kind = kind,
			tick = tick,
			pos = ana:ball().pos,
			normal = Vector3.new(0, 1, 0),
			speed = speed or 20,
			surface = Surfaces.idOf(surface or "Turf"),
		}, hole)
		game:run(0.6)
		return heard(game, ana, from)
	end
	for _, case in
		{
			{ "Bounce", "Wall", "bounce_wood" },
			{ "Bounce", "Stone", "bounce_stone" },
			{ "Bounce", "Metal", "bounce_metal" },
			{ "Bounce", "Ice", "bounce_ice" },
			{ "Land", "Turf", "land_turf" },
			{ "Land", "Sand", "land_sand" },
			{ "Kick", "Bumper", "boing" },
			{ "Kick", "Trampoline", "trampoline" },
			{ "Boost", "Boost", "boost" },
			{ "Portal", "Turf", "portal_in" },
			{ "CannonLoad", "Turf", "cannon_load" },
			{ "CannonLoad", "Turf", "cannon_fuse" },
			{ "CannonFire", "Turf", "cannon_fire" },
			{ "Splash", "Water", "splash" },
			{ "Splash", "Lava", "sizzle" },
			{ "Out", "Turf", "fall_out" },
			{ "Respawn", "Turf", "respawn" },
			{ "LipOut", "Turf", "lip_out" },
			{ "Sink", "Turf", "cup_ding" },
			{ "BallHit", "Turf", "ball_ball" },
			{ "BubblePop", "Water", "bubble_pop" },
		}
	do
		local list = happen(case[1], case[2])
		equal(count(list, case[3]), 1, `{case[1]} on {case[2]} plays {case[3]}`)
	end
	equal(#happen("Bounce", "Wall", 0.6), 0, "a touch is silent")
	local soft, hard = happen("Bounce", "Wall", 5)[1], happen("Bounce", "Wall", 40)[1]
	check(hard.volume > soft.volume * 2, "a hard hit is not louder")
	game:finish()
end)

test("a rolling ball is heard while it rolls, and only then", function()
	local game = start({ own = true, seed = 8 })
	local ana = game:join("Ana")
	game:run(8)
	local function rolling()
		return ana:act(function(env)
			for _, item in env.workspace.Sounds:GetDescendants() do
				if item:IsA("Sound") and item.Playing and string.find(item.Name, "^roll_") then
					return item.Volume, item.PlaybackSpeed
				end
			end
			return 0, 0
		end)
	end
	equal(rolling(), 0, "silent before the shot")
	check(ana:shoot(Vector3.new(0, 0, -1), 0.6), "no shot")
	game:run(0.25)
	local loud, high = rolling()
	check(loud > 0.3, `rolling at {loud}`)
	game:run(1.6)
	local quiet, low = rolling()
	check(quiet < loud and low < high, `it does not get quieter: {loud} to {quiet}, {high} to {low}`)
	game:runUntil(function()
		return ana:canShoot() or ana:mine("Status") ~= "Playing"
	end, 20)
	game:run(1)
	equal(rolling(), 0, "silent after it")
	game:finish()
end)

test("many sounds at once: the loud and near ones win", function()
	local game = start({ own = true, seed = 9 })
	local ana = game:join("Ana")
	game:run(8)
	local Voices, Cues = audio(ana, "Voices"), audio(ana, "Cues")
	local eye = ana:act(function(env)
		return env.workspace.CurrentCamera.CFrame.Position
	end)
	local near, far = eye + Vector3.new(0, 0, 10), eye + Vector3.new(0, 0, 70)
	check(Voices.play("bounce_stone", { at = far }), "the first one")
	check(not Voices.play("bounce_stone", { at = far }), "the same again at once")
	check(Voices.play("bounce_stone", { at = near }), "a louder one takes its place")
	check(not Voices.play("bounce_stone", { at = eye + Vector3.new(0, 0, 400) }), "far beyond reach")

	local played = 0
	for name, cue in Cues do
		if cue.group == "Sounds" and not string.find(name, "^roll") then
			for _ = 1, 3 do
				played += if Voices.play(name, { at = far }) then 1 else 0
			end
		end
	end
	check(played >= 15, `only {played} played`)
	local _, playing = instances(ana)
	check(playing <= Voices.limit + 4, `{playing} at once`)
	check(Voices.play("cup_drop", { at = near }), "the cup is lost in the noise")
	check(Voices.play("hole_ace"), "the fanfare is lost in the noise")
	game:run(4)
	local _, left = instances(ana)
	check(left <= 3, `{left} still play`) -- music, air
	game:finish()
end)

test("settings and ducking", function()
	local game = start({ own = true, seed = 10 })
	local ana = game:join("Ana")
	game:run(8)
	local Settings, Sounds = ana:controller("Settings"), ana:controller("Sounds")
	local music = groupVolume(ana, "Music")
	check(music > 0.1, `music at {music}`)
	Sounds.play("hole_ace")
	game:run(0.6)
	check(groupVolume(ana, "Music") < music * 0.25, "the music does not step back for a fanfare")
	game:run(6)
	check(math.abs(groupVolume(ana, "Music") - music) < 0.01, "the music does not come back")
	Settings.set("music", 0)
	Settings.set("sounds", 1)
	game:run(0.2)
	equal(groupVolume(ana, "Music"), 0, "music off")
	check(groupVolume(ana, "Sounds") >= 1 and groupVolume(ana, "Interface") >= 1, "sounds at the top")

	-- Loops: handles stop by themselves softly and are used again.
	local loop = Sounds.loop("fan", { at = ana:hole().origin })
	game:run(0.5)
	loop:set(0.5, 1.2)
	loop:stop()
	game:run(1)
	check(Sounds.loop("no such loop") == nil, "an unknown loop")
	Sounds.play("no such sound")
	Sounds.play("no such sound")
	equal(#game.session.warnings, 2, "one warning for each unknown name")
	game:finish({ "there is no sound called" })
end)

test("the last seconds, votes, reactions, and people who leave", function()
	local game = start({ own = true, seed = 11, holes = 1 })
	local ana, ben, cem = game:join("Ana"), game:join("Ben"), game:join("Cem")
	game:run(8)
	cem:leave()
	game:run(1)
	equal(count(heard(game, ana), "player_leave"), 1, "somebody left")
	local from = game.session.now
	game.server:exec(function(env)
		local react = env.game:GetService("ReplicatedStorage").Remotes.Notify
		react:FireAllClients("React", { id = 1, kind = "horn" })
		react:FireAllClients("React", { id = 1, kind = "no such thing" })
		react:FireAllClients("React", "nonsense")
	end)
	game:run(1)
	equal(count(heard(game, ana, from), "horn"), 1, "reaction")

	-- Nobody plays, so the clock runs out.
	check(game:reach("HoleResult", 200) or game:state("Phase") == "Podium", "the hole does not end")
	game:run(1)
	local list = heard(game, ana)
	equal(count(list, "clock_tick"), 7, "ticks")
	equal(count(list, "countdown"), 3, "three, two, one")
	equal(count(list, "time_up"), 1, "time is up")
	equal(count(list, "hole_fail"), 0, "and nothing else")

	check(game:reach("Podium", 30), "no podium")
	game:run(3)
	from = game.session.now
	ben:controller("State").act("Vote", 2)
	game:run(1)
	equal(count(heard(game, ana, from), "vote"), 1, "a vote of somebody else")
	game:finish()
end)

test("ids from Config count more than files in the place", function()
	local game = start({ own = true, seed = 13 })
	game.server:exec(function(env)
		local Config = env.require(env.game:GetService("ReplicatedStorage").Shared.Config)
		Config.OWN_SOUNDS.loops = "rbxassetid://777"
		Config.OWN_MUSIC.nebula = " 888 "
		Config.OWN_MUSIC.manor = "my song"
	end)
	game:run(1)
	local folder = game.server.game.ReplicatedStorage.OwnAudio
	equal(folder.sfx_loops.SoundId, "rbxassetid://777", "loops")
	equal(folder.music_nebula.SoundId, "rbxassetid://888", "music")
	equal(folder.sfx_main.SoundId, "rbxassetid://9001", "found in the place")
	equal(folder:FindFirstChild("music_manor"), nil, "not an id")
	equal(#folder:GetChildren(), 7, "files")
	equal(game.server.game.Workspace:FindFirstChild("Ambience (1)"), nil, "tidied away")
	game:finish({ "is not an asset id" })
end)

test("the owner reads which sound files are missing", function()
	local OTHERS = { "music_cove", "music_frost", "music_manor", "music_nebula" }
	local function line(isOwn, others)
		local game = start({ own = isOwn, seed = 14 })
		game.server:exec(function(env)
			for index, name in others do
				local sound = env.Instance.new("Sound")
				sound.Name, sound.SoundId, sound.Parent = name, `rbxassetid://{9100 + index}`, env.workspace
			end
		end)
		game:run(1)
		game:finish(NOT_LOADED)
		for _, entry in game.session.prints do
			if string.sub(entry.message, 1, 7) == "Audio: " then
				return entry.message
			end
		end
		return "nothing"
	end
	local all = "Audio: 10 of our 10 sound and music files are in the place"
	equal(line(true, OTHERS), all, "all")
	equal(
		line(true, { "music_frost", "music_manor" }),
		`{string.gsub(all, "10", "8", 1)}, missing: music_cove, music_nebula`,
		"two are missing"
	)
	check(string.find(line(false, {}), "none of our own sound files", 1, true), "none")
end)

test("nothing piles up in twenty holes", function()
	local game = start({ own = true, seed = 12, fps = 20 })
	local ana = game:join("Ana", { fps = 20 })
	game:run(6)
	local holes, serial, early = 0, 0, 0
	while holes < 20 and game.session.now < 900 do
		game:run(1)
		if game:state("Phase") == "Play" then
			if game:state("HoleSerial") ~= serial then
				serial = game:state("HoleSerial")
				holes += 1
				ana:putt()
				game:run(2)
				if holes == 6 then
					early = (instances(ana))
				end
			else
				ana:controller("State").act("Skip")
			end
		end
	end
	equal(holes, 20, "holes")
	local late, playing = instances(ana)
	check(late <= early + 4, `{early} Sound instances after 6 holes, {late} after 20`)
	check(playing <= 8, `{playing} sounds play`)
	game:finish()
end)

T.finish()
