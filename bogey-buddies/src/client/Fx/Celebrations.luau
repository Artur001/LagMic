--!strict
--[[
	The celebrations of Shared/Catalog, 1.5 to 3 seconds each. Celebrations.start puts one on stage at the cup; several may
	run at the same time. A celebration is a function that takes a stage and returns what happens in every frame and how
	long it lasts. What it takes from the stage goes back by itself at the end.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bursts = require(script.Parent.Bursts)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Figures = require(script.Parent.Figures)
local Glow = require(script.Parent.Glow)
local Quality = require(script.Parent.Parent.Quality)
local Ribbons = require(script.Parent.Ribbons)
local others = require(script.Parent.Parent.UI.Others)

type Step = (t: number, dt: number) -> ()
type Sound = { at: number, name: string, pitch: number } -- `at`: seconds after the start
type Stage = {
	at: Vector3,
	size: number,
	share: number, -- of the figures: fewer on weak devices and for the balls of others
	colours: { Color3 },
	step: Step,
	seconds: number,
	age: number,
	sounds: { Sound }, -- those still to come, the next one first
	figures: { Figures.Figure },
	ribbons: { Ribbons.Ribbon },
}

export type Options = {
	size: number?,
	share: number?, -- 0 to 1
	ace: boolean?,
	accent: Color3?, -- of the course, for the extra fireworks of a hole in one
}

local MOST = { 2, 3, 4 } -- at the same time, by quality level; more turn into plain confetti
local SHARE = { 0.5, 0.75, 1 }
local WHITE = Color3.new(1, 1, 1)
local STRING = Color3.fromHex("F4EBD9")
local TAU = math.pi * 2

local Celebrations = {}

local stages: { Stage } = {}
local random = Random.new()

local function take(stage: Stage, kind: string, colours: { Color3 }): Figures.Figure
	local figure = Figures.take(kind, colours)
	table.insert(stage.figures, figure)
	return figure
end

local function ribbon(
	stage: Stage,
	from: Color3,
	to: Color3,
	life: number,
	clear: number,
	glow: number
): Ribbons.Ribbon?
	local new = Ribbons.take(from, to, life, clear, glow)
	if new then
		table.insert(stage.ribbons, new)
	end
	return new
end

local function hide(figure: Figures.Figure)
	if figure.scale > 0.05 then
		Figures.place(figure, CFrame.new(0, -900, 0), 0.05)
	end
end

local function number(stage: Stage, usual: number): number
	return math.max(math.round(usual * stage.share), 2)
end

-- One of the colours of the celebration.
local function colour(stage: Stage, index: number): Color3
	return stage.colours[(index - 1) % #stage.colours + 1]
end

-- Leans back a little: what looks up catches the light of the sky.
local LEAN = CFrame.Angles(-0.38, 0, 0)

-- Turned to the camera.
local function facing(position: Vector3): CFrame
	local eye = workspace.CurrentCamera.CFrame.Position - position
	return CFrame.new(position) * CFrame.Angles(0, math.atan2(eye.X, eye.Z), 0) * LEAN
end

local function level(angle: number): Vector3
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

-- A place beside the cup, on the side that the camera does not look from, so that high things stay in the picture.
local function behind(at: Vector3, index: number, distance: number): Vector3
	local eye = at - workspace.CurrentCamera.CFrame.Position
	return level(math.atan2(eye.Z, eye.X) + (index - 2) * 0.85) * distance
end

-- Grows a little too big, then right.
local function pop(t: number): number
	if t <= 0 then
		return 0
	elseif t >= 1 then
		return 1
	end
	local back = t - 1
	return 1 + 2.7 * back ^ 3 + 1.7 * back ^ 2
end

-- The rainbow of the fountain. There is one; a second fountain at the same time does without.
local RAINBOW = { "FF5D5D", "FF9A3D", "FFD629", "6DD66B", "4C8DFF" }
local rainbow: { beams: { Beam }, left: { Attachment }, right: { Attachment }, busy: boolean, shown: number }? =
	nil

local function bow()
	if rainbow then
		return rainbow
	end
	local new = { beams = {}, left = {}, right = {}, busy = false, shown = 0 }
	for index, hex in RAINBOW do
		local left, right, beam = Instance.new("Attachment"), Instance.new("Attachment"), Instance.new("Beam")
		beam.Name = "Rainbow"
		beam.Enabled = false
		beam.Attachment0, beam.Attachment1 = left, right
		beam.Color = ColorSequence.new(Color3.fromHex(hex))
		beam.LightInfluence, beam.LightEmission = 0, 0.2
		beam.FaceCamera = true
		beam.Segments = 16
		left.Parent, right.Parent = workspace.Terrain, workspace.Terrain
		beam.Parent = left
		new.beams[index], new.left[index], new.right[index] = beam, left, right
	end
	rainbow = new
	return new
end

local function showBow(clear: number)
	local found = rainbow
	if found and math.abs(found.shown - clear) > 0.04 then
		found.shown = clear
		local sequence = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, clear),
			NumberSequenceKeypoint.new(0.8, clear),
			NumberSequenceKeypoint.new(1, 1),
		})
		for _, beam in found.beams do
			beam.Transparency = sequence
			beam.Enabled = clear < 0.98
		end
	end
