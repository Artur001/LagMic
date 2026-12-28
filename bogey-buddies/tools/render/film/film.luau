--!nonstrict
--[[
	Films the running game: people play real shots, and what their clients show is written down thirty times a second.

		local film = Film.start({ hole = "cove_7", cast = { { "Mia", skin = "candy", hat = "pirate" }, { "Leo" } } })
		film:sink("Mia", 225, 0.771)            -- hits as soon as this line works, a little corrected if the hole has changed
		film:run(1)                             -- not in the film
		film:cut("boom", 8, { camera = function(t, film) return CFrame, fov end })

	A cut is `beats` of the music long. tools/render/film.mjs draws what lands in build/film/<scene>/<cut>.jsonl, one line per
	picture. Things keep their number from picture to picture and are written out only once.
]]

local function load(path: string): any
	return assert(host.compile(host.readFile(path), `={path}`))()
end

local Game = load("sim/lib/game.luau")
local Shot = load("sim/lib/shot.luau")
local Flight = load("tools/render/film/flight.luau")
local CFrame = host.datatypes.CFrame
local Vector3 = Game.Vector3

local FPS, STEPS = 30, 2 -- pictures per second; the game moves in smaller steps, which keeps trails round
local BEAT = 60 / 128 -- seconds, of music_podium
local HISTORY = 2.5 -- seconds of a trail that a cut may begin with
local AHEAD = 7 -- seconds before the end of the flight over the hole
local SCREENS = { Hud = true, HudTop = true, HudNews = true, Aim = true, AimButtons = true, Toasts = true }
-- Our own sounds as somebody has them who has put them into the place: name, a made-up number.
local SOUNDS =
	{ sfx_main = 9001, sfx_loops = 9002, ambience = 9003, music_podium = 9004, music_clubhouse = 9005 }

local Film = { CFrame = CFrame, Vector3 = Vector3, BEAT = BEAT }
Film.__index = Film

local function numbers(value: any): { number }
	return { value.X, value.Y, value.Z }
end

local function dress(film: any, person: any, wishes: any)
	local Racers = film.game:service("Racers")
	local player = film.game.server.game.Players:FindFirstChild(person.name)
	local racer = player and Racers.of(player)
	for attribute, id in
		{ Skin = wishes.skin, Hat = wishes.hat, Trail = wishes.trail, Celebration = wishes.celebration }
	do
		Racers.set(racer, attribute, id)
	end
end

--[[
	options: hole ("cove_7"), mode ("Classic"), cast ({ name, skin, hat, trail, celebration, viewport, input, safeArea, films }), the
	first one holds the camera, and so does everybody who `films`; holes, after so many of them the match is over; seed. Returns when everybody can hit the ball and the flight over the hole is over.
]]
function Film.start(options: any): any
	local lengths, index = {}, host.jsonDecode(host.readFile("audio/out/sfx_index.json"))
	for name, number in SOUNDS do
		lengths[tostring(number)] = if index.files[name] then index.files[name].duration else 80
	end
	local game = Game.launch({
		place = Shot.placeWithArt("build/real_place.json"),
		loss = 0,
		jitter = 0,
		latency = 0.03,
		seed = options.seed or 1,
		assetLengths = lengths,
	})
	local course, number = string.match(options.hole, "^(%a+)_(%d+)$")
	game.server:exec(function(env)
		local shared = env.game:GetService("ReplicatedStorage").Shared
		env.require(shared.Config).BOTS_FOR_ONE_PLAYER = 0
		-- The match begins with the hole we want to see.
		local holes = env.require(shared.Content).course(course).holes
		for i = 1, #holes do
			holes[i] = `{course}_{number}`
		end
		for name, id in SOUNDS do
			local sound = env.Instance.new("Sound")
			sound.Name = name
			sound.SoundId = `rbxassetid://{id}`
			sound.Parent = env.workspace
		end
	end)
	local match = game:service("Match")
	match.chosen = { course = course, mode = options.mode or "Classic" }
	match.house.holes = options.holes or 9

	local film = setmetatable({
		game = game,
		scene = host.args[1] or options.hole,
		flight = Flight.new(options.hole),
		people = {},
		cuts = {},
		trails = {}, -- [whose picture is filmed][Trail] = { id, points }
		trailCount = 0,
		sounds = index.sounds,
	}, Film)
	for _, wishes in options.cast do
		local person = game:join(wishes[1], {
			viewport = wishes.viewport or { 1280, 720 },
			input = wishes.input,
			safeArea = wishes.safeArea,
			friends = wishes.friends,
		})
		film.people[wishes[1]] = person
		film.eye = film.eye or person
		if person == film.eye or wishes.films then
			film.trails[person] = {}
		end
	end
	assert(game:reach("Play", 40), "nobody can play")
	for _, wishes in options.cast do
		dress(film, film.people[wishes[1]], wishes)
	end
	game:run(options.wait or AHEAD)
	return film
end

