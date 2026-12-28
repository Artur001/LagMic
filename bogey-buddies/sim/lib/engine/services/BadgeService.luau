--!nonstrict
--[[
	BadgeService. Badges are kept in the simulated cloud, so a second session sees what was awarded.

	session.options.badges: latency and fail as in logic/WebCall.luau, and
		known  { [badgeId] = { Name = "...", IsEnabled = true } }: the badges of this game. Without this
		       table every positive id counts as an enabled badge.
]]

local CHECK_LIMIT, LIST_LIMIT = 10, 100

return function(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)
	local People = engine.include("services/logic/People.luau")(engine)
	local Shared = engine.include("services/logic/SharedCloud.luau")
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)

	-- user id -> badge id -> unix time of the award
	local function badgesOf(userId)
		Shared.badges = Shared.badges or {}
		Shared.badges[userId] = Shared.badges[userId] or {}
		return Shared.badges[userId]
	end

	local function infoOf(badgeId)
		local known = WebCall.options("badges").known
		if known then
			return known[badgeId]
		end
		return if badgeId > 0 then {} else nil
	end

	local function checkedUser(peer, user, api)
		local userId = People.idOf(user)
		if not peer.isServer and userId ~= peer.options.userId then
			engine.fail(`BadgeService:{api} can only be called for the local player from a client`)
		end
		return userId
	end

	local function awardedCount(badgeId)
		local count = 0
		for _, badges in Shared.badges or {} do
			if badges[badgeId] then
				count += 1
			end
		end
		return count
	end

	engine.methods("BadgeService", {
		-- True only when the player did not have the badge yet.
		AwardBadgeAsync = function(peer, _, user, badgeId)
			Guards.server(peer, "BadgeService:AwardBadgeAsync")
			WebCall.call(peer, "badges", "BadgeService:AwardBadgeAsync")
			local userId = People.idOf(user)
			local info = infoOf(badgeId)
			if not info then
				engine.fail("BadgeService:AwardBadgeAsync() failed: the badge does not exist")
			elseif info.IsEnabled == false then
				engine.warn(peer, `Badge {badgeId} is not enabled and cannot be awarded`)
				return false
			elseif not engine.service(peer, "Players"):GetPlayerByUserId(userId) then
				engine.warn(peer, `Badge {badgeId} not awarded: user {userId} is not in this server`)
				return false
			end
			local badges = badgesOf(userId)
			if badges[badgeId] then
				return false
			end
			badges[badgeId] = engine.unixTime(peer)
			return true
		end,

		UserHasBadgeAsync = function(peer, _, user, badgeId)
			local userId = checkedUser(peer, user, "UserHasBadgeAsync")
			WebCall.call(peer, "badges", "BadgeService:UserHasBadgeAsync")
			return badgesOf(userId)[badgeId] ~= nil
		end,

		CheckUserBadgesAsync = function(peer, _, user, badgeIds)
			local userId = checkedUser(peer, user, "CheckUserBadgesAsync")
			if #badgeIds > CHECK_LIMIT then
				engine.fail(`BadgeService:CheckUserBadgesAsync takes at most {CHECK_LIMIT} badges`)
			end
			WebCall.call(peer, "badges", "BadgeService:CheckUserBadgesAsync")
			local owned = {}
			for _, badgeId in badgeIds do
				if badgesOf(userId)[badgeId] then
					table.insert(owned, badgeId)
				end
			end
			return owned
		end,

		GetUserBadgesAsync = function(peer, _, user, badgeIds)
			local userId = checkedUser(peer, user, "GetUserBadgesAsync")
			if #badgeIds > LIST_LIMIT then
				engine.fail(`BadgeService:GetUserBadgesAsync takes at most {LIST_LIMIT} badges`)
			end
			WebCall.call(peer, "badges", "BadgeService:GetUserBadgesAsync")
			local owned = {}
			for _, badgeId in badgeIds do
				local awarded = badgesOf(userId)[badgeId]
				if awarded then
					table.insert(owned, {
						BadgeId = badgeId,
						AwardedDate = engine.datatypes.DateTime.fromUnixTimestamp(awarded),
					})
				end
			end
			return owned
		end,

		GetBadgeInfoAsync = function(peer, _, badgeId)
			WebCall.call(peer, "badges", "BadgeService:GetBadgeInfoAsync")
			local info = infoOf(badgeId)
			if not info then
				engine.fail("BadgeService:GetBadgeInfoAsync() failed: the badge does not exist")
			end
			local count = awardedCount(badgeId)
			return {
				Name = info.Name or `Badge {badgeId}`,
				Description = info.Description or "",
				IconImageId = info.IconImageId or 0,
				IsEnabled = info.IsEnabled ~= false,
				AwardCount = count,
				PastDayAwardCount = count,
				Rarity = 0,
			}
		end,
	})
end
