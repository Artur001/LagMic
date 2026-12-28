--!strict
--[[
	Cloth patches to collect: one for every course that somebody has played from the first hole to the last, one for a match
	with a friend. The profile keeps them. If the owner made badges for them (Config.BADGES), the same patch also goes to the
	Roblox profile, where friends can see it; those who earned it before there was a badge get it when they come back.
]]

local BadgeService = game:GetService("BadgeService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Content = require(Shared.Content)
local Match = require(script.Parent.Parent.Match)
local Profile = require(Shared.Profile)
local Racers = require(script.Parent.Parent.Racers)

local Patches = {}

local FRIENDS = "friends"
-- Whoever skipped a hole or came too late for it has not seen the whole course.
local MISSED = { Late = true, Cut = true, Skipped = true }

local function sawAll(racer: Racers.Racer, setup: Match.Setup, course: Content.Course): boolean
	for _, id in course.holes do
		local score = racer.holes[table.find(setup.holes, id) or 0]
		if not score or MISSED[score.outcome] or score.strokes == 0 then
			return false
		end
	end
	return true
end

-- What a match was good for, whether somebody has these patches already or not.
function Patches.of(racer: Racers.Racer, setup: Match.Setup, withFriend: boolean): { string }
	local list = {}
	for _, course in Content.courses() do
		if sawAll(racer, setup, course) then
			table.insert(list, course.id)
		end
	end
	if withFriend then
		table.insert(list, FRIENDS)
	end
	return list
end

-- Sews on what is new, and returns it.
function Patches.add(profile: Profile.Profile, list: { string }): { string }
	local new = {}
	for _, id in list do
		if not profile.patches[id] then
			profile.patches[id] = true
			table.insert(new, id)
		end
	end
	return new
end

function Patches.nameOf(id: string): string
	return if id == FRIENDS then "Good company" else Content.course(id).name
end

-- The badges for these patches, one after the other. Giving one twice does no harm. Yields.
function Patches.badges(player: Player, list: { string })
	for _, id in list do
		local badge = Config.BADGES[id]
		if badge and badge > 0 and player.Parent then
			local ok, problem = pcall(BadgeService.AwardBadgeAsync, BadgeService, player.UserId, badge)
			if not ok then
				warn(`The badge "{id}" ({badge}) could not be given: {problem}`)
			end
		end
	end
end

-- For somebody who comes back.
function Patches.catchUp(player: Player, profile: Profile.Profile)
	local list = {}
	for id in profile.patches do
		table.insert(list, id)
	end
	table.sort(list)
	Patches.badges(player, list)
end

return Patches
