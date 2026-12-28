--!nonstrict
--[[
	UserService: names of many users with one call. logic/People.luau knows who exists.
	Slow or failing with session.options.friends, see logic/WebCall.luau.
]]

local RESULTS_PER_MINUTE = 250

return function(engine)
	local People = engine.include("services/logic/People.luau")(engine)
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)
	local session = engine.session
	local quotas = {} -- peer -> { minute, results handed out in it }

	local function spend(peer, results)
		local minute = session.now // 60
		local quota = quotas[peer]
		if not quota or quota.minute ~= minute then
			quota = { minute = minute, results = 0 }
			quotas[peer] = quota
		end
		quota.results += results
		if quota.results > RESULTS_PER_MINUTE then
			engine.fail("UserService:GetUserInfosByUserIdsAsync failed: HTTP 429 (Too Many Requests)")
		end
	end

	engine.methods("UserService", {
		-- Unknown ids are left out. The answer is sorted by id and not like the request, because Roblox does not
		-- promise an order either.
		GetUserInfosByUserIdsAsync = function(peer, _, userIds)
			local wanted = {}
			for index, userId in userIds do
				if type(userId) ~= "number" then
					engine.fail(`UserService:GetUserInfosByUserIdsAsync: item {index} is not a number`)
				end
				wanted[userId] = true
			end
			spend(peer, #userIds)
			WebCall.call(peer, "friends", "UserService:GetUserInfosByUserIdsAsync")
			local infos = {}
			for userId in wanted do
				local person = People.find(userId)
				if person then
					table.insert(infos, {
						Id = userId,
						Username = person.name,
						DisplayName = person.displayName,
						HasVerifiedBadge = false,
					})
				end
			end
			table.sort(infos, function(a, b)
				return a.Id < b.Id
			end)
			return infos
		end,

		GetUserFromGlobalUserIdAsync = function(peer, _, userId)
			Guards.server(peer, "UserService:GetUserFromGlobalUserIdAsync")
			WebCall.call(peer, "friends", "UserService:GetUserFromGlobalUserIdAsync")
			return engine.object("User", { Id = userId })
		end,
	})
end
