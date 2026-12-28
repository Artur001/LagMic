--!nonstrict
--[[
	PolicyService. session.options.policy: latency and fail as in logic/WebCall.luau, and
	info = { AreAdsAllowed = false }: replaces single fields of the answer. A client's own
	options.policy = { ... } wins over that, so one test can mix players from different regions.
]]

local DEFAULTS = {
	AreAdsAllowed = true,
	ArePaidRandomItemsRestricted = false,
	IsContentSharingAllowed = true,
	IsEligibleToPurchaseCommerceProduct = false,
	IsEligibleToPurchaseSubscription = true,
	IsEndlessContentAutoplayAllowed = true,
	IsEndlessContentLoadAllowed = true,
	IsPaidItemTradingAllowed = true,
	IsPhotoToAvatarAllowed = true,
	IsSubjectToChinaPolicies = false,
}

return function(engine)
	local People = engine.include("services/logic/People.luau")(engine)
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)

	engine.methods("PolicyService", {
		GetPolicyInfoForPlayerAsync = function(peer, _, player)
			if not engine.isA(player, "Player") then
				engine.fail("Instance was not a player")
			elseif not peer.isServer and player ~= peer.player then
				engine.fail("This method cannot be called on the client for a non-local player")
			end
			WebCall.call(peer, "policy", "PolicyService:GetPolicyInfoForPlayerAsync")
			local info = table.clone(DEFAULTS) :: any
			info.AllowedExternalLinkReferences = {}
			local client = People.clientOf(player)
			for _, changes in { WebCall.options("policy").info or {}, client and client.options.policy or {} } do
				for field, value in changes do
					info[field] = value
				end
			end
			return info
		end,

		CanViewBrandProjectAsync = function(peer)
			WebCall.call(peer, "policy", "PolicyService:CanViewBrandProjectAsync")
			return false
		end,
	})
end
