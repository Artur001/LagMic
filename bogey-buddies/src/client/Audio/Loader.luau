--!strict
--[[
	Finds out which sound files work on this device. An id can be fine for everybody else and still fail here, and the
	engine does not try again by itself, so every file is started once, silently: only a sound that has a length has
	really arrived. The silent copy stays, which keeps the file in memory.
]]

local ContentProvider = game:GetService("ContentProvider")

export type State = "waiting" | "ready" | "failed"

local AT_ONCE = 5
local PATIENCE = 25 -- seconds; a slow phone may need that long for a piece of music
local GRACE = 1.5 -- the engine sometimes reports a failure and then loads the file after all
local RETRY = 120 -- seconds until a file that failed gets another chance

type Probe = { state: State, sound: Sound?, retryAt: number }

local Loader = {}

local probes: { [string]: Probe } = {}
local queue: { string } = {}
local running = 0

local holder = Instance.new("Folder")
holder.Name = "LoadedSounds"

local function hasArrived(sound: Sound): boolean
	return sound.IsLoaded or sound.TimeLength > 0
end

local function try(id: string): Sound?
	local sound = Instance.new("Sound")
	sound.Name = "Probe"
	sound.SoundId = id
	sound.Volume = 0
	sound.Parent = holder
	sound:Play()
	local deadline = os.clock() + PATIENCE
	-- The only news about a failure. Asked after Play, because for a sound that never played it is often wrong.
	task.spawn(function()
		ContentProvider:PreloadAsync({ sound }, function(_, status: Enum.AssetFetchStatus)
			if status == Enum.AssetFetchStatus.Failure then
				deadline = math.min(deadline, os.clock() + GRACE)
			end
		end)
	end)
	while not hasArrived(sound) and os.clock() < deadline do
		task.wait(0.1)
	end
	sound:Stop()
	if hasArrived(sound) then
		return sound
	end
	sound:Destroy()
	return nil
end

local function work()
	running += 1
	while #queue > 0 do
		local id = table.remove(queue, 1) :: string
		local probe = probes[id]
		probe.sound = try(id)
		probe.state = if probe.sound then "ready" else "failed"
		probe.retryAt = os.clock() + RETRY
	end
	running -= 1
end

-- How it stands with a file. Asking for the first time starts to load it; `first` puts it at the head of the queue.
function Loader.state(id: string, first: boolean?): State
	local probe = probes[id]
	if probe and not (probe.state == "failed" and os.clock() > probe.retryAt) then
		return probe.state
	end
	probes[id] = { state = "waiting", sound = nil, retryAt = 0 }
	table.insert(queue, if first then 1 else #queue + 1, id)
	if running < AT_ONCE then
		if not holder.Parent then
			holder.Parent = workspace
		end
		task.spawn(work)
	end
	return "waiting"
end

function Loader.isReady(id: string): boolean
	local probe = probes[id]
	return probe ~= nil and probe.state == "ready"
end

-- Length of a file that has arrived, 0 otherwise.
function Loader.length(id: string): number
	local sound = probes[id] and probes[id].sound
	return if sound then sound.TimeLength else 0
end

return Loader
