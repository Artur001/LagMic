--!nonstrict
--[[
	TeleportService. A teleport is recorded in session.teleports and then the players leave this
	server, as in the real game. To follow them, launch a second session and pass on the record:

		local trip = session.teleports[1]
		local other = Engine.launch({ place = ..., placeId = trip.placeId, privateServerId = trip.privateServerId })
		other:addClient({ name = "Ana", userId = 101, joinData = trip.joinData })

	session.options.teleport: latency and fail as in logic/WebCall.luau, and
		initFailed  name of an Enum.TeleportResult ("GameFull"): the call succeeds, then the teleport
		            fails, TeleportInitFailed and Player.OnTeleport tell the server and the player's client.
		            Or a function(trip) that returns such a name or nil. The record keeps it as `failed`.
		leaveAfter  seconds until the players are gone (default 2)
	In Studio VIP servers and GetPlayerPlaceInstanceAsync fail, like the docs say.
]]

local MAX_PLAYERS = 50
local DEFAULT_LEAVE_AFTER = 2
local ARRIVAL_SECONDS = 0.5 -- after joining; by then the scripts in ReplicatedFirst have run
local ROUTES = {
	"ReservedServerId",
	"VipServerId",
	"ReservedServerAccessCode",
	"ShouldReserveServer",
	"ServerInstanceId",
}

