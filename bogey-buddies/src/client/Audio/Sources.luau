--!strict
--[[
	Which file stands behind a name right now: our own one if it is in the place and loads, otherwise the first sound of
	Roblox's library that loads, otherwise a file that is part of every client, otherwise nothing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cues = require(script.Parent.Cues)
local FreeSounds = require(script.Parent.FreeSounds)
local Loader = require(script.Parent.Loader)
local Regions = require(script.Parent.Regions)

export type Source = {
	id: string,
	regions: { { number } }?, -- { start, end } of every variation, nil = the whole file
	volume: number,
	slow: number, -- playback speed between these two
	fast: number,
	stereo: boolean, -- not made for a place in the world
	padded: boolean, -- a loop with a bit of itself on both sides
}

local Sources = {}

local folder: Instance? = nil
local made: { [string]: { [string]: Source } } = {} -- by id, then name

-- The id of one of our own files ("sfx_main", "music_clover"), which the server has put into OwnAudio.
function Sources.own(file: string): string?
	if not folder then
		folder = ReplicatedStorage:FindFirstChild("OwnAudio")
	end
	local sound = if folder then folder:FindFirstChild(file) else nil
	return if sound and sound:IsA("Sound") and sound.SoundId ~= "" then sound.SoundId else nil
end

local function remember(id: string, name: string, make: () -> Source): Source
	local list = made[id]
	if not list then
		list = {}
		made[id] = list
	end
	local source = list[name]
	if not source then
		source = make()
		list[name] = source
	end
	return source
end

local function ownSource(id: string, name: string): Source
	return remember(id, name, function()
		local region, cue = Regions.sounds[name], Cues[name]
		return {
			id = id,
			regions = region.regions,
			volume = region.gain * cue.volume,
			slow = 1 - cue.sway,
			fast = 1 + cue.sway,
			stereo = region.stereo,
			padded = region.loop,
		}
	end)
end

local function freeSource(id: string, name: string, builtIn: boolean): Source
	return remember(id, name, function()
		local cue = Cues[name]
		local free = FreeSounds.sounds[cue.free :: string]
		-- A file may be shorter than its description says.
		local region = free.region
		if region and (builtIn or region[1] >= Loader.length(id)) then
			region = nil
		end
		return {
			id = id,
			regions = if region then { region } else nil,
			volume = free.volume * cue.volume * (if builtIn then 0.7 else 1),
			slow = free.speed[1] * cue.freeSpeed,
			fast = free.speed[2] * cue.freeSpeed,
			stereo = false,
			padded = false,
		}
	end)
end

--[[
	The source to play now, nil when there is none (yet). Asking is what starts loading, so ask early for sounds that are
	needed soon. The second result tells whether it is worth asking again: something is still on its way.
]]
function Sources.find(name: string): (Source?, boolean)
	local cue, region = Cues[name], Regions.sounds[name]
	local waiting = false
	local own = if region then Sources.own(region.file) else nil
	if own then
		local state = Loader.state(own, true)
		if state == "ready" then
			return ownSource(own, name), false
		end
		waiting = state == "waiting"
	end
	local free = if cue.free then FreeSounds.sounds[cue.free] else nil
	if not free then
		return nil, waiting
	end
	if not waiting then
		-- Look for one that works before giving a broken one another chance.
		for _, id in free.ids do
			if Loader.isReady(id) then
				return freeSource(id, name, false), false
			end
		end
		for _, id in free.ids do
			if Loader.state(id) == "waiting" then
				waiting = true
				break
			end
		end
	end
	return if free.last then freeSource(free.last, name, true) else nil, waiting
end

return Sources