end

-- What is heard, besides the jingle and the applause of Audio/News. Rockets have their sounds where they fly.
local SOUNDS: { [string]: { Sound } } = {
	confetti = { { at = 0, name = "confetti", pitch = 1 } },
	starburst = {
		{ at = 0, name = "firework_burst", pitch = 1.3 },
		{ at = 0.3, name = "firework_crackle", pitch = 1.2 },
	},
	hearts = {
		{ at = 0.05, name = "bubble_pop", pitch = 0.9 },
		{ at = 0.3, name = "bubble_pop", pitch = 1.05 },
		{ at = 0.55, name = "bubble_pop", pitch = 1.2 },
	},
	planes = {
		{ at = 0.05, name = "swoosh_heavy", pitch = 1.6 },
		{ at = 0.8, name = "swoosh_heavy", pitch = 1.9 },
	},
	balloons = { { at = 0, name = "bubble_on", pitch = 1 }, { at = 2.2, name = "bubble_pop", pitch = 1 } },
	fountain = {
		{ at = 0, name = "confetti", pitch = 0.9 },
		{ at = 0.4, name = "firework_crackle", pitch = 1.3 },
	},
	coins = {
		{ at = 0.1, name = "coin", pitch = 0.95 },
		{ at = 0.3, name = "coin", pitch = 1.05 },
		{ at = 0.5, name = "coin", pitch = 1.15 },
	},
	butterflies = { { at = 0, name = "unfreeze", pitch = 1.3 } },
}

local function sound(name: string, at: Vector3, pitch: number)
	local sounds = others("Sounds")
	if sounds then
		sounds.play(name, { at = at, pitch = pitch })
	end
end

