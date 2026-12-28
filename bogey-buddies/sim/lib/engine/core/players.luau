--!strict
--[[
	Joining and leaving, the Players service and Player objects. Characters are in characters.luau.

	Joining follows the documented order: ReplicatedFirst arrives and its scripts run, then everything else,
	then game.Loaded, then PlayerScripts and the other client scripts, then the character spawns.
]]

return function(engine, Instances, options)
	local Players = {}
	local RAW = "\0raw"
	local fail = engine.fail
	local session = engine.session
	local joinedCount = 0
	local clientOfPlayer = {} -- network id of the Player -> client

	-- ------------------------------------------------------------ joining

	local function newPlayer(peer, client)
		local raw = Instances.create(peer, "Player")
		local settings = client.options
		raw.id = client.playerId
		raw.client = client
		raw.name = settings.name
		raw.view.Name = settings.name
		raw.props.UserId = settings.userId
		raw.props.DisplayName = settings.displayName or settings.name
		raw.props.AccountAge = settings.accountAge or 365
		peer.byId[raw.id] = raw
		return raw
	end

	local function addContainer(player, className, scope)
		local raw = Instances.create(player.peer, className)
		raw.id = `{player.id}.{className}`
		raw.ownScope = scope
		player.peer.byId[raw.id] = raw
		Instances.setParent(raw, player)
	end

	-- On the server, one network delay after addClient().
	local function connect(client)
		local server = session.server
		if client.gone then
			return
		end
		local player = newPlayer(server, client)
		client.serverPlayer = player.instance
		for _, className in { "Backpack", "PlayerGui", "StarterGear" } do
			addContainer(player, className, client)
		end
		client.onServer = true
		Instances.setParent(player, server.services.Players)
		Instances.fire(server.services.Players, "PlayerAdded", player.instance)
	end

	local function addClient(self, settings)
		joinedCount += 1
		settings = table.clone(settings or {})
		settings.name = settings.name or `Player{joinedCount}`
		settings.userId = settings.userId or 1000 + joinedCount
		settings.friends = settings.friends or {}
		settings.viewport = settings.viewport or { 1280, 720 }
		settings.input = settings.input or "MouseAndKeyboard"
		settings.fps = settings.fps or 60
		settings.latency = settings.latency or options.latency
		settings.jitter = settings.jitter or options.jitter
		settings.clockSkew = settings.clockSkew or 0
		settings.loadTime = settings.loadTime or 0.25

		local client = self:newPeer(settings.name, false, settings, function(client)
			client.arrivals = {}
			client.wanted = {}
			client.waitingScripts = {}
			client.loaded = false
			client.playerId = `Player{joinedCount}`
			clientOfPlayer[client.playerId] = client
			local player = newPlayer(client, client)
			client.player = player.instance
			engine.setInternal(client.services.Players.instance, "LocalPlayer", client.player)
			Instances.setParent(player, client.services.Players)
			addContainer(player, "PlayerGui")
			addContainer(player, "Backpack")
			addContainer(player, "PlayerScripts")
		end)
		-- frames of different machines do not start at the same moment
		client.firstFrame = self.now + engine.random() / client.frameRate
		client.nextFrame = client.firstFrame
		client.lastFrame = self.now
		table.insert(self.clients, client)
		engine.network.deliver(client, self.server, "data", connect, client)
		return client
	end

	function Players.receivedAll(client)
		client.loaded = true
		client.defaultLoadingScreen = false
		Instances.fire(client.game[RAW], "Loaded")
		local container = client.byId[`{client.playerId}.PlayerScripts`]
		for _, child in table.clone(client.services.StarterPlayer.children) do
			if child.className == "StarterPlayerScripts" then
				for _, item in table.clone(child.children) do
					local copy = Instances.clone(item)
					if copy then
						Instances.setParent(copy, container)
					end
				end
			end
		end
		engine.scripts.release(client)
		engine.network.deliver(client, session.server, "data", engine.characters.clientLoaded, client)
	end

	-- ------------------------------------------------------------ leaving

	-- On the server: PlayerRemoving handlers still see the player in the game, it is gone right after them.
	function Players.disconnect(client, reason)
		local player = client.serverPlayer
		if not player or client.disconnected then
			return
		end
		client.disconnected = true
		local server = session.server
		Instances.fire(server.services.Players, "PlayerRemoving", player, reason)
		engine.delay(server, 0, function()
			engine.characters.remove(player)
			Instances.destroy(player[RAW])
		end)
	end

	local function leave(client, reason)
		local index = table.find(session.clients, client)
		if not index then
			return
		end
		engine.network.deliver(client, session.server, "data", Players.disconnect, client, reason)
		table.remove(session.clients, index)
		session:dropPeer(client)
	end

	engine.sessionMethods({
		addClient = addClient,
		removeClient = function(_, client)
			leave(client, engine.Enum.PlayerExitReason.Unknown)
		end,
	})

	-- ------------------------------------------------------------ the services

	engine.onEnterGame("Player", function(peer, self)
		self[RAW].client = clientOfPlayer[self[RAW].id]
		if not peer.isServer and self ~= peer.player then
			Instances.fire(peer.services.Players, "PlayerAdded", self)
		end
	end)
	engine.onLeaveGame("Player", function(peer, self)
		if not peer.isServer then
			Instances.fire(
				peer.services.Players,
				"PlayerRemoving",
				self,
				engine.Enum.PlayerExitReason.Unknown
			)
		end
	end)

	local function playersOf(peer)
		local found = {}
		for _, child in peer.services.Players.children do
			if child.className == "Player" then
				table.insert(found, child.instance)
			end
		end
		return found
	end

	engine.methods("Players", {
		GetPlayers = playersOf,
		GetPlayerByUserId = function(peer, _, userId)
			for _, player in playersOf(peer) do
				if player.UserId == userId then
					return player
				end
			end
			return nil
		end,
		GetPlayerFromCharacter = function(peer, _, character)
			for _, player in playersOf(peer) do
				if player.Character == character then
					return player
				end
			end
			return nil
		end,
	})
	engine.getters("Players", {
		NumPlayers = function(peer)
			return #playersOf(peer)
		end,
	})

	engine.methods("Player", {
		Kick = function(peer, self, message)
			local client = self[RAW].client
			if not peer.isServer and self ~= peer.player then
				fail("Cannot kick a non-local Player from a LocalScript")
			end
			client.kickMessage = message or ""
			engine.defer(peer, leave, client, engine.Enum.PlayerExitReason.Unknown)
		end,
		GetNetworkPing = function(_, self)
			local settings = self[RAW].client.options
			return settings.latency * 2
		end,
		DistanceFromCharacter = function(_, self, point)
			local character = self.Character
			local head = if character then character:FindFirstChild("Head") else nil
			return if head then (head.Position - point).Magnitude else 0
		end,
	})

	function engine.clientOf(player)
		return player[RAW].client
	end

	function engine.counterpart(instance, peer)
		local id = instance[RAW].id
		local raw = if id then peer.byId[id] else nil
		return if raw then raw.instance else nil
	end

	return Players
end
