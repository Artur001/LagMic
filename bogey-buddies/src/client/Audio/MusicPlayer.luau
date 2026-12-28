--!strict
--[[
	Plays one piece of music at a time and fades to the next one. Our own pieces repeat without a seam; until they are in the
	place, each name stands for a short playlist from Roblox's library.

		MusicPlayer.want("music_clover")   keeps playing when it is playing already
		MusicPlayer.update(dt)             every frame
]]

local FreeSounds = require(script.Parent.FreeSounds)
local Loader = require(script.Parent.Loader)
local Mixer = require(script.Parent.Mixer)
local Regions = require(script.Parent.Regions)
local Sources = require(script.Parent.Sources)
local Voices = require(script.Parent.Voices)

type Deck = { sound: Sound, level: number, written: number, volume: number }

local MusicPlayer = {
	playing = "", -- the piece that can be heard
}

local FADE_OUT = 1.4
local FADE_IN = 0.6
local BREATH = 2.5 -- seconds of silence between two tracks of a playlist
local FREE_VOLUME = 0.55 -- the tracks of the library are louder than ours
local RETRY = 0.5

local decks: { Deck } = {}
local current: Deck? = nil
local wanted = ""
local nextTry = 0
local track: { [string]: number } = {} -- where each playlist continues
local isPlaylist = false

local function deck(): Deck
	for _, one in decks do
		if one ~= current and one.level <= 0 then
			return one
		end
	end
	local sound, place = Voices.make("Music")
	sound.SoundGroup = Mixer.group("Music")
	sound.Volume = 0
	Voices.setPlace(sound, place, nil)
	local new: Deck = { sound = sound, level = 0, written = 0, volume = 1 }
	table.insert(decks, new)
	return new
end

local function begin(id: string, volume: number, loop: { from: number, to: number }?)
	local new = deck()
	local sound = new.sound
	sound:Stop()
	sound.Name = wanted
	sound.SoundId = id
	sound.Looped = loop ~= nil
	sound.PlaybackRegionsEnabled = loop ~= nil
	if loop then
		sound.LoopRegion = NumberRange.new(loop.from, loop.to)
	end
	sound.TimePosition = if loop then loop.from else 0
	sound.Volume = 0
	new.level, new.written, new.volume = 0.001, 0, volume
	sound:Play()
	current = new
	MusicPlayer.playing = wanted
end

-- Starts the wanted music if it has arrived. Returns whether it plays now.
local function tryToPlay(): boolean
	local own = Sources.own(wanted)
	if own then
		local state = Loader.state(own, true)
		local region = Regions.music[wanted]
		if state == "ready" and region then
			isPlaylist = false
			begin(own, region.gain, region)
			return true
		elseif state == "waiting" then
			return false
		end
	end
	local list = FreeSounds.music[wanted]
	if not list then
		return false
	end
	local first = track[wanted] or 1
	for step = 0, #list - 1 do
		local index = (first + step - 1) % #list + 1
		local state = Loader.state(list[index])
		if state == "ready" then
			track[wanted] = index % #list + 1
			isPlaylist = true
			begin(list[index], FREE_VOLUME, nil)
			return true
		elseif state == "waiting" then
			return false
		end
	end
	return false
end

function MusicPlayer.want(name: string)
	if name ~= wanted then
		wanted = name
		nextTry = 0
		current = nil -- fades out
		MusicPlayer.playing = ""
	end
end

-- Loads a piece that will be needed soon.
function MusicPlayer.prepare(name: string)
	local own = Sources.own(name)
	if own then
		Loader.state(own)
	elseif FreeSounds.music[name] then
		Loader.state(FreeSounds.music[name][track[name] or 1])
	end
end

function MusicPlayer.update(dt: number)
	local time = os.clock()
	if current then
		if isPlaylist and not current.sound.Playing then
			current.level = 0
			current = nil
			nextTry = time + BREATH
		end
	elseif wanted ~= "" and time >= nextTry then
		nextTry = time + RETRY
		tryToPlay()
	end
	for _, one in decks do
		if one.level > 0 then
			local target = if one == current then 1 else 0
			one.level = if target == 1
				then math.min(one.level + dt / FADE_IN, 1)
				else math.max(one.level - dt / FADE_OUT, 0)
			-- A sine keeps the sum of two crossing pieces even.
			local volume = one.volume * math.sin(one.level * math.pi / 2)
			if math.abs(volume - one.written) > 0.004 or one.level == target then
				if volume ~= one.written then
					one.written = volume
					one.sound.Volume = volume
				end
			end
			if one.level == 0 then
				one.sound:Stop()
			end
		end
	end
end

return MusicPlayer
