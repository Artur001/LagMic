--!strict
--[[
	The DataModel of a peer ("game"), its services, and filling it from a place file.

	A place is { c = "DataModel", k = { nodes } }; a node is
	{ id?, c = class name, n = name, p = { property = value }, a = attributes, t = tags, k = children }.
	Values are plain JSON or { "Type", ... } as in api.json, references to other instances are { "Ref", id }.
]]

return function(engine, Instances, options)
	local DataModel = {}
	local RAW = "\0raw"
	local fail = engine.fail
	local datatypes = engine.datatypes

	local MAX_PLAYERS = 12 -- in a server, when the options do not say otherwise

	-- Services that exist from the start; the rest is created by the first game:GetService().
	local STANDARD = {
		"Workspace",
		"RunService",
		"Players",
		"Lighting",
		"MaterialService",
		"ReplicatedFirst",
		"ReplicatedStorage",
		"ServerScriptService",
		"ServerStorage",
		"StarterGui",
		"StarterPack",
		"StarterPlayer",
		"Teams",
		"SoundService",
		"TextChatService",
		"CollectionService",
	}
	local DEFAULT_NAMES = { RunService = "Run Service" }

	-- Things that exist once per peer have their class name as network id, so all peers agree without exchanging ids.
	local function placeSingleton(peer, raw, parent)
		if raw.class.replicated then
			raw.id = raw.className
			peer.byId[raw.id] = raw
		end
		Instances.setParent(raw, parent)
		if raw.id and peer.isServer then
			raw.scope = engine.replication.EVERYONE
		end
	end

	local function createService(peer, className)
		local raw = Instances.create(peer, className)
		if DEFAULT_NAMES[className] then
			raw.name = DEFAULT_NAMES[className]
			raw.view.Name = raw.name
		end
		peer.services[className] = raw
		placeSingleton(peer, raw, peer.game[RAW])
		raw.parentLocked = true
		return raw
	end

	local function serviceRaw(peer, className)
		return peer.services[className] or createService(peer, className)
	end

	function engine.service(peer, className)
		return serviceRaw(peer, className).instance
	end

	-- The raw record with a network id; services of a client come into being when they are first talked about.
	function engine.byNetworkId(peer, id)
		local raw = peer.byId[id]
		if not raw and type(id) == "string" then
			local class = Instances.classOf(id)
			if class and class.service then
				return serviceRaw(peer, id)
			end
		end
		return raw
	end

	local function addSingleton(peer, className, parent)
		local raw = Instances.create(peer, className)
		placeSingleton(peer, raw, parent)
		return raw
	end

	function DataModel.create(peer)
		local game = Instances.create(peer, "DataModel")
		game.name = "Game"
		game.view.Name = "Game"
		game.inGame = true
		game.parentLocked = true
		peer.game = game.instance
		for _, className in STANDARD do
			createService(peer, className)
		end
		local workspace = peer.services.Workspace
		peer.workspace = workspace.instance
		local terrain = addSingleton(peer, "Terrain", workspace)
		terrain.parentLocked = true
		engine.setInternal(peer.workspace, "Terrain", terrain.instance)
		local starterPlayer = peer.services.StarterPlayer
		addSingleton(peer, "StarterPlayerScripts", starterPlayer)
		addSingleton(peer, "StarterCharacterScripts", starterPlayer)

		local function set(name, value)
			engine.setInternal(peer.game, name, value)
		end
		set("PlaceId", options.placeId or 0)
		set("GameId", options.gameId or 0)
		set("PlaceVersion", options.placeVersion or 1)
		set("JobId", options.jobId or "")
		set("CreatorId", options.creatorId or 0)
		set("Workspace", peer.workspace)
		set("RunService", peer.services.RunService.instance)
		engine.setInternal(peer.services.Players.instance, "MaxPlayers", options.maxPlayers or MAX_PLAYERS)
		if peer.isServer then -- clients are not told
			set("PrivateServerId", options.privateServerId or "")
			set("PrivateServerOwnerId", options.privateServerOwnerId or 0)
		end
	end
	engine.createDataModel = DataModel.create

	-- ------------------------------------------------------------ methods of game

	local function findService(peer, className)
		local class = Instances.classOf(className)
		if not class or not class.service then
			return nil
		end
		return serviceRaw(peer, className).instance
	end

	engine.methods("ServiceProvider", {
		GetService = function(peer, _, className)
			return findService(peer, className) or fail(`'{className}' is not a valid Service name`)
		end,
		FindService = function(peer, _, className)
			local raw = peer.services[className]
			return if raw then raw.instance else nil
		end,
	})

	engine.methods("DataModel", {
		IsLoaded = function(peer)
			return peer.isServer or peer.loaded == true
		end,
		BindToClose = function(peer, _, callback)
			if not peer.isServer then
				fail("DataModel:BindToClose can only be called on the server")
			end
			peer.closeCallbacks = peer.closeCallbacks or {}
			table.insert(peer.closeCallbacks, callback)
		end,
	})

	-- ------------------------------------------------------------ loading a place

	local function decode(value, typeCode)
		if type(value) == "table" and value[1] == "Content" and value[2] == "" then
			return datatypes.Content.none
		end
		return datatypes.decode(value, typeCode)
	end

	local function fill(raw, node, references)
		local written = {}
		for name, value in node.p or {} do
			local member = raw.class.members[name]
			if not member or member.kind ~= "property" then
				error(`rosim: {raw.className} has no property {name} (in the place file)`, 0)
			end
			if type(value) == "table" and value[1] == "Ref" then
				table.insert(references, { raw = raw, name = name, id = value[2] })
				continue
			end
			local converted, ok = member.convert(decode(value, member.type))
			if not ok then
				error(`rosim: bad value for {raw.className}.{name} in the place file`, 0)
			end
			if member.write then
				written[member] = converted
			else
				raw.props[name] = converted
			end
		end
		for member, value in written do
			member.write(raw, value) -- may depend on the properties above
		end
		if node.a and next(node.a) then
			raw.attributes = {}
			for name, value in node.a do
				raw.attributes[name] = decode(value)
			end
		end
		if node.t and node.t[1] then
			raw.tags = table.clone(node.t)
		end
	end

	-- Uses the instance that is there already for things that exist once (Terrain, StarterPlayerScripts).
	local function instanceFor(peer, node, parent)
		if parent.className == "DataModel" then
			return serviceRaw(peer, node.c), true
		end
		local existing = peer.byId[node.c]
		if existing and existing.parent == parent then
			return existing, true
		end
		return Instances.create(peer, node.c), false
	end

	local function build(peer, node, parent, references, byPlaceId)
		if not Instances.classOf(node.c) then
			error(`rosim: unknown class {node.c} in the place file`, 0)
		end
		local raw, existed = instanceFor(peer, node, parent)
		if node.id then
			byPlaceId[node.id] = raw
		end
		if node.n and not existed then
			raw.name = node.n
			raw.view.Name = node.n
		end
		fill(raw, node, references)
		Instances.applySetters(raw)
		for _, child in node.k or {} do
			build(peer, child, raw, references, byPlaceId)
		end
		if not existed then
			Instances.setParent(raw, parent)
		end
	end

	-- Fills the server. An empty place gets what a new one in Studio would have as well: a camera.
	function DataModel.load(peer, place)
		local references, byPlaceId = {}, {}
		local game = peer.game[RAW]
		for _, node in place.k or {} do
			build(peer, node, game, references, byPlaceId)
		end
		for _, reference in references do
			local target = byPlaceId[reference.id]
			if target then
				engine.setInternal(reference.raw.instance, reference.name, target.instance)
			end
		end
		if not peer.workspace.CurrentCamera then
			engine.camera.create(peer)
		end
	end

	return DataModel
end