local ACTS: { [string]: (Stage) -> (Step, number) } = {
	confetti = function(stage: Stage): (Step, number)
		Bursts.play("confetti", stage.at, nil, nil, stage.share, stage.size)
		local streamers = {}
		for index = 1, number(stage, 5) do
			local paint = colour(stage, index)
			local one = ribbon(stage, paint, paint:Lerp(WHITE, 0.35), 0.8, 0, 0)
			if one then
				table.insert(streamers, {
					ribbon = one,
					out = level(index * 2.4 + random:NextNumber()) * random:NextNumber(3, 6),
					rise = random:NextNumber(17, 23),
				})
			end
		end
		return function(t: number)
			for index, streamer in streamers do
				-- Thrown up, slowed by the air, then sinking in curls.
				local slow = 1 - math.exp(-2.2 * t)
				local curl = level(t * 11 + index * 2) * 0.75 * math.min(t * 2, 1)
				local height = streamer.rise * slow / 2.2 * 1.3 - 3 * t * t * 0.6
				local place = streamer.out * slow + curl + Vector3.new(0, height, 0)
				Ribbons.move(streamer.ribbon, stage.at + place * stage.size, 0.34 * stage.size)
			end
		end,
			1.9
	end,

	starburst = function(stage: Stage): (Step, number)
		Bursts.play("glitter", stage.at + Vector3.yAxis, nil, stage.colours[1], 1, stage.size)
		local count = number(stage, 10)
		local stars = {}
		for index = 1, count do
			stars[index] = take(stage, "star", { colour(stage, if index % 5 == 0 then 3 else 1) })
		end
		return function(t: number)
			for index, star in stars do
				local age = t - (index % 2) * 0.09
				local size = 1.5 * pop(age / 0.4) * math.clamp((1.7 - age) / 0.3, 0, 1)
				if size <= 0.05 then
					hide(star)
				else
					local angle = index / count * TAU + age * 0.7
					local out = 5.4 * (1 - math.exp(-2.4 * age)) * (0.8 + 0.2 * (index % 2))
					local height = math.max(0.6 + (13.5 + index % 2 * 2) * age - 8.8 * age * age, 0.4)
					local place = stage.at + (level(angle) * out + Vector3.new(0, height, 0)) * stage.size
					Figures.place(
						star,
						facing(place) * CFrame.Angles(math.sin(age * 5 + index) * 0.5, 0, age * 5),
						size * stage.size
					)
				end
			end
		end,
			1.8
	end,

	hearts = function(stage: Stage): (Step, number)
		local count = number(stage, 9)
		local hearts = {}
		for index = 1, count do
			hearts[index] = {
				figure = take(stage, "heart", { colour(stage, if index % 4 == 0 then 3 else index % 2 + 1) }),
				angle = index * 2.4,
				out = random:NextNumber(1.2, 2.8),
				rise = random:NextNumber(3, 4.6),
				size = random:NextNumber(1, 1.6),
				start = index * 0.09,
				popped = false,
			}
		end
		return function(t: number)
			for index, heart in hearts do
				local age = t - heart.start
				local ends = 1.25 + index / count * 0.75
				if age <= 0 or heart.popped then
					continue
				end
				local sway = math.sin(age * 4 + index) * 0.7
				local out = level(heart.angle) * heart.out * (1 - math.exp(-3 * age))
				local place = stage.at + (out + Vector3.new(0, 0.3 + heart.rise * age, 0)) * stage.size
				local frame = facing(place) * CFrame.new(sway * 0.6, 0, 0) * CFrame.Angles(0, 0, -sway * 0.45)
				if age >= ends then
					heart.popped = true
					hide(heart.figure)
					local paint = heart.figure.entries[1].part.Color
					Bursts.play("heart_pop", frame.Position, nil, paint, 1, stage.size)
				else
					local beat = 1 + 0.08 * math.max(math.sin(age * 12), 0)
					Figures.place(heart.figure, frame, heart.size * pop(age / 0.35) * beat * stage.size)
				end
			end
		end,
			2.9
	end,

	planes = function(stage: Stage): (Step, number)
		local count = number(stage, 5)
		local planes = {}
		local turn = random:NextNumber(0, TAU)
		for index = 1, count do
			local paint = colour(stage, index)
			planes[index] = {
				figure = take(stage, "plane", { paint, colour(stage, index + 1) }),
				ribbon = ribbon(
					stage,
					if index % 3 == 1 then colour(stage, 2) else paint,
					WHITE,
					0.45,
					0.35,
					0
				),
				way = level(turn + index / count * TAU),
				start = (index - 1) * 0.1,
			}
		end
		local LOOP, RADIUS = 0.75, 1.9
		-- Climbs, flies one loop, sails away. Returns the place around the cup and which way is up for the pilot.
		local function course(way: Vector3, t: number): (Vector3, Vector3)
			local around = math.clamp((t - 0.45) / LOOP, 0, 1) * TAU
			local forward = 1 + 5.5 * t + math.sin(around) * RADIUS + math.max(t - 1.2, 0) ^ 2 * 9
			local height = 0.6 + 4.4 * (1 - math.exp(-3 * t)) + RADIUS * (1 - math.cos(around)) + t * 0.8
			return way * forward + Vector3.new(0, height, 0),
				Vector3.yAxis * math.cos(around) - way * math.sin(around)
		end
		return function(t: number)
			for _, plane in planes do
				local age = t - plane.start
				if age <= 0 then
					continue
				end
				local place, up = course(plane.way, age)
				local ahead = course(plane.way, age + 0.02)
				local size = 1.7 * pop(age / 0.3) * math.clamp((2.3 - age) / 0.45, 0, 1)
				if size <= 0.05 then
					hide(plane.figure)
				else
					local centre = stage.at + place * stage.size
					Figures.place(
						plane.figure,
						CFrame.lookAlong(centre, ahead - place, up),
						size * stage.size
					)
					if plane.ribbon then
						Ribbons.move(plane.ribbon, centre, 0.16 * stage.size)
					end
				end
			end
		end,
			2.7
	end,

	balloons = function(stage: Stage): (Step, number)
		local count = number(stage, 6)
		local balloons = {}
		for index = 1, count do
			balloons[index] = {
				figure = take(stage, "balloon", { colour(stage, index), WHITE, STRING }),
				way = level(index * 2.4) * random:NextNumber(1.4, 2.6),
				rise = random:NextNumber(3.4, 4.6),
				start = (index - 1) * 0.15,
			}
		end
		local popped = false
		return function(t: number)
			for index, balloon in balloons do
				local age = t - balloon.start
				local last = index == count
				if age <= 0 or (last and popped) then
					continue
				end
				local out = balloon.way * (1 - math.exp(-1.6 * age))
				local sway = Vector3.new(math.sin(age * 2.6 + index), 0, math.cos(age * 2.1 + index)) * 0.25
				local place = stage.at
					+ (out + sway + Vector3.new(0, 1.2 + balloon.rise * age, 0)) * stage.size
				if last and age > 1.35 then
					popped = true
					hide(balloon.figure)
					Bursts.play("balloon_pop", place, nil, colour(stage, index), 1, stage.size)
					continue
				end
				local size = 1.75 * pop(age / 0.45) * math.clamp((2.75 - age) / 0.5, 0, 1)
				if size <= 0.05 then
					hide(balloon.figure)
				else
					Figures.place(
						balloon.figure,
						facing(place) * CFrame.Angles(0.38 + sway.Z * 0.5, 0, -sway.X * 0.6),
						size * stage.size
					)
				end
			end
		end,
			3
	end,

	fountain = function(stage: Stage): (Step, number)
		Bursts.play("jet", stage.at, nil, nil, stage.share, stage.size)
		local arc = bow()
		local mine = not arc.busy
		if mine then
			arc.busy = true
			arc.shown = 1
			local across = facing(stage.at).RightVector -- level, whatever the lean
			for index, beam in arc.beams do
				local radius = (5.2 - index * 0.36) * stage.size
				local up = CFrame.fromMatrix(Vector3.zero, Vector3.yAxis, across)
				local down = CFrame.fromMatrix(Vector3.zero, -Vector3.yAxis, -across)
				arc.left[index].WorldCFrame = up + stage.at - across * radius
				arc.right[index].WorldCFrame = down + stage.at + across * radius
				beam.CurveSize0, beam.CurveSize1 = radius * 1.33, radius * 1.33
				beam.Width0, beam.Width1 = 0.4 * stage.size, 0.4 * stage.size
			end
		end
		return function(t: number)
			if mine then
				showBow(1 - 0.6 * math.clamp((t - 0.5) / 0.5, 0, 1) * math.clamp((2.7 - t) / 0.6, 0, 1))
				if t >= 2.7 then
					arc.busy = false
				end
			end
		end,
			2.8
	end,

	coins = function(stage: Stage): (Step, number)
		local count = number(stage, 12)
		local coins = {}
		for index = 1, count do
			coins[index] = {
				figure = take(stage, "coin", { colour(stage, 1), colour(stage, 2) }),
				start = math.floor((index - 1) / 2) * 0.13,
				side = (index % 2) * math.pi,
				melted = false,
			}
		end
		return function(t: number)
			for _, coin in coins do
				local age = t - coin.start
				if age <= 0 or coin.melted then
					continue
				end
				local way = math.min(age / 1.45, 1)
				local angle = coin.side + age * 5.2
				local height = 0.4 + 7 * (1 - (1 - way) ^ 1.7)
				local place = stage.at
					+ (level(angle) * (1.1 + 1.1 * math.sin(way * math.pi)) + Vector3.new(0, height, 0))
						* stage.size
				if way >= 1 then
					coin.melted = true
					hide(coin.figure)
					Bursts.play("coin_glow", place, nil, nil, 1, stage.size)
				else
					-- Turns calmly while it rises and flips over at the top.
					local flip = math.clamp((way - 0.6) / 0.4, 0, 1)
					Figures.place(
						coin.figure,
						CFrame.new(place)
							* CFrame.Angles(0, age * 4, 0)
							* CFrame.Angles(flip * flip * TAU * 1.5, 0, 0),
						1.05 * pop(age / 0.3) * stage.size
					)
				end
			end
		end,
			2.5
	end,

	butterflies = function(stage: Stage): (Step, number)
		Bursts.play("glitter", stage.at + Vector3.yAxis, nil, stage.colours[2], 1, stage.size)
		local count = number(stage, 7)
		local dark = Color3.fromHex("4A3B52")
		local swarm = {}
		for index = 1, count do
			local wings = { colour(stage, index), colour(stage, index):Lerp(WHITE, 0.65) }
			swarm[index] = {
				body = take(stage, "body", { dark }),
				left = take(stage, "wing", wings),
				right = take(stage, "wing", wings),
				angle = index / count * TAU,
				height = random:NextNumber(2, 4.4),
				size = random:NextNumber(1.3, 1.9),
			}
		end
		local function course(one: any, t: number): Vector3
			local out = 3 * (1 - math.exp(-3 * t)) + math.max(t - 1.6, 0) ^ 2 * 9
			local height = one.height * (1 - math.exp(-2.4 * t)) + 0.4 * math.sin(t * 6 + one.angle)
			return level(one.angle + 3.2 * math.min(t, 1.6) + math.max(t - 1.6, 0) * 0.8) * out
				+ Vector3.new(0, height + math.max(t - 1.6, 0) * 3, 0)
		end
		return function(t: number)
			for _, one in swarm do
				local size = one.size * pop(t / 0.4) * math.clamp((2.7 - t) / 0.4, 0, 1) * stage.size
				if size <= 0.05 then
					hide(one.body)
					hide(one.left)
					hide(one.right)
				else
					local place, ahead = course(one, t), course(one, t + 0.03)
					local frame = CFrame.lookAlong(stage.at + place * stage.size, ahead - place)
					local flap = 0.35 + 0.85 * math.sin(t * 17 + one.angle * 3)
					Figures.place(one.body, frame, size)
					Figures.place(one.right, frame * CFrame.Angles(0, 0, flap), size)
					-- The left wing is the right one, seen from below.
					Figures.place(one.left, frame * CFrame.Angles(0, 0, math.pi - flap), size)
				end
			end
		end,
			2.8
	end,

	fireworks = function(stage: Stage): (Step, number)
		local rockets = {}
		for index = 1, 3 do
			local paint = colour(stage, index)
			rockets[index] = {
				figure = take(stage, "rocket", { WHITE, paint }),
				ribbon = ribbon(stage, Color3.fromHex("FFE27A"), Color3.fromHex("FF8A2F"), 0.35, 0.1, 0.5),
				paint = paint,
				way = behind(stage.at, index, 5),
				height = 6.6 + index * 1.2,
				start = (index - 1) * 0.5,
				trail = 0,
				burst = false,
				heard = false,
			}
		end
		local CLIMB = 0.75
		return function(t: number, dt: number)
			for _, rocket in rockets do
				local age = t - rocket.start
				if age <= 0 or rocket.burst then
					continue
				elseif not rocket.heard then
					rocket.heard = true
					sound("firework_up", stage.at, 1)
				end
				local function course(share: number): Vector3
					local eased = 1 - (1 - share) ^ 1.8
					return rocket.way * share + Vector3.new(0, rocket.height * eased, 0)
				end
				local share = math.min(age / CLIMB, 1)
				local place = stage.at + course(share) * stage.size
				if share >= 1 then
					rocket.burst = true
					hide(rocket.figure)
					if rocket.ribbon then
						rocket.ribbon.trail.Enabled = false
					end
					Bursts.play("flower", place, nil, rocket.paint, stage.share, stage.size)
					Glow.flash(place, rocket.paint, 40, 2, 0.6)
					sound("firework_burst", place, 1)
				else
					local up = (course(share + 0.02) - course(share)).Unit
					Figures.place(rocket.figure, Bursts.frame(place, up), 1.6 * pop(age / 0.15) * stage.size)
					if rocket.ribbon then
						Ribbons.move(rocket.ribbon, place - up * 0.6 * stage.size, 0.3 * stage.size)
					end
					rocket.trail += dt
					if rocket.trail > 0.045 then
						rocket.trail = 0
						Bursts.play("rocket", place - up * 0.7 * stage.size, -up, nil, 1, stage.size)
					end
				end
			end
		end,
			2.9
	end,
}

