--!strict
--[[
	Plays short sounds. A fixed number of Sound instances is used again and again; when there are more sounds than
	that, the ones that matter most are heard: loud and near before quiet and far.
]]

local SoundService = game:GetService("SoundService")

local Cues = require(script.Parent.Cues)
local Loader = require(script.Parent.Loader)
local Mixer = require(script.Parent.Mixer)
local Sources = require(script.Parent.Sources)

export type Options = {
	at: Vector3?, -- where in the world; without it the sound is for the whole screen
	part: BasePart?, -- the same, where this part is now
	volume: number?, -- 1 = as mixed
	pitch: number?, -- 1 = as mixed
	near: number?, -- full volume up to this many studs from the camera
}

type Voice = {
	sound: Sound,
	place: Attachment,
	name: string,
	weight: number, -- how much it matters
	started: number,
	ends: number,
}

local NEAR = 14 -- the camera is about 16 studs behind the own ball
local INAUDIBLE = 0.015
-- Two sounds of one name may only start this close together when the second one is this much louder.
local LOUDER = 1.4
local LIMITS = { 10, 16, 22 } -- voices by Quality.level

local Voices = {
	limit = LIMITS[3],
}

local voices: { Voice } = {}
local lastPick: { [string]: number } = {}
local lastStart: { [string]: number } = {}
local lastNews = 0 -- when the interface last made a sound that says something

-- Everything with a place in the world hangs on attachments of this part.
local stage = Instance.new("Part")
stage.Name = "Sounds"
stage.Size = Vector3.one
stage.Transparency = 1
stage.Anchored = true
stage.CanCollide = false
stage.CanTouch = false
stage.CanQuery = false
stage.CastShadow = false

local screen = Instance.new("Folder")
screen.Name = "ScreenSounds"

-- Builds a silent Sound with its place in the world.
function Voices.make(name: string): (Sound, Attachment)
	if not stage.Parent then
		stage.Parent = workspace
		screen.Parent = SoundService
	end
	local place = Instance.new("Attachment")
	place.Name = name
	place.Parent = stage
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	return sound, place
end

function Voices.setPlace(sound: Sound, place: Attachment, at: Vector3?)
	if at then
		place.WorldPosition = at
	end
	local parent: Instance = if at then place else screen
	if sound.Parent ~= parent then
		sound.Parent = parent
	end
end

-- The same as the engine's InverseTapered roll-off.
function Voices.gain(at: Vector3, near: number, reach: number): number
	local camera = workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - at).Magnitude else 0
	if distance <= near then
		return 1
	elseif distance >= reach then
		return 0
	end
	local taper = (reach - distance) / (reach - near)
	return math.min(near / distance, taper * taper)
end

function Voices.setQuality(level: number)
	Voices.limit = LIMITS[level] or LIMITS[2]
end

local function pick(name: string, regions: { { number } }): { number }
	local count = #regions
	local index = math.random(count)
	if index == lastPick[name] then
		index = index % count + 1
	end
	lastPick[name] = index
	return regions[index]
end

-- What an old sound is still worth: its beginning matters most.
local function worth(voice: Voice, time: number): number
	local left = math.clamp((voice.ends - time) / math.max(voice.ends - voice.started, 0.01), 0, 1)
	return voice.weight * left
end

-- Whether a new sound may start, and which running one it has to replace for that.
local function makeRoom(name: string, cue: Cues.Cue, weight: number, time: number): (boolean, Voice?)
	local same, active = 0, 0
	local weakest: Voice?, weakestSame: Voice?, newest: Voice? = nil, nil, nil
	for _, voice in voices do
		if voice.ends > time then
			active += 1
			if not weakest or worth(voice, time) < worth(weakest, time) then
				weakest = voice
			end
			if voice.name == name then
				same += 1
				if not weakestSame or worth(voice, time) < worth(weakestSame, time) then
					weakestSame = voice
				end
				if not newest or voice.started > newest.started then
					newest = voice
				end
			end
		end
	end
	if newest and time - newest.started < cue.gap then
		return weight > newest.weight * LOUDER, newest
	elseif not newest and time - (lastStart[name] or -1) < cue.gap then
		return false, nil
	elseif weakestSame and same >= cue.voices then
		return weight > worth(weakestSame, time), weakestSame
	elseif weakest and active >= Voices.limit then
		return weight > worth(weakest, time), weakest
	end
	return true, nil
end

-- A silent voice, if possible one that has the right file already.
local function free(id: string, time: number): Voice
	local other: Voice? = nil
	for _, voice in voices do
		if voice.ends <= time then
			if voice.sound.SoundId == id then
				return voice
			end
			other = voice
		end
	end
	if other then
		return other
	end
	local sound, place = Voices.make("Voice")
	local voice: Voice = { sound = sound, place = place, name = "", weight = 0, started = 0, ends = 0 }
	table.insert(voices, voice)
	return voice
end

-- Returns whether the sound can be heard, or nil when there is no sound of that name.
function Voices.play(name: string, options: Options?): boolean?
	local cue = Cues[name]
	if not cue then
		return nil
	end
	local source = Sources.find(name)
	if not source then
		return false
	end
	local at = if options then options.at or (options.part and options.part.Position) else nil
	local near = if options then options.near or NEAR else NEAR
	local volume = source.volume * (if options then options.volume or 1 else 1)
	local gain = if at then Voices.gain(at, near, cue.reach) else 1
	local weight = volume * gain * cue.rank
	if volume * gain < INAUDIBLE then
		return false
	end
	local time = os.clock()
	if cue.yields and time - lastNews < cue.yields then
		return false
	end
	local welcome, replaced = makeRoom(name, cue, weight, time)
	if not welcome then
		return false
	end
	if source.stereo and at then
		-- Wide sounds stay wide, they only get quieter with the distance.
		volume *= gain
		at = nil
	end

	local voice = replaced or free(source.id, time)
	local sound = voice.sound
	if replaced then
		sound:Stop()
	end
	local speed = (source.slow + (source.fast - source.slow) * math.random())
		* (if options then options.pitch or 1 else 1)
	local region = if source.regions then pick(name, source.regions) else nil
	if sound.SoundId ~= source.id then
		sound.SoundId = source.id
	end
	sound.Name = name
	sound.SoundGroup = Mixer.group(cue.group)
	sound.Volume = volume
	sound.PlaybackSpeed = speed
	sound.RollOffMinDistance = near
	sound.RollOffMaxDistance = math.max(cue.reach, near + 1)
	sound.PlaybackRegionsEnabled = region ~= nil
	local length = Loader.length(source.id)
	if region then
		sound.PlaybackRegion = NumberRange.new(region[1], region[2])
		length = region[2] - region[1]
	end
	sound.TimePosition = if region then region[1] else 0
	Voices.setPlace(sound, voice.place, at)
	sound:Play()

	length = if length > 0 then length / speed else 2
	voice.name, voice.weight, voice.started, voice.ends = name, weight, time, time + length + 0.05
	lastStart[name] = time
	if cue.group == "Interface" and cue.rank >= 2 then
		lastNews = time
	end
	if cue.music then
		Mixer.duck(name, cue.music, length * 0.8)
	end
	return true
end

return Voices