return function(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)
	local People = engine.include("services/logic/People.luau")(engine)
	local StoredValue = engine.include("services/logic/StoredValue.luau")
	local Shared = engine.include("services/logic/SharedCloud.luau")
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)
	local session = engine.session
	session.teleports = {}

	local function newId(prefix)
		return `{prefix}-{string.format("%08x", math.floor(engine.random() * 0xFFFFFFFF))}`
	end

	-- Access codes work on every server of the game, so they are kept in the cloud: code -> server id.
	local function reservedServers()
		Shared.reservedServers = Shared.reservedServers or {}
		return Shared.reservedServers
	end

	local function reserveServer()
		local code, serverId = newId("access"), newId("reserved")
		reservedServers()[code] = serverId
		return code, serverId
	end

	-- The server the options point at: which option was used and its value.
	local function routeOf(options)
		local used, target
		for _, name in ROUTES do
			local value = options[name]
			-- the engine keeps ReservedServerAccessCode, the old name, in ReservedServerId
			if value and value ~= "" and value ~= target then
				if used then
					engine.fail(`TeleportService:TeleportAsync: Incompatible Parameters: {used} and {name}`)
				end
				used, target = name, value
			end
		end
		if options.ForcePublicServer and used then
			engine.fail(
				`TeleportService:TeleportAsync: Incompatible Parameters: ForcePublicServer and {used}`
			)
		end
		return used, target
	end

	-- Returns the PrivateServerId of that server ("" = a public one) and its access code.
	local function privateServerFor(route, target)
		if route == "ShouldReserveServer" then
			local code, serverId = reserveServer()
			return serverId, code
		elseif route == "ReservedServerId" or route == "ReservedServerAccessCode" then
			local serverId = reservedServers()[target]
			return serverId or target, if serverId then target else ""
		end
		return if route == "VipServerId" then target else "", ""
	end

	local function checkPlayers(players)
		if #players == 0 then
			engine.fail("TeleportService:TeleportAsync: Players empty")
		elseif #players > MAX_PLAYERS then
			engine.fail(`TeleportService:TeleportAsync: more than {MAX_PLAYERS} players`)
		end
		for _, player in players do
			if not engine.isA(player, "Player") then
				engine.fail("TeleportService:TeleportAsync: List of players instances is incorrect")
			end
		end
	end

	-- ------------------------------------------------------------ the trip

	-- The player as the server and as the own client see it: both are told about a teleport.
	local function bothSides(player)
		local sides = {}
		local onServer = engine.service(session.server, "Players"):GetPlayerByUserId(player.UserId)
		if onServer then
			table.insert(sides, { peer = session.server, player = onServer })
		end
		local client = People.clientOf(player)
		if client then
			table.insert(sides, { peer = client, player = client.player })
		end
		return sides
	end

	local function announce(trip, stateName)
		local state = engine.Enum.TeleportState[stateName]
		for _, player in trip.players do
			for _, side in bothSides(player) do
				engine.fire(side.player, "OnTeleport", state, trip.placeId, "")
			end
		end
	end

	local function initFailed(trip, options, resultName)
		local result = engine.Enum.TeleportResult[resultName]
		for _, player in trip.players do
			for _, side in bothSides(player) do
				engine.fire(
					engine.service(side.peer, "TeleportService"),
					"TeleportInitFailed",
					side.player,
					result,
					`Teleport failed: {resultName}`,
					trip.placeId,
					if side.peer.isServer then options else nil
				)
			end
		end
		announce(trip, "Failed")
	end

	local function depart(trip)
		for _, player in trip.players do
			local client = People.clientOf(player)
			if client then
				session:removeClient(client)
			end
		end
	end

	-- destination: { placeId, route, target, privateServerId } as in session.teleports
	local function sendAway(peer, players, destination, teleportData, options)
		local trip = table.clone(destination)
		trip.time = session.now
		trip.players = table.clone(players)
		trip.userIds = {}
		for index, player in players do
			trip.userIds[index] = player.UserId
		end
		trip.joinData = {
			SourcePlaceId = peer.game.PlaceId,
			SourceGameId = peer.game.GameId,
			TeleportData = teleportData,
			Members = if #players > 1 then trip.userIds else nil,
		}
		table.insert(session.teleports, trip)
		announce(trip, "RequestedFromServer")

		local settings = WebCall.options("teleport")
		engine.delay(session.server, settings.leaveAfter or DEFAULT_LEAVE_AFTER, function()
			local problem = settings.initFailed
			if type(problem) == "function" then
				problem = problem(trip)
			end
			if problem then
				trip.failed = problem
				initFailed(trip, options, problem)
			else
				announce(trip, "InProgress")
				depart(trip)
			end
		end)
	end

	engine.methods("TeleportService", {
		TeleportAsync = function(peer, _, placeId, players, options)
			Guards.server(peer, "TeleportService:TeleportAsync")
			if placeId < 0 then
				engine.fail("TeleportService:TeleportAsync: Invalid placeId")
			end
			checkPlayers(players)
			if options ~= nil and not engine.isA(options, "TeleportOptions") then
				engine.fail("TeleportService:TeleportAsync: TeleportOptions not of correct type")
			end
			local route, target
			if options then
				route, target = routeOf(options)
			end
			if route == "VipServerId" and Guards.isStudio() then
				engine.fail("TeleportService:TeleportAsync: VIP servers are not available in Studio")
			end
			WebCall.call(peer, "teleport", "TeleportService:TeleportAsync")

			local privateServerId, accessCode = privateServerFor(route, target)
			local destination = {
				placeId = placeId,
				route = route,
				target = target,
				privateServerId = privateServerId,
			}
			local teleportData = if options then options:GetTeleportData() else nil
			sendAway(peer, players, destination, teleportData, options)
			if not options then
				return nil
			end
			local result = engine.new(peer, "TeleportAsyncResult")
			if not Guards.isStudio() then
				engine.setInternal(result, "PrivateServerId", privateServerId)
				engine.setInternal(result, "ReservedServerAccessCode", accessCode)
			end
			return result
		end,

		-- The old call. It does not wait and reports problems only through TeleportInitFailed.
		Teleport = function(peer, _, placeId, player, teleportData)
			player = player or peer.player
			Guards.player(player, "TeleportService:Teleport")
			if not peer.isServer and player ~= peer.player then
				engine.fail("TeleportService:Teleport can only teleport the local player from a client")
			end
			local destination = { placeId = placeId, privateServerId = "" }
			sendAway(peer, { player }, destination, (StoredValue.copy(teleportData, typeof)), nil)
		end,

		GetPlayerPlaceInstanceAsync = function(peer, _, user)
			Guards.server(peer, "TeleportService:GetPlayerPlaceInstanceAsync")
			WebCall.call(peer, "teleport", "TeleportService:GetPlayerPlaceInstanceAsync")
			if Guards.isStudio() then
				engine.fail("TeleportService:GetPlayerPlaceInstanceAsync does not work in Studio")
			end
			local person = People.find(People.idOf(user))
			if not person or not person.online or not person.placeId then
				engine.fail("TeleportService:GetPlayerPlaceInstanceAsync: the user is not in this game")
			end
			return person.jobId == peer.game.JobId, "", person.placeId, person.jobId or ""
		end,

		ReserveServerAsync = function(peer)
			Guards.server(peer, "TeleportService:ReserveServerAsync")
			WebCall.call(peer, "teleport", "TeleportService:ReserveServerAsync")
			return reserveServer()
		end,

		GetLocalPlayerTeleportData = function(peer)
			Guards.client(peer, "TeleportService:GetLocalPlayerTeleportData")
			return (peer.options.joinData or {}).TeleportData
		end,

		SetTeleportSetting = function(peer, _, name, value)
			Guards.client(peer, "TeleportService:SetTeleportSetting")
			Shared.teleportSettings = Shared.teleportSettings or {}
			local mine = Shared.teleportSettings[peer.options.userId] or {}
			mine[name] = value
			Shared.teleportSettings[peer.options.userId] = mine
		end,

		GetTeleportSetting = function(peer, _, name)
			Guards.client(peer, "TeleportService:GetTeleportSetting")
			return ((Shared.teleportSettings or {})[peer.options.userId] or {})[name]
		end,

		SetTeleportGui = function(peer)
			Guards.client(peer, "TeleportService:SetTeleportGui")
		end,

		GetArrivingTeleportGui = function()
			return nil
		end,
	})

	engine.onPeer(function(peer)
		local joinData = if peer.isServer then nil else peer.options.joinData
		if joinData and joinData.SourcePlaceId then
			engine.delay(peer, ARRIVAL_SECONDS, function()
				local service = engine.service(peer, "TeleportService")
				engine.fire(service, "LocalPlayerArrivedFromTeleport", nil, joinData.TeleportData)
			end)
		end
	end)

	engine.methods("TeleportOptions", {
		SetTeleportData = function(peer, self, data)
			local copy, report = StoredValue.copy(data, typeof)
			if report.problem then
				engine.warn(
					peer,
					`TeleportOptions:SetTeleportData: a {report.problem} cannot be sent and is removed`
				)
			end
			engine.raw(self).teleportData = copy
		end,
		GetTeleportData = function(_, self)
			return engine.raw(self).teleportData
		end,
	})
end
