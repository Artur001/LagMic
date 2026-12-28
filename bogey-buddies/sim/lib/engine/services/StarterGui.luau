--!nonstrict
--[[
	StarterGui:SetCore, GetCore and SetCoreGuiEnabled: the parts of Roblox's own interface a game may
	switch or call. Unknown names raise the same error as in Roblox, and so does every name during the
	first moments of a client, because the core scripts register them a little late.

	session.options.coreScriptsDelay: seconds until they are registered (default 0.5).
	Logs: session.notifications, session.friendRequests.
	client:pressReset() is the player confirming "Reset Character" in the menu.
]]

local DEFAULT_DELAY = 0.5

local FRIEND_EVENTS = {
	"PlayerFriendedEvent",
	"PlayerUnfriendedEvent",
	"PlayerBlockedEvent",
	"PlayerUnblockedEvent",
	"PlayerMutedEvent",
	"PlayerUnmutedEvent",
}

return function(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)
	local session = engine.session
	session.notifications = {}
	session.friendRequests = {}

	-- ------------------------------------------------------------ what SetCore accepts

	local function expect(kind)
		return function(_, key, value)
			if typeof(value) ~= kind then
				engine.fail(`SetCore: {key} expects a {kind}, got {typeof(value)}`)
			end
		end
	end

	local function sendNotification(peer, key, config)
		expect("table")(peer, key, config)
		for field, kind in { Title = "string", Text = "string" } do
			if typeof(config[field]) ~= kind then
				engine.fail(`SetCore: SendNotification needs {field} (a {kind})`)
			end
		end
		for field, kind in { Icon = "string", Duration = "number", Button1 = "string", Button2 = "string" } do
			if config[field] ~= nil and typeof(config[field]) ~= kind then
				engine.fail(`SetCore: SendNotification needs {field} to be a {kind}`)
			end
		end
		if config.Callback ~= nil and not engine.isA(config.Callback, "BindableFunction") then
			engine.fail("SetCore: SendNotification needs Callback to be a BindableFunction")
		end
		table.insert(session.notifications, {
			time = session.now,
			peer = peer,
			title = config.Title,
			text = config.Text,
			icon = config.Icon,
			duration = config.Duration or 5,
			buttons = { config.Button1, config.Button2 },
			-- the player presses one of the buttons
			press = function(button)
				if config.Callback then
					engine.spawn(peer, function()
						config.Callback:Invoke(button)
					end)
				end
			end,
		})
	end

	local function friendPrompt(kind)
		return function(peer, key, player)
			if not engine.isA(player, "Player") or player == peer.player then
				engine.fail(`SetCore: {key} must be called with another Player`)
			end
			table.insert(session.friendRequests, {
				time = session.now,
				peer = peer,
				kind = kind,
				from = peer.player.UserId,
				to = player.UserId,
			})
		end
	end

	local function resetCallback(_, key, value)
		if type(value) ~= "boolean" and not engine.isA(value, "BindableEvent") then
			engine.fail(`SetCore: {key} must be a BindableEvent or a boolean`)
		end
	end

	-- These only do something; the others keep their value for GetCore.
	local ACTIONS = {
		SendNotification = sendNotification,
		PromptSendFriendRequest = friendPrompt("request"),
		PromptUnfriend = friendPrompt("unfriend"),
		PromptBlockPlayer = friendPrompt("block"),
		PromptUnblockPlayer = friendPrompt("unblock"),
		AvatarContextMenuTarget = function() end,
		AddAvatarContextMenuOption = function() end,
		RemoveAvatarContextMenuOption = function() end,
		AvatarContextMenuTheme = expect("table"),
	}
	local SETTINGS = {
		ChatActive = expect("boolean"),
		ChatBarDisabled = expect("boolean"),
		ChatWindowSize = expect("UDim2"),
		ChatWindowPosition = expect("UDim2"),
		PointsNotificationsActive = expect("boolean"),
		BadgesNotificationsActive = expect("boolean"),
		AvatarContextMenuEnabled = expect("boolean"),
		TopbarEnabled = expect("boolean"),
		DevConsoleVisible = expect("boolean"),
		ResetButtonCallback = resetCallback,
		CoreGuiChatConnections = expect("table"),
	}

	-- ------------------------------------------------------------ per client

	engine.onPeer(function(peer)
		if peer.isServer then
			return
		end
		local coreGui = {
			readyAt = session.now + (session.options.coreScriptsDelay or DEFAULT_DELAY),
			values = {
				ChatActive = true,
				PointsNotificationsActive = true,
				BadgesNotificationsActive = true,
				AvatarContextMenuEnabled = false,
				ChatBarDisabled = false,
				TopbarEnabled = true,
				DevConsoleVisible = false,
			},
			hidden = {}, -- CoreGuiType name -> true
			events = {},
		}
		peer.coreGui = coreGui

		function coreGui:event(name)
			if not self.events[name] then
				self.events[name] = engine.new(peer, "BindableEvent")
			end
			return self.events[name]
		end

		-- Called when a friendship in this server changed (session:setFriends).
		function coreGui:friendshipChanged(userId, areFriends)
			local player = engine.service(peer, "Players"):GetPlayerByUserId(userId)
			if player then
				self:event(if areFriends then "PlayerFriendedEvent" else "PlayerUnfriendedEvent"):Fire(player)
			end
		end
	end)

	local function unregistered(call, key)
		engine.fail(`{call}: {key} has not been registered by the CoreScripts`)
	end

	engine.methods("StarterGui", {
		SetCore = function(peer, _, key, value)
			Guards.client(peer, "StarterGui:SetCore")
			local coreGui = peer.coreGui
			local action = ACTIONS[key] or SETTINGS[key]
			if not action or session.now < coreGui.readyAt then
				unregistered("SetCore", key)
			end
			action(peer, key, value)
			if SETTINGS[key] then
				coreGui.values[key] = value
			end
		end,

		GetCore = function(peer, _, key)
			Guards.client(peer, "StarterGui:GetCore")
			local coreGui = peer.coreGui
			if session.now < coreGui.readyAt then
				unregistered("GetCore", key)
			elseif table.find(FRIEND_EVENTS, key) then
				return coreGui:event(key)
			elseif key == "GetBlockedUserIds" then
				return {}
			elseif not SETTINGS[key] then
				unregistered("GetCore", key)
			end
			return coreGui.values[key]
		end,

		SetCoreGuiEnabled = function(peer, _, coreGuiType, enabled)
			Guards.client(peer, "StarterGui:SetCoreGuiEnabled")
			local hidden = peer.coreGui.hidden
			if coreGuiType == engine.Enum.CoreGuiType.All then
				for _, item in engine.Enum.CoreGuiType:GetEnumItems() do
					hidden[item.Name] = not enabled
				end
			else
				hidden[coreGuiType.Name] = not enabled
			end
		end,

		GetCoreGuiEnabled = function(peer, _, coreGuiType)
			Guards.client(peer, "StarterGui:GetCoreGuiEnabled")
			return not peer.coreGui.hidden[coreGuiType.Name]
		end,
	})

	engine.clientMethods({
		pressReset = function(client)
			local callback = client.coreGui.values.ResetButtonCallback
			if engine.isA(callback, "BindableEvent") then
				callback:Fire()
			elseif callback ~= false then
				local player = engine.counterpart(client.player, session.server)
				local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if humanoid then
					humanoid.Health = 0
				end
			end
		end,
	})
end
