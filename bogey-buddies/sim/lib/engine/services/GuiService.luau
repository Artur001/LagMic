--!nonstrict
--[[
	GuiService: the player's display settings, Roblox menus and notifications. The parts about input and
	screen insets belong to ../gui.

	Options per client (session:addClient): reducedMotion, preferredTransparency, preferredTextSize
	("Large"), tenFoot (a console on a TV).
	client:setAccessibility({ reducedMotion = true, ... }) changes them while the game runs,
	client:openMenu(true) opens the Escape menu. Log: session.notifications.
]]

local HEIGHT_SMALL, HEIGHT_LARGE = 500, 1500

return function(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)
	local session = engine.session

	-- option -> property, the value it has unless a client says otherwise, its enum if it has one
	local SETTINGS = {
		reducedMotion = { "ReducedMotionEnabled", false },
		preferredTransparency = { "PreferredTransparency", 1 },
		preferredTextSize = { "PreferredTextSize", "Medium", engine.Enum.PreferredTextSize },
	}

	local function applySetting(peer, option, value)
		local entry = assert(SETTINGS[option], `unknown setting {option}`)
		local enum = entry[3]
		engine.setInternal(engine.service(peer, "GuiService"), entry[1], if enum then enum[value] else value)
	end

	local function updateDisplaySize(peer)
		local viewport = peer.options.viewport
		if viewport then
			local height = viewport[2]
			-- "Most tablet/mobile/handheld devices" are small, says the documentation, whatever their resolution.
			local size = peer.options.displaySize
				or if peer.options.tenFoot
					then "Large"
					elseif height < HEIGHT_SMALL or peer.options.input == "Touch" then "Small"
					elseif height > HEIGHT_LARGE then "Large"
					else "Medium"
			local service = engine.service(peer, "GuiService")
			engine.setInternal(service, "ViewportDisplaySize", engine.Enum.DisplaySize[size])
		end
	end

	engine.onPeer(function(peer)
		for option, entry in SETTINGS do
			local value = peer.options[option]
			applySetting(peer, option, if value == nil then entry[2] else value)
		end
		updateDisplaySize(peer)
	end)
	-- a phone was turned, a window resized
	engine.onChanged("Camera", function(peer, _, property)
		if property == "ViewportSize" then
			updateDisplaySize(peer)
		end
	end)

	local function menuFlags(self)
		local raw = engine.raw(self)
		raw.menuFlags = raw.menuFlags or { emotes = false, inspect = true, gameplayPaused = true }
		return raw.menuFlags
	end

	local function flag(name)
		return function(_, self)
			return menuFlags(self)[name]
		end, function(_, self, value)
			menuFlags(self)[name] = value
		end
	end
	local getEmotesOpen, setEmotesOpen = flag("emotes")
	local getInspectEnabled, setInspectEnabled = flag("inspect")
	local getPausedEnabled, setPausedEnabled = flag("gameplayPaused")

	local notificationCount = 0

	engine.methods("GuiService", {
		IsTenFootInterface = function(peer)
			return peer.options.tenFoot == true
		end,
		GetEmotesMenuOpen = getEmotesOpen,
		SetEmotesMenuOpen = setEmotesOpen,
		GetInspectMenuEnabled = getInspectEnabled,
		SetInspectMenuEnabled = setInspectEnabled,
		GetGameplayPausedNotificationEnabled = getPausedEnabled,
		SetGameplayPausedNotificationEnabled = setPausedEnabled,
		CloseInspectMenu = function() end,
		InspectPlayerFromUserId = function() end,
		InspectPlayerFromHumanoidDescription = function() end,

		SendNotification = function(peer, _, info)
			Guards.client(peer, "GuiService:SendNotification")
			notificationCount += 1
			local id = tostring(notificationCount)
			table.insert(session.notifications, {
				time = session.now,
				peer = peer,
				id = id,
				title = info.Title,
				text = info.Text,
			})
			return id
		end,
		DismissNotification = function(peer, _, id)
			for _, notification in session.notifications do
				if notification.peer == peer and notification.id == id and not notification.dismissed then
					notification.dismissed = true
					return true
				end
			end
			return false
		end,
	})

	engine.clientMethods({
		setAccessibility = function(client, settings)
			for option, value in settings do
				applySetting(client, option, value)
			end
		end,
		openMenu = function(client, open)
			local service = engine.service(client, "GuiService")
			engine.setInternal(service, "MenuIsOpen", open)
			engine.fire(service, if open then "MenuOpened" else "MenuClosed")
		end,
	})
end
