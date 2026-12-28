--!strict
--[[
	Everything one hears except the music.

		Sounds.play("boing", { at = position })     a short sound; without a place it is for the whole screen.
		                                            Options: at (Vector3) or part, volume and pitch (1 = as mixed)
		local loop = Sounds.loop("fan", { at = p }) goes on until loop:stop(); loop:set(volume, pitch), loop:move(position)

	The names are in Audio/Cues. Sounds that are too quiet, too many or too close together are left out by themselves, so call it
	whenever something happens. What balls, scenery and the match sound like is in Audio/.
]]

local Audio = script.Parent.Parent.Audio
local BallSounds = require(Audio.BallSounds)
local Cues = require(Audio.Cues)
local Frame = require(script.Parent.Parent.Frame)
local Holes = require(script.Parent.Holes)
local Loops = require(Audio.Loops)
local Mixer = require(Audio.Mixer)
local News = require(Audio.News)
local Quality = require(script.Parent.Parent.Quality)
local Rolling = require(Audio.Rolling)
local Scenery = require(Audio.Scenery)
local Settings = require(script.Parent.Settings)
local Sources = require(Audio.Sources)
local State = require(script.Parent.State)
local Voices = require(Audio.Voices)

local Sounds = {}

-- Needed within the first seconds, in this order. All others are loaded after them.
local FIRST = {
	"putt_mid",
	"putt_hard",
	"bounce_wood",
	"bounce_soft",
	"land_turf",
	"cup_drop",
	"cup_ding",
	"ui_click",
	"hole_start",
	"roll_turf",
	"hole_par",
	"splash",
}
local LOAD_PAUSE = 0.35
local SLOWLY = 0.2 -- seconds between two looks at the scenery and the clock

local unknown: { [string]: boolean } = {}

local function complain(name: string)
	if not unknown[name] then
		unknown[name] = true
		warn(`[Sounds] there is no sound called "{name}"; the names are in Audio/Cues`)
	end
end

function Sounds.play(name: string, options: Voices.Options?)
	if Voices.play(name, options) == nil then
		complain(name)
	end
end

function Sounds.loop(name: string, options: Loops.Options?): Loops.Loop?
	local loop = Loops.start(name, options)
	if not loop then
		complain(name)
	end
	return loop
end

local function setQuality(level: number)
	Voices.setQuality(level)
	Rolling.seats = if level == 1 then 2 else 4
	Scenery.limit = if level == 1 then 3 else 5
end

local function loadAll()
	for _, name in FIRST do
		Sources.find(name)
	end
	for name, cue in Cues do
		-- Ambiences are long: only the one that is played gets loaded.
		if cue.group ~= "Ambience" then
			Sources.find(name)
			task.wait(LOAD_PAUSE)
		end
	end
end

function Sounds.start()
	setQuality(Quality.level)
	Quality.changed:connect(setQuality)
	Mixer.start(Settings.watch)
	BallSounds.start()
	News.start()

	Holes.opened:connect(function(hole: Holes.Hole)
		Scenery.open(hole)
		Scenery.updateAir()
	end)
	Holes.rebuilt:connect(function(hole: Holes.Hole)
		Scenery.close()
		Scenery.open(hole)
	end)
	Holes.closed:connect(function()
		Scenery.close()
		Rolling.clear()
	end)
	if Holes.current then
		Scenery.open(Holes.current)
	end
	State.watch("Phase", Scenery.updateAir)

	local wait = 0
	Frame.on("Overlay", function(dt)
		wait -= dt
		if wait <= 0 then
			wait = SLOWLY
			Scenery.updateMarkers()
			News.updateSlowly()
		end
		BallSounds.update()
		Rolling.update(dt)
		Scenery.update()
		News.update()
		Loops.update(dt)
		Mixer.update(dt)
	end)
	loadAll()
end

return Sounds
