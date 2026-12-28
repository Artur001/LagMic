--!strict
--[[
	Roblox's default emotes on the player's own avatar; Roblox shows them to everybody else. The animations are taken from
	the avatar's own Animate script, so they fit to its rig (R6 or R15) and no asset ids are needed here. An avatar with
	unusual scripts simply does not have them.
]]

local Emotes = {}

local FADE = 0.2

local playing: AnimationTrack? = nil

-- The first animation called like that, for example "cheer".
local function find(character: Model, name: string): Animation?
	local animate = character:FindFirstChild("Animate")
	local group = if animate then animate:FindFirstChild(name) else nil
	if not group then
		return nil
	end
	return group:FindFirstChildOfClass("Animation")
end

function Emotes.stop()
	local track = playing
	playing = nil
	if track then
		track:Stop(FADE)
		track:Destroy()
	end
end

-- Plays one of the emotes (the first that this avatar has) for so many seconds at the most.
function Emotes.play(character: Model, names: { string }, seconds: number)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = if humanoid then humanoid:FindFirstChildOfClass("Animator") else nil
	if not animator or not character:IsDescendantOf(workspace) then
		return
	end
	for _, name in names do
		local animation = find(character, name)
		if animation then
			Emotes.stop()
			local track = animator:LoadAnimation(animation)
			track.Priority = Enum.AnimationPriority.Action
			track:Play(FADE)
			playing = track
			task.delay(seconds, function()
				if playing == track then
					Emotes.stop()
				end
			end)
			return
		end
	end
end

return Emotes
