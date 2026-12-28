--!strict
--[[
	Sounds that go on until somebody ends them: rolling balls, windmills, the birds of a course. They start, change and
	end smoothly, so nothing clicks, and a loop that is silent for a moment costs nothing.

		local loop = Loops.start("roll_turf", { at = position, volume = 0 })
		loop:set(0.6, 1.2)         -- volume and pitch
		loop:move(position)
		loop:stop()                -- fades out
]]

local Cues = require(script.Parent.Cues)
local Loader = require(script.Parent.Loader)
local Mixer = require(script.Parent.Mixer)
local Sources = require(script.Parent.Sources)
local Voices = require(script.Parent.Voices)

export type Options = {
	at: Vector3?,
	part: BasePart?, -- follows this part
	volume: number?,
	pitch: number?,
	near: number?,
	reach: number?,
	fade: number?, -- seconds, 0.12 without it
}

type Channel = { sound: Sound, place: Attachment }

type Data = {
	name: string,
	volume: number,
	pitch: number,
	at: Vector3?,
	part: BasePart?,
	near: number,
	reach: number,
	fade: number,

	_source: Sources.Source?,
	_retryAt: number,
	_channel: Channel?,
	_heard: number, -- the volume it has now, before the mix
	_written: number,
	_speed: number,
	_ending: boolean,
}

local Loop = {}
Loop.__index = Loop
export type Loop = typeof(setmetatable({} :: Data, Loop))

local RETRY = 1
-- Our own loops come with 0.2 s of themselves on both sides; the player may run into it without anybody noticing.
local PADDING = 0.15
local SILENT = 0.004

local Loops = {}

local running: { Loop } = {}
local spare: { Channel } = {}

function Loop.set(self: Loop, volume: number, pitch: number?)
	self.volume = volume
	self.pitch = pitch or self.pitch
end

function Loop.move(self: Loop, at: Vector3)
	self.at = at
end

function Loop.stop(self: Loop)
	self._ending = true
	self.volume = 0
end

local function begin(loop: Loop, source: Sources.Source)
	local channel = table.remove(spare)
	if not channel then
		local sound, place = Voices.make("Loop")
		channel = { sound = sound, place = place }
	end
	local sound = (channel :: Channel).sound
	loop._channel = channel
	local region = source.regions and source.regions[1]
	sound.Name = loop.name
	sound.SoundId = source.id
	sound.SoundGroup = Mixer.group(Cues[loop.name].group)
	sound.Looped = true
	sound.Volume = 0
	loop._written = 0
	loop._speed = loop.pitch * (source.slow + source.fast) / 2
	sound.PlaybackSpeed = loop._speed
	sound.RollOffMinDistance = loop.near
	sound.RollOffMaxDistance = loop.reach
	sound.PlaybackRegionsEnabled = region ~= nil
	local from, to = 0, Loader.length(source.id)
	if region then
		from, to = region[1], region[2]
		local padding = if source.padded then PADDING else 0
		sound.PlaybackRegion = NumberRange.new(math.max(from - padding, 0), to + padding)
		sound.LoopRegion = NumberRange.new(from, to)
	end
	-- Anywhere in the loop, so that two of the same kind do not run in step.
	sound.TimePosition = from + (to - from) * 0.9 * math.random()
	Voices.setPlace(sound, (channel :: Channel).place, loop.at)
	sound:Play()
end

local function release(loop: Loop)
	local channel = loop._channel
	if channel then
		channel.sound:Stop()
		table.insert(spare, channel)
		loop._channel = nil
	end
end

local function advance(loop: Loop, dt: number, time: number)
	if loop.part then
		loop.at = loop.part.Position
	end
	local target = loop.volume
	if target > 0 and not loop._channel then
		if not loop._source and time >= loop._retryAt then
			loop._source = Sources.find(loop.name)
			loop._retryAt = time + RETRY
		end
		if loop._source then
			begin(loop, loop._source)
		end
	end
	local channel, source = loop._channel, loop._source
	if not channel or not source then
		loop._heard = 0
		return
	end

	loop._heard += (target - loop._heard) * (1 - math.exp(-dt * 3 / loop.fade))
	if target <= 0 and loop._heard < SILENT then
		loop._heard = 0
		release(loop)
		return
	end
	local sound = channel.sound
	if math.abs(loop._heard - loop._written) > 0.003 then
		loop._written = loop._heard
		sound.Volume = loop._heard * source.volume
	end
	local speed = loop.pitch * (source.slow + source.fast) / 2
	if math.abs(speed - loop._speed) > 0.008 then
		loop._speed = speed
		sound.PlaybackSpeed = speed
	end
	if loop.at and channel.place.WorldPosition ~= loop.at then
		channel.place.WorldPosition = loop.at
	end
end

-- nil when there is no sound of that name.
function Loops.start(name: string, options: Options?): Loop?
	local cue = Cues[name]
	if not cue then
		return nil
	end
	local wanted: Options = options or {}
	local at = wanted.at or (wanted.part and wanted.part.Position)
	local reach = wanted.reach or cue.reach
	local loop: Loop = setmetatable(
		{
			name = name,
			volume = wanted.volume or 1,
			pitch = wanted.pitch or 1,
			at = at,
			part = wanted.part,
			near = wanted.near or math.min(14, reach * 0.25),
			reach = reach,
			fade = math.max(wanted.fade or 0.12, 0.02),
			_source = nil,
			_retryAt = 0,
			_channel = nil,
			_heard = 0,
			_written = 0,
			_speed = 0,
			_ending = false,
		} :: Data,
		Loop
	)
	table.insert(running, loop)
	return loop
end

function Loops.update(dt: number)
	local time = os.clock()
	for index = #running, 1, -1 do
		local loop = running[index]
		advance(loop, dt, time)
		if loop._ending and not loop._channel then
			running[index] = running[#running]
			running[#running] = nil
		end
	end
end

return Loops