-- Time and trails -----------------------------------------------------------

local function noteTrails(film: any)
	local now = film.game.session.now
	for eye, trails in film.trails do
		for _, item in eye.client.workspace:GetDescendants() do
			if item:IsA("Trail") and item.Enabled and item.Attachment0 and item.Attachment1 then
				local trail = trails[item]
				if not trail then
					film.trailCount += 1
					trail = { id = film.trailCount, points = {} }
					trails[item] = trail
				end
				local a, b = item.Attachment0.WorldPosition, item.Attachment1.WorldPosition
				table.insert(trail.points, { now, numbers(a), numbers(b) })
			end
		end
	end
end

local function step(film: any)
	if film.lens then
		-- The game itself has to know that somebody else holds the camera: otherwise it makes glass of what hides the ball.
		local Camera = film.eye:controller("Camera")
		if Camera.mode ~= "Show" then
			film.eye:act(function()
				Camera.show(function()
					return film.lens
				end, 600)
			end)
		end
	end
	for _ = 1, STEPS do
		film.game:run(1 / FPS / STEPS)
		noteTrails(film)
	end
end

function Film:run(seconds: number)
	for _ = 1, math.round(seconds * FPS) do
		step(self)
	end
end

-- From now on the camera is ours, and stands here until the next cut says something else. Call it a second before a cut.
function Film:stand(place: any)
	self.lens = place
end

-- Lets the game go on until the condition holds; for whatever nobody has to see.
function Film:wait(condition: () -> boolean, timeout: number?)
	for _ = 1, (timeout or 20) * FPS do
		if condition() then
			return
		end
		step(self)
	end
	error("what the film waits for does not happen", 2)
end

-- Playing -------------------------------------------------------------------

-- Where a ball is, as the camera's client shows it, in the world.
function Film:ball(name: string): any
	local id = self.people[name]:controller("State").myId()
	return self.eye:controller("Balls").position(id) or self:place(self.people[name]:ball().pos)
end

-- A place of the hole file in the world.
function Film:place(at: any): any
	return self.eye:hole().origin + at
end

function Film:tick(name: string): number
	local person = self.people[name]
	return math.floor(person:controller("Holes").clock(person:hole()))
end

-- Hits the ball like this, whatever becomes of it.
function Film:hit(name: string, heading: number, power: number)
	assert(self.people[name]:shoot(Flight.direction(heading), power), `{name} cannot hit the ball now`)
end

--[[
	Hits the ball so that it ends as `wanted` (default "sunk", see Flight.find), as close to this line as possible. Waits up to
	`patience` seconds for the right moment of the obstacles. Returns the seconds the ball will need and what happens to it;
	without such a shot it hits as told and says so.
]]
function Film:sink(
	name: string,
	heading: number,
	power: number,
	wanted: any?,
	patience: number?
): (number, { any })
	local person = self.people[name]
	for _ = 0, (patience or 6) * 10 do
		if person:canShoot() then
			local from = person:ball().pos
			-- The shot starts with the next tick.
			local turned, force, seconds, events =
				self.flight:find(heading, power, self:tick(name) + 1, wanted or "sunk", from)
			if turned then
				self:hit(name, turned, force)
				return seconds, events
			end
		end
		if self.recording then
			break
		end
		self:run(0.1)
	end
	-- The hole has changed too much, or a cut cannot wait for a better moment. The film goes on, but somebody should look at it.
	print(`{self.scene}: LOOK AT THIS, {name}'s shot {heading}, {power} does not end as wanted`)
	self:hit(name, heading, power)
	return 0, {}
end

-- Gives somebody a party item and uses it. yaw: 0 to 65535, where it goes.
function Film:give(name: string, item: string)
	local Racers = self.game:service("Racers")
	Racers.set(Racers.of(self.game.server.game.Players:FindFirstChild(name)), "Item", item)
end

function Film:use(name: string, yaw: number?)
	self.people[name]:controller("State").act("UseItem", yaw or 0)
end

-- Cameras ---------------------------------------------------------------------

-- Goes from a to b between two moments, softly.
function Film.ease(t: number, from: number, to: number, a: any, b: any): any
	local x = math.clamp((t - from) / (to - from), 0, 1)
	x = x * x * (3 - 2 * x)
	return a + (b - a) * x
end

-- Looks from eye to target.
function Film.look(eye: any, target: any): any
	return CFrame.lookAt(eye, target)
end

--[[
	A lazy follower for camera functions: call it with the place to follow in every picture. half: seconds in which it catches up
	with half of the way.
]]
function Film.follower(half: number): (any) -> any
	local at = nil
	return function(wish)
		at = if at then at + (wish - at) * (1 - 0.5 ^ (1 / FPS / half)) else wish
		return at
	end
end

-- Recording -------------------------------------------------------------------

-- Mood, light, land: whatever changes rarely is written again only when it has changed.
local RARE = { "terrain", "lighting", "effects", "water", "lights" }