-- Follows whatever a player celebrates with when the ball went in at once: gold from the cup, then slow fireworks.
local function ace(stage: Stage): (Step, number)
	Bursts.play("ace", stage.at, nil, nil, stage.share, stage.size)
	Glow.flash(stage.at + Vector3.new(0, 4, 0), stage.colours[1], 34, 2.5, 1.6)
	local fired = 0
	return function(t: number)
		if fired < 3 and t >= 0.7 + fired * 0.6 then
			fired += 1
			local way = behind(stage.at, fired, 5) + Vector3.new(0, 7.5 + fired * 1.2, 0)
			local paint = colour(stage, fired)
			Bursts.play("flower", stage.at + way * stage.size, nil, paint, stage.share, stage.size)
			Glow.flash(stage.at + way * stage.size, paint, 40, 1.6, 0.6)
			sound("firework_burst", stage.at + way * stage.size, 0.9)
			sound("firework_crackle", stage.at + way * stage.size, 1)
		end
	end,
		3.2
end

local function open(
	act: (Stage) -> (Step, number),
	at: Vector3,
	colours: { Color3 },
	options: Options,
	sounds: { Sound }?
)
	local stage: Stage = {
		at = at,
		size = options.size or 1,
		share = (options.share or 1) * SHARE[Quality.level] * (if Bursts.calm then 0.5 else 1),
		colours = colours,
		step = nil :: any,
		seconds = 0,
		age = 0,
		sounds = table.clone(sounds or {}),
		figures = {},
		ribbons = {},
	}
	stage.step, stage.seconds = act(stage)
	table.insert(stages, stage)
