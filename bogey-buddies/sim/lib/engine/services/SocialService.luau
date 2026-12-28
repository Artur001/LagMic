--!nonstrict
--[[
	SocialService: invite prompts, share links and parties. Prompts are recorded and close by themselves.

	session.options.social: latency and fail as in logic/WebCall.luau, and
		canInvite      false: CanSendGameInviteAsync answers false
		promptSeconds  how long a prompt stays open (default 1)
	Logs: session.invites { time, peer, player, message, launchData, inviteUser }, session.shareLinks.
]]

local LAUNCH_DATA_LIMIT = 200
local DEFAULT_PROMPT_SECONDS = 1

return function(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)
	local session = engine.session
	session.invites = {}
	session.shareLinks = {}
	session.feedbackPrompts = {}

	local function whenClosed(peer, callback)
		engine.delay(peer, WebCall.options("social").promptSeconds or DEFAULT_PROMPT_SECONDS, callback)
	end

	local function partyMembers(peer, partyId)
		local members = {}
		for _, player in engine.service(peer, "Players"):GetPlayers() do
			if partyId ~= "" and player.PartyId == partyId then
				table.insert(members, player)
			end
		end
		return members
	end

	engine.setters("ExperienceInviteOptions", {
		LaunchData = function(_, _, value)
			if #value > LAUNCH_DATA_LIMIT then
				engine.fail(
					`ExperienceInviteOptions.LaunchData is longer than {LAUNCH_DATA_LIMIT} characters`
				)
			end
		end,
	})

	engine.methods("SocialService", {
		CanSendGameInviteAsync = function(peer, _, player)
			Guards.localPlayer(peer, player, "SocialService:CanSendGameInviteAsync")
			WebCall.call(peer, "social", "SocialService:CanSendGameInviteAsync")
			return WebCall.options("social").canInvite ~= false
		end,

		PromptGameInvite = function(peer, self, player, options)
			Guards.localPlayer(peer, player, "SocialService:PromptGameInvite")
			if options ~= nil and not engine.isA(options, "ExperienceInviteOptions") then
				engine.fail("SocialService:PromptGameInvite needs an ExperienceInviteOptions object")
			end
			table.insert(session.invites, {
				time = session.now,
				peer = peer,
				player = player,
				message = if options then options.PromptMessage else "",
				launchData = if options then options.LaunchData else "",
				inviteUser = if options then options.InviteUser else nil,
			})
			whenClosed(peer, function()
				-- Roblox stopped telling who was invited, the list is always empty
				engine.fire(self, "GameInvitePromptClosed", player, {})
			end)
		end,

		PromptLinkSharingAsync = function(peer, self, player, options)
			Guards.server(peer, "SocialService:PromptLinkSharingAsync")
			Guards.player(player, "SocialService:PromptLinkSharingAsync")
			WebCall.call(peer, "social", "SocialService:PromptLinkSharingAsync")
			local launchData = (options or {}).LaunchData or ""
			if #launchData > LAUNCH_DATA_LIMIT then
				return engine.Enum.PromptLinkSharingResult.InvalidLaunchData
			elseif not player.Parent then
				return engine.Enum.PromptLinkSharingResult.PlayerLeft
			end
			table.insert(session.shareLinks, {
				time = session.now,
				player = player,
				launchData = launchData,
				options = options,
			})
			whenClosed(peer, function()
				engine.fire(self, "ShareSheetClosed", player)
			end)
			return engine.Enum.PromptLinkSharingResult.Success
		end,

		GetPlayersByPartyId = function(peer, _, partyId)
			return partyMembers(peer, partyId)
		end,

		GetPartyAsync = function(peer, _, partyId)
			Guards.server(peer, "SocialService:GetPartyAsync")
			WebCall.call(peer, "social", "SocialService:GetPartyAsync")
			local found = {}
			for _, player in partyMembers(peer, partyId) do
				table.insert(found, {
					UserId = player.UserId,
					PlaceId = peer.game.PlaceId,
					JobId = peer.game.JobId,
					PrivateServerId = peer.game.PrivateServerId,
					ReservedServerAccessCode = "",
				})
			end
			-- party members that play on another server, from session.options.people
			local players = engine.service(peer, "Players")
			for userId, profile in session.options.people or {} do
				if partyId ~= "" and profile.partyId == partyId and not players:GetPlayerByUserId(userId) then
					table.insert(found, {
						UserId = userId,
						PlaceId = profile.placeId or peer.game.PlaceId,
						JobId = profile.jobId or "",
						PrivateServerId = "",
						ReservedServerAccessCode = "",
					})
				end
			end
			return found
		end,

		PromptFeedbackSubmissionAsync = function(peer, _, options)
			Guards.client(peer, "SocialService:PromptFeedbackSubmissionAsync")
			table.insert(session.feedbackPrompts, { time = session.now, peer = peer, options = options })
			engine.yieldFor(peer, WebCall.options("social").promptSeconds or DEFAULT_PROMPT_SECONDS)
		end,

		GetUpcomingExperienceEventsAsync = function(peer)
			WebCall.call(peer, "social", "SocialService:GetUpcomingExperienceEventsAsync")
			return {}
		end,

		GetExperienceEventAsync = function(peer)
			WebCall.call(peer, "social", "SocialService:GetExperienceEventAsync")
			return nil
		end,

		GetEventRsvpStatusAsync = function(peer)
			WebCall.call(peer, "social", "SocialService:GetEventRsvpStatusAsync")
			return engine.Enum.RsvpStatus.None
		end,
		PromptRsvpToEventAsync = function(peer)
			Guards.client(peer, "SocialService:PromptRsvpToEventAsync")
			WebCall.call(peer, "social", "SocialService:PromptRsvpToEventAsync")
			return engine.Enum.RsvpStatus.None
		end,
		PromptRateExperienceAsync = function(peer)
			Guards.client(peer, "SocialService:PromptRateExperienceAsync")
			WebCall.call(peer, "social", "SocialService:PromptRateExperienceAsync")
			return engine.Enum.ExperienceRatingResult.Dismissed
		end,

		CanSendCallInviteAsync = function()
			return false
		end,
		HideSelfView = function() end,
		ShowSelfView = function() end,
	})
end
