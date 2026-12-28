--!strict
--[[
	The player's saved progress as this device knows it: coins, things they own, missions, medals.

		Store.profile              -- nil until the server has sent it, then always the newest one
		Store.changed:connect(f)   -- (profile)
		Store.claimable()          -- finished missions whose coins are still waiting
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Profile = require(ReplicatedStorage.Shared.Profile)
local Signal = require(ReplicatedStorage.Shared.Signal)
local State = require(script.Parent.Parent.Parent.Controllers.State)

local Store = {
	profile = nil :: Profile.Profile?,
	changed = Signal.new(), -- (profile)
}

function Store.claimable(): number
	local count = 0
	local profile = Store.profile
	for _, mission in if profile then profile.missions.list else {} do
		if not mission.claimed and mission.progress >= mission.goal then
			count += 1
		end
	end
	return count
end

State.told:connect(function(name: string, payload: any)
	if name == "Profile" and type(payload) == "table" then
		Store.profile = payload
		Store.changed:fire(payload)
	end
end)

return Store
