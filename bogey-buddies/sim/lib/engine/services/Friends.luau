--!nonstrict
--[[
	The social members of Player and Players: friends, names, thumbnails, join data, parties.
	logic/People.luau knows who exists. Options per client (session:addClient): friends, displayName,
	partyId, followUserId, locale, and
	joinData = { LaunchData, ReferredByPlayerId, TeleportData, SourceGameId, SourcePlaceId, Members }.

	session.options.friends: latency and fail as in logic/WebCall.luau.
	session:setFriends(userIdA, userIdB, areFriends) changes a friendship and tells both clients;
	client:setParty(partyId) moves a client into a party ("" = none).
]]

local FRIENDS_PAGE = 50
local THUMBNAIL_KIND = { HeadShot = "AvatarHeadShot", AvatarBust = "AvatarBust", AvatarThumbnail = "Avatar" }
-- Enum.LocationType is not in the API; 4 is "in a game on a PC", 2 is "on the website"
local IN_GAME, ON_WEBSITE = 4, 2

return function(engine)
	local People = engine.include("services/logic/People.luau")(engine)
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)
	local newPages = engine.include("services/logic/NewPages.luau")(engine)
	local session = engine.session

	local function optionsOf(player)
		local client = People.clientOf(player)
		return if client then client.options else {}
	end

	local function onlyLocalPlayer(peer, player, api)
		if player ~= peer.player then
			engine.fail(`Player:{api} can only be called on the local player from a client`)
		end
	end

	local function onServer(userId)
		return engine.service(session.server, "Players"):GetPlayerByUserId(userId) ~= nil
	end

	engine.getters("Player", {
		PartyId = function(_, self)
			return optionsOf(self).partyId or ""
		end,
		FollowUserId = function(_, self)
			return optionsOf(self).followUserId or 0
		end,
		LocaleId = function(_, self)
			return optionsOf(self).locale or "en-us"
		end,
	})

	engine.methods("Player", {
		IsFriendsWithAsync = function(peer, self, user)
			WebCall.call(peer, "friends", "Player:IsFriendsWithAsync")
			return People.areFriends(self.UserId, People.idOf(user))
		end,

		GetFriendsOnlineAsync = function(peer, self, maxFriends)
			onlyLocalPlayer(peer, self, "GetFriendsOnlineAsync")
			WebCall.call(peer, "friends", "Player:GetFriendsOnlineAsync")
			local found = {}
			for _, friend in People.friendsOf(self.UserId) do
				if friend.online and #found < maxFriends then
					local inGame = friend.placeId ~= nil
					table.insert(found, {
						VisitorId = friend.userId,
						UserName = friend.name,
						DisplayName = friend.displayName,
						LastOnline = engine.datatypes.DateTime
							.fromUnixTimestamp(engine.unixTime(peer))
							:ToIsoDate(),
						IsOnline = true,
						LastLocation = friend.location or if inGame then "In game" else "Website",
						PlaceId = friend.placeId,
						GameId = friend.jobId,
						LocationType = if inGame then IN_GAME else ON_WEBSITE,
					})
				end
			end
			return found
		end,

		GetFriendsInServerAsync = function(peer, self)
			onlyLocalPlayer(peer, self, "GetFriendsInServerAsync")
			WebCall.call(peer, "friends", "Player:GetFriendsInServerAsync")
			local found = {}
			for _, player in engine.service(peer, "Players"):GetPlayers() do
				if player ~= self and People.areFriends(self.UserId, player.UserId) then
					table.insert(found, player)
				end
			end
			return found
		end,

		GetFriendsInUniverseAsync = function(peer, self)
			onlyLocalPlayer(peer, self, "GetFriendsInUniverseAsync")
			WebCall.call(peer, "friends", "Player:GetFriendsInUniverseAsync")
			local found = {}
			for _, friend in People.friendsOf(self.UserId) do
				if friend.online and friend.jobId then
					table.insert(found, {
						User = engine.object("User", { Id = friend.userId }),
						PlaceId = friend.placeId,
						GameId = friend.jobId,
					})
				end
			end
			return found
		end,

		GetFriendsWhoPlayedAsync = function(peer, self)
			WebCall.call(peer, "friends", "Player:GetFriendsWhoPlayedAsync")
			local found = {}
			for _, friend in People.friendsOf(self.UserId) do
				if friend.hasPlayed then
					table.insert(found, friend.userId)
				end
			end
			return found
		end,

		-- Teleport data is only trustworthy on the server, so a client does not see it here.
		GetJoinData = function(peer, self)
			local data = table.clone(optionsOf(self).joinData or {})
			data.LaunchData = data.LaunchData or ""
			if not peer.isServer then
				data.TeleportData = nil
			end
			return data
		end,

		IsInGroupAsync = function(peer)
			WebCall.call(peer, "friends", "Player:IsInGroupAsync")
			return false
		end,

		IsVerified = function(peer)
			if not peer.isServer then
				engine.fail("Player:IsVerified can only be called from the server")
			end
			return false
		end,
	})

	local function personOf(user, api)
		local person = People.find(People.idOf(user))
		if not person then
			engine.fail(`Players:{api}() failed: Unknown user`)
		end
		return person :: any
	end

	engine.methods("Players", {
		GetFriendsAsync = function(peer, _, user)
			WebCall.call(peer, "friends", "Players:GetFriendsAsync")
			local items = {}
			for _, friend in People.friendsOf(personOf(user, "GetFriendsAsync").userId) do
				table.insert(
					items,
					{ Id = friend.userId, Username = friend.name, DisplayName = friend.displayName }
				)
			end
			return newPages(peer, "FriendPages", items, FRIENDS_PAGE)
		end,

		GetNameFromUserIdAsync = function(peer, _, user)
			WebCall.call(peer, "friends", "Players:GetNameFromUserIdAsync")
			return personOf(user, "GetNameFromUserIdAsync").name
		end,

		GetUserIdFromNameAsync = function(peer, _, name)
			WebCall.call(peer, "friends", "Players:GetUserIdFromNameAsync")
			local person = People.findByName(name)
			if not person then
				engine.fail("Players:GetUserIdFromNameAsync() failed: Unknown user")
			end
			return person.userId
		end,

		GetUserThumbnailAsync = function(peer, _, user, thumbnailType, thumbnailSize)
			WebCall.call(peer, "friends", "Players:GetUserThumbnailAsync")
			local kind = THUMBNAIL_KIND[thumbnailType.Name]
			local pixels = string.match(thumbnailSize.Name, "%d+")
			return `rbxthumb://type={kind}&id={People.idOf(user)}&w={pixels}&h={pixels}`, true
		end,
	})

	-- ------------------------------------------------------------ for tests

	engine.clientMethods({
		setParty = function(client, partyId)
			client.options.partyId = partyId
			for _, peer in { session.server, table.unpack(session.clients) } do
				local player = engine.service(peer, "Players"):GetPlayerByUserId(client.options.userId)
				if player then
					engine.setInternal(player, "PartyId", partyId)
				end
			end
		end,
	})

	engine.sessionMethods({
		setFriends = function(_, userIdA, userIdB, areFriends)
			People.setFriends(userIdA, userIdB, areFriends)
			for _, client in session.clients do
				local own = client.options.userId
				local other = if own == userIdA then userIdB elseif own == userIdB then userIdA else nil
				if other and onServer(other) then
					client.coreGui:friendshipChanged(other, areFriends)
				end
			end
		end,
	})
end
