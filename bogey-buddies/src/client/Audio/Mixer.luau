--!strict
--[[
	The volume of everything: one SoundGroup for each kind of sound, set by the player's settings, and the music
	stepping back when something else matters more.

		Mixer.group("Sounds")               the SoundGroup to put a sound into
		Mixer.duck("aiming", 0.6, 0.2)      music down to 60 % for the next 0.2 s; call it again to hold it.
		                                    The first word keeps different reasons apart, the strongest one counts.
]]

local SoundService = game:GetService("SoundService")

local Cues = require(script.Parent.Cues)

-- Setting that rules a group, and its level when that setting is at the top. Our files are already balanced:
-- music is made as loud as effects and gets quieter here, ambience is made quiet and gets louder.
local GROUPS: { [Cues.Group]: { setting: string, level: number, duck: number } } = {
	-- duck: how much the group follows the music when it steps back
	Music = { setting = "music", level = 0.85, duck = 1 },
	Ambience = { setting = "ambience", level = 1.5, duck = 0.5 },
	Sounds = { setting = "sounds", level = 1.1, duck = 0 },
	Interface = { setting = "sounds", level = 1, duck = 0 },
}
-- Ears hear in steps of doubling, sliders move evenly.
local CURVE = 1.7
local DOWN, UP = 12, 2.2 -- how fast the music steps back and returns, per second

type Duck = { depth: number, ends: number }

local Mixer = {}

local groups: { [string]: SoundGroup } = {}
local levels: { [string]: number } = {}
local ducks: { [string]: Duck } = {}
local ducked = 1

for name, plan in GROUPS do
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = 0
	group.Parent = SoundService
	groups[name] = group
	levels[name] = plan.level * 0.5
end

local function apply(name: Cues.Group)
	groups[name].Volume = levels[name] * (1 + (ducked - 1) * GROUPS[name].duck)
end

function Mixer.group(name: Cues.Group): SoundGroup
	return groups[name]
end

function Mixer.duck(reason: string, depth: number, seconds: number)
	local duck = ducks[reason]
	if not duck then
		duck = { depth = 1, ends = 0 }
		ducks[reason] = duck
	end
	duck.depth, duck.ends = depth, os.clock() + seconds
end

function Mixer.update(dt: number)
	local time, target = os.clock(), 1
	for _, duck in ducks do
		if duck.ends > time then
			target = math.min(target, duck.depth)
		end
	end
	if ducked ~= target then
		ducked += (target - ducked) * (1 - math.exp(-dt * (if target < ducked then DOWN else UP)))
		if math.abs(ducked - target) < 0.005 then
			ducked = target
		end
		apply("Music")
		apply("Ambience")
	end
end

-- watch: Settings.watch
function Mixer.start(watch: (string, (any) -> ()) -> ())
	for name, plan in GROUPS do
		watch(plan.setting, function(value: any)
			local slider = if type(value) == "number" then math.clamp(value, 0, 1) else 0.5
			levels[name] = plan.level * slider ^ CURVE
			apply(name)
		end)
	end
end

return Mixer
