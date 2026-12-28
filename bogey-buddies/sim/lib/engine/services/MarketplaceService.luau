--!nonstrict
--[[
	MarketplaceService without a shop: nobody owns anything and every purchase prompt is cancelled.
	Prompts are recorded in session.purchases { time, peer, player, kind, id }.

	session.options.marketplace: latency and fail as in logic/WebCall.luau, and
		promptSeconds  how long a prompt stays open (default 1)
]]

local DEFAULT_PROMPT_SECONDS = 1

return function(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)
	local newPages = engine.include("services/logic/NewPages.luau")(engine)
	local session = engine.session
	session.purchases = {}

	-- Shows a prompt that the player cancels. answer: arguments of the event that tells about it.
	local function prompt(kind, event, answer)
		return function(peer, self, player, id)
			Guards.player(player, `MarketplaceService:Prompt{kind}`)
			if not peer.isServer and player ~= peer.player then
				engine.fail(`MarketplaceService:Prompt{kind} can only be called for the local player`)
			end
			table.insert(
				session.purchases,
				{ time = session.now, peer = peer, player = player, kind = kind, id = id }
			)
			engine.delay(
				peer,
				WebCall.options("marketplace").promptSeconds or DEFAULT_PROMPT_SECONDS,
				function()
					engine.fire(self, event, answer(player, id))
				end
			)
		end
	end

	local function playerFirst(player, id)
		return player, id, false
	end

	local function answersNo(api)
		return function(peer)
			WebCall.call(peer, "marketplace", `MarketplaceService:{api}`)
			return false
		end
	end

	local function unknownItem(api)
		return function(peer)
			WebCall.call(peer, "marketplace", `MarketplaceService:{api}`)
			engine.fail(`MarketplaceService:{api}() failed because HTTP 400 (Bad Request)`)
		end
	end

	engine.methods("MarketplaceService", {
		UserOwnsGamePassAsync = answersNo("UserOwnsGamePassAsync"),
		PlayerOwnsAssetAsync = answersNo("PlayerOwnsAssetAsync"),
		PlayerOwnsBundleAsync = answersNo("PlayerOwnsBundleAsync"),
		GetProductInfoAsync = unknownItem("GetProductInfoAsync"),
		GetSubscriptionProductInfoAsync = unknownItem("GetSubscriptionProductInfoAsync"),
		GetUserSubscriptionStatusAsync = function(peer)
			WebCall.call(peer, "marketplace", "MarketplaceService:GetUserSubscriptionStatusAsync")
			return { IsSubscribed = false, IsRenewing = false }
		end,
		GetDeveloperProductsAsync = function(peer)
			WebCall.call(peer, "marketplace", "MarketplaceService:GetDeveloperProductsAsync")
			return newPages(peer, "StandardPages", {}, 100)
		end,

		PromptGamePassPurchase = prompt("GamePassPurchase", "PromptGamePassPurchaseFinished", playerFirst),
		PromptPurchase = prompt("Purchase", "PromptPurchaseFinished", playerFirst),
		PromptBundlePurchase = prompt("BundlePurchase", "PromptBundlePurchaseFinished", playerFirst),
		PromptSubscriptionPurchase = prompt(
			"SubscriptionPurchase",
			"PromptSubscriptionPurchaseFinished",
			playerFirst
		),
		PromptProductPurchase = prompt(
			"ProductPurchase",
			"PromptProductPurchaseFinished",
			function(player, id)
				return player.UserId, id, false
			end
		),
	})
end