local function describe(film: any, eye: any, cut: any, t: number, options: any): string
	local client = eye.client
	if options.camera then
		local place, fov = options.camera(t, film)
		local camera = client.workspace.CurrentCamera
		film.lens = place
		camera.CFrame = place
		camera.FieldOfView = fov or 60
	end
	local scene = Shot.scene(client, 0)
	local line: any =
		{ time = scene.time, camera = scene.camera, emitters = scene.emitters, beams = scene.beams }

	local looks = {}
	for _, look in scene.looks do
		looks[`{look.mesh} {string.format("%.2f %.2f %.2f", look.at[1], look.at[2], look.at[3])}`] = look
	end
	line.parts, line.new = {}, {}
	for _, part in scene.parts do
		local at = part.cframe
		part.look = part.mesh and looks[`{part.mesh} {string.format("%.2f %.2f %.2f", at[1], at[2], at[3])}`]
		local text = host.jsonEncode(part)
		local id = cut.known[text]
		if not id then
			cut.count += 1
			id = cut.count
			cut.known[text] = id
			table.insert(line.new, part)
		end
		table.insert(line.parts, id)
	end
	for _, name in RARE do
		local text = host.jsonEncode(scene[name] or {})
		if cut.rare[name] ~= text then
			cut.rare[name] = text
			line[name] = scene[name]
		end
	end

	-- Shot.scene describes a trail by where its ends are now; that is how we find it again.
	local since = cut.trailsUntil or film.game.session.now - HISTORY
	line.trails = {}
	for item, trail in film.trails[eye] do
		local last = trail.points[#trail.points]
		local points = {}
		for index = #trail.points, 1, -1 do
			if trail.points[index][1] <= since then
				break
			end
			table.insert(points, 1, trail.points[index])
		end
		local own = nil
		for _, described in scene.trails do
			local a = described.history and described.history[1].a
			if a and last and a[1] == last[2][1] and a[2] == last[2][2] and a[3] == last[2][3] then
				own = described
				own.history = nil
			end
		end
		if #points > 0 or own then
			table.insert(line.trails, { id = trail.id, look = own, points = points })
		end
	end
	cut.trailsUntil = film.game.session.now

	if options.gui then
		local gui = client:dumpGui()
		if options.gui == "tags" then
			gui.topbar = nil
			for index = #gui.layers, 1, -1 do
				if SCREENS[gui.layers[index].name] then
					table.remove(gui.layers, index)
				end
			end
		end
		line.gui = gui
	end
	return host.jsonEncode(line)
end

-- What this person hears from now on: { at, name, region, volume, speed }.
local function heard(film: any, eye: any, from: number, start: number): { any }
	local list = {}
	local log = film.game.session.soundLog
	for index = from, #log do
		local entry = log[index]
		if
			entry.peer == eye.client
			and film.sounds[entry.soundName]
			and not entry.looped
			and entry.volume > 0
		then
			table.insert(list, {
				at = entry.time - start,
				name = entry.soundName,
				region = entry.region and { entry.region.Min, entry.region.Max },
				volume = entry.volume * entry.gain,
				speed = entry.speed,
			})
		end
	end
	return list
end

--[[
	Records `beats` of the music. options:
		camera  function (seconds, film) -> CFrame, field of view; without it the camera of the game
		gui     true: with the interface, "tags": only the names above the balls
		eyes    several people at the same time: { "Mia", "Leo" }; each gets files of their own, <cut>_<name>
		before  function (seconds, film), called before every picture, for things people do meanwhile
		focus   the middle of what throws shadows, in the world
]]
function Film:cut(name: string, beats: number, options: any)
	local eyes = {}
	for _, who in options.eyes or { self.eye.name } do
		table.insert(eyes, {
			person = self.people[who],
			name = if options.eyes then `{name}_{string.lower(who)}` else name,
			known = {},
			count = 0,
			rare = {},
			lines = {},
		})
	end
	local start, soundsFrom = self.game.session.now, #self.game.session.soundLog + 1
	self.recording = true
	for frame = 0, math.ceil(beats * BEAT * FPS) do
		local t = frame / FPS
		if options.before then
			options.before(t, self)
		end
		if frame > 0 then
			step(self)
		end
		for _, eye in eyes do
			table.insert(eye.lines, describe(self, eye.person, eye, t, options))
		end
	end
	self.recording = false
	for _, eye in eyes do
		host.writeFile(`build/film/{self.scene}/{eye.name}.jsonl`, table.concat(eye.lines, "\n"))
		table.insert(self.cuts, {
			name = eye.name,
			beats = beats,
			sounds = heard(self, eye.person, soundsFrom, start),
			focus = options.focus and numbers(options.focus),
		})
	end
end

-- Call this at the end of a scene.
function Film:done()
	host.writeFile(`build/film/{self.scene}/cuts.json`, host.jsonEncode(self.cuts))
	for _, problem in self.game:problems({ "Failed to load" }) do
		print(problem)
	end
end

return Film
