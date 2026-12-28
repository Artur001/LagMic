--!strict
--[[
	Pays coins into a profile and finds out what follows from it: new levels, their gifts, things that are unlocked.
	Works on plain profiles, so it can be run again on another copy of one (see Services/Data).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Catalog = require(Shared.Catalog)
local Profile = require(Shared.Profile)
local Rules = require(Shared.Rules)

export type Reason = { text: string, coins: number }

-- The payload of the message "Reward".
export type Reward = {
	coins: number, -- all together
	reasons: { Reason },
	level: number?, -- reached just now
	match: boolean?, -- for a whole match: the podium shows it, also when it overtakes the change of the phase
	medal: string?, -- of the round that just ended
	patches: { string }?, -- new ones: ids of courses, or "friends"
	unlocked: { string }?, -- catalog keys that can be worn from now on
}

local Purse = {}

-- Everything with something to do for it.
local earnable: { Catalog.Entry } = {}
for _, kind in Catalog.KINDS do
	for _, entry in Catalog.list(kind) do
		if entry.unlock then
			table.insert(earnable, entry)
		end
	end
end

function Purse.levelGift(level: number): number
	return math.min(10 + 10 * level, 200)
end

local function reachedNow(profile: Profile.Profile): { [string]: boolean }
	local reached = {}
	for _, entry in earnable do
		reached[entry.key] = Catalog.owned(entry, profile)
	end
	return reached
end

--[[
	`work` changes the profile (records, medals) and returns what to pay for. Coins count as experience, gifts for a new
	level do not, or one gift would lead to the next.
]]
function Purse.pay(profile: Profile.Profile, work: (Profile.Profile) -> { Reason }): Reward
	local before = reachedNow(profile)
	local level = Rules.level(profile.xp)
	local reasons, coins = work(profile), 0
	for _, reason in reasons do
		coins += reason.coins
	end
	profile.coins += coins
	profile.xp += coins

	local reward: Reward = { coins = coins, reasons = reasons }
	local newLevel = Rules.level(profile.xp)
	if newLevel > level then
		local gift = 0
		for reached = level + 1, newLevel do
			gift += Purse.levelGift(reached)
		end
		profile.coins += gift
		reward.coins += gift
		reward.level = newLevel
		table.insert(reasons, { text = `Gift for level {newLevel}`, coins = gift })
	end

	local unlocked = {}
	for key, reached in reachedNow(profile) do
		if reached and not before[key] then
			table.insert(unlocked, key)
		end
	end
	if #unlocked > 0 then
		table.sort(unlocked)
		reward.unlocked = unlocked
	end
	return reward
end

return Purse
