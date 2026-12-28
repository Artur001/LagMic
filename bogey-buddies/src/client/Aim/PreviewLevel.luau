--!strict
--[[
	How much the aim preview helps on this hole: "big", "some" or "none".

	The setting may be changed at any time. It counts from the next hole on, so that nobody looks at the whole line first and
	then plays "without help"; as long as the ball still lies on the tee it counts at once.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent.Parent.Controllers
local Holes = require(Controllers.Holes)
local Settings = require(Controllers.Settings)
local Signal = require(ReplicatedStorage.Shared.Signal)
local State = require(Controllers.State)

export type Level = "big" | "some" | "none"

local PreviewLevel = {
	current = "some" :: Level,
	changed = Signal.new(), -- (level)
}

local function take()
	local wanted = Settings.get("help")
	if wanted ~= PreviewLevel.current then
		PreviewLevel.current = wanted
		PreviewLevel.changed:fire(wanted)
	end
end

-- Whether a change of the setting would wait for the next hole.
function PreviewLevel.waits(): boolean
	return State.get("Phase") == "Play"
		and State.mine("Status") == "Playing"
		and (State.mine("Strokes") or 0) > 0
end

function PreviewLevel.start()
	Settings.watch("help", function()
		if not PreviewLevel.waits() then
			take()
		end
	end)
	Holes.opened:connect(take)
end

return PreviewLevel
