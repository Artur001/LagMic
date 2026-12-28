--!nonstrict
--[[
	Who exists on this simulated Roblox and who is friends with whom. One directory per session.

	Known users are all clients that ever joined, the friends they list, and
	session.options.people = { [500] = { name = "Ola", displayName = "Ola", friends = { 101 },
	online = true, placeId = 0, jobId = "", location = "Bogey Buddies", hasPlayed = true } }.
	One side naming the other is enough for a friendship. session:setFriends(a, b, true) changes it.
]]

export type Person = {
	userId: number,
	name: string,
	displayName: string,
	online: boolean,
	placeId: number?,
	jobId: string?,
	location: string?,
	hasPlayed: boolean, -- this game, now or earlier
}

return function(engine)
	local session = engine.session
	if session.people then
		return session.people
	end

	local People = {}
	session.people = People

	local joined = {} -- user id -> the last client of this user, also after it left
	local decided = {} -- friendships changed while the session runs

	engine.onPeer(function(peer)
		if not peer.isServer then
			joined[peer.options.userId] = peer
		end
	end)

	-- The client behind a Player object of any peer, also when that player has just left.
	function People.clientOf(player)
		return engine.clientOf(player) or joined[player.UserId]
	end

	-- { name, displayName, friends, ... }
	local function profileOf(userId: number)
		local client = joined[userId]
		return if client then client.options else (session.options.people or {})[userId]
	end

	local function lists(userId: number, other: number): boolean
		local profile = profileOf(userId)
		return profile ~= nil and table.find(profile.friends or {}, other) ~= nil
	end

	local function knownIds(): { number }
		local found = {}
		local function add(userId, profile)
			found[userId] = true
			for _, friendId in profile.friends or {} do
				found[friendId] = true
			end
		end
		for userId, client in joined do
			add(userId, client.options)
		end
		for userId, profile in session.options.people or {} do
			add(userId, profile)
		end
		local ids = {}
		for userId in found do
			table.insert(ids, userId)
		end
		table.sort(ids)
		return ids
	end

	local function pair(a: number, b: number): string
		return `{math.min(a, b)}:{math.max(a, b)}`
	end

	function People.areFriends(a: number, b: number): boolean
		local decision = decided[pair(a, b)]
		if decision ~= nil then
			return decision
		end
		return lists(a, b) or lists(b, a)
	end

	function People.setFriends(a: number, b: number, areFriends: boolean)
		decided[pair(a, b)] = areFriends
	end

	function People.find(userId: number): Person?
		if not table.find(knownIds(), userId) then
			return nil
		end
		local profile = profileOf(userId) or {}
		local client = joined[userId]
		local isHere = table.find(session.clients, client) ~= nil
		local name = profile.name or `User{userId}`
		return {
			userId = userId,
			name = name,
			displayName = profile.displayName or name,
			online = isHere or profile.online == true,
			placeId = if isHere then session.options.placeId else profile.placeId,
			jobId = if isHere then session.server.game.JobId else profile.jobId,
			location = profile.location,
			hasPlayed = client ~= nil or profile.hasPlayed == true,
		}
	end

	function People.findByName(name: string): Person?
		for _, userId in knownIds() do
			local person = People.find(userId) :: Person
			if string.lower(person.name) == string.lower(name) then
				return person
			end
		end
		return nil
	end

	function People.friendsOf(userId: number): { Person }
		local found = {}
		for _, other in knownIds() do
			if other ~= userId and People.areFriends(userId, other) then
				table.insert(found, People.find(other) :: Person)
			end
		end
		return found
	end

	-- User arguments accept a User value or its number.
	function People.idOf(user: any): number
		return if type(user) == "number" then user else user.Id
	end

	return People
end