end

local function close(index: number)
	local stage = stages[index]
	stages[index] = stages[#stages]
	stages[#stages] = nil
	for _, figure in stage.figures do
		Figures.give(figure)
	end
	for _, one in stage.ribbons do
		Ribbons.give(one)
	end
end

-- Plays a celebration at the cup. `at` is the middle of its rim, in the world.
function Celebrations.start(id: string, at: Vector3, options: Options?)
	local chosen: Options = options or {}
	local entry = Catalog.get("Celebration", id)
	if not entry or not ACTS[id] then
		id = "confetti"
		entry = Catalog.get("Celebration", id)
	end
	if chosen.ace then
		local gold = chosen.accent or Color3.fromHex("FFC83D")
		open(ace, at, { gold, Color3.fromHex("FF8AC4"), Color3.fromHex("5CC8FF") }, chosen)
	end
	if #stages >= MOST[Quality.level] and not chosen.ace then
		Bursts.play("confetti", at, nil, nil, 0.5, 0.6)
		return
	end
	local colours = {}
	for index, hex in (entry :: Catalog.Entry).colours do
		colours[index] = Color3.fromHex(hex)
	end
	open(ACTS[id], at, colours, chosen, SOUNDS[id])
end

-- Two friends finished one after the other: two ribbons in their colours wind around each other out of the cup and meet
-- in a heart.
function Celebrations.duo(at: Vector3, first: Color3, second: Color3)
	open(function(stage: Stage): (Step, number)
		local pair = {
			ribbon(stage, first, first:Lerp(WHITE, 0.4), 1.1, 0.05, 0.25),
			ribbon(stage, second, second:Lerp(WHITE, 0.4), 1.1, 0.05, 0.25),
		}
		local heart = take(stage, "heart", { Color3.fromHex("FF5D8F") })
		local top = Vector3.new(0, 7.4, 0)
		local met = false
		return function(t: number)
			local way = math.min(t / 1.15, 1)
			local radius = 1.9 * math.sin(way * math.pi) ^ 0.8
			for index, one in pair do
				if one and way < 1 then
					local angle = way * way * 13 + index * math.pi
					local place = level(angle) * radius + top * way
					Ribbons.move(one, stage.at + place, 0.55)
				end
			end
			if way >= 1 then
				local age = t - 1.15
				if not met then
					met = true
					Bursts.play("heart_pop", stage.at + top, nil, Color3.fromHex("FF8AC4"), 1, 1.6)
					Bursts.play("glitter", stage.at + top, nil, Color3.fromHex("FFD629"), 1, 1.6)
				end
				local beat = 1 + 0.12 * math.max(math.sin(age * 9), 0)
				local size = 2.6 * pop(age / 0.35) * beat * math.clamp((1.5 - age) / 0.3, 0, 1)
				if size <= 0.05 then
					hide(heart)
				else
					Figures.place(heart, facing(stage.at + top), size)
				end
			end
		end,
			2.8
	end, at, { first, second }, {})
end

function Celebrations.update(dt: number)
	for index = #stages, 1, -1 do
		local stage = stages[index]
		stage.age += dt
		stage.step(stage.age, dt)
		while stage.sounds[1] and stage.sounds[1].at <= stage.age do
			local new = table.remove(stage.sounds, 1) :: Sound
			sound(new.name, stage.at, new.pitch)
		end
		if stage.age >= stage.seconds then
			close(index)
		end
	end
end

function Celebrations.running(): number
	return #stages
end

function Celebrations.clear()
	for index = #stages, 1, -1 do
		close(index)
	end
	local arc = rainbow
	if arc then
		arc.busy = false
		showBow(1)
	end
end

return Celebrations
