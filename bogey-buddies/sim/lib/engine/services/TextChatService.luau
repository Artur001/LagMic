--!nonstrict
--[[
	TextChatService: the default channels and commands, sending, filtering and receiving messages.
	client:chat("hello", "RBXGeneral") types a message like the player would.

	Options per client (session:addClient): canChat = false for a player who may not chat;
	chatGroups = { "9-12" }: only players with a group in common can read each other.
	session.options.chat: latency and fail as in logic/WebCall.luau (fail: messages end with TextFilterFailed).
	Log: session.chatLog { time, peer, channel, text, metadata, from, system }, one entry for each client that
	gets to see the message (from: user id, nil for system messages).
]]

local EVERYBODY = { "everybody" } -- the chat groups of a client that does not name any
local METADATA_LIMIT = 200
local MESSAGE_LIMIT = 200

local DEFAULT_COMMANDS = {
	{ "RBXClearCommand", "/clear", "/cls" },
	{ "RBXConsoleCommand", "/console", "" },
	{ "RBXEmoteCommand", "/emote", "/e" },
	{ "RBXHelpCommand", "/help", "/?" },
	{ "RBXMuteCommand", "/mute", "/m" },
	{ "RBXTeamCommand", "/team", "/t" },
	{ "RBXUnmuteCommand", "/unmute", "/um" },
	{ "RBXVersionCommand", "/version", "/v" },
	{ "RBXWhisperCommand", "/whisper", "/w" },
}
local CONFIGURATIONS = {
	"ChatWindowConfiguration",
	"ChatInputBarConfiguration",
	"BubbleChatConfiguration",
	"ChannelTabsConfiguration",
}

return function(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)
	local People = engine.include("services/logic/People.luau")(engine)
	local Words = engine.include("services/logic/Words.luau")(engine)
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)
	local OnClients = engine.include("services/logic/OnClients.luau")(engine)
	local session = engine.session
	session.chatLog = {}

	local nextMessageId = 0

	local function chatService(peer)
		return engine.service(peer, "TextChatService")
	end

	local function groupsOf(userId)
		for _, client in session.clients do
			if client.options.userId == userId then
				return if client.options.canChat == false then {} else client.options.chatGroups or EVERYBODY
			end
		end
		return nil -- not in this server
	end

	-- nil: not in this server
	local function mayChat(userId)
		local groups = groupsOf(userId)
		return groups and #groups > 0
	end

	local function mayTalk(from, to)
		local groups = groupsOf(to) or {}
		for _, group in groupsOf(from) or {} do
			if table.find(groups, group) then
				return true
			end
		end
		return false
	end

	-- Sender and receiver need a chat group in common; in a direct chat both also need one with the
	-- player who opened it.
	local function mayRead(channel, senderId, receiverId)
		local requester = channel.DirectChatRequester
		if
			requester and not (mayTalk(requester.UserId, senderId) and mayTalk(requester.UserId, receiverId))
		then
			return false
		end
		return mayTalk(senderId, receiverId)
	end

	-- ------------------------------------------------------------ default objects

	local function child(parent, className, name)
		local found = parent:FindFirstChild(name)
		if not found then
			found = engine.new(engine.raw(parent).peer, className)
			found.Name = name
			found.Parent = parent
		end
		return found
	end

	local function sourceOf(channel, userId)
		for _, item in channel:GetChildren() do
			if item:IsA("TextSource") and item.UserId == userId then
				return item
			end
		end
		return nil
	end

	local function addSource(channel, player, canSend)
		local source = engine.new(engine.raw(channel).peer, "TextSource")
		engine.setInternal(source, "Name", player.Name)
		engine.setInternal(source, "UserId", player.UserId)
		source.CanSend = canSend
		source.Parent = channel
		return source
	end

	-- The API calls these properties "not replicated", which is about scripts: clients do see what the server has.
	engine.onEnterGame("TextSource", function(peer, self)
		local original = not peer.isServer and engine.counterpart(self, session.server)
		if original then
			engine.setInternal(self, "UserId", original.UserId)
		end
	end)
	engine.onEnterGame("TextChannel", function(peer, self)
		local original = not peer.isServer and engine.counterpart(self, session.server)
		local requester = original and original.DirectChatRequester
		if requester then
			engine.setInternal(self, "DirectChatRequester", engine.counterpart(requester, peer))
		end
	end)

	-- Adds and removes the TextSources of players who come and go.
	local function keepSources(channel, canSend)
		local players = engine.service(session.server, "Players")
		players.PlayerAdded:Connect(function(player)
			if mayChat(player.UserId) and not sourceOf(channel, player.UserId) then
				addSource(channel, player, canSend)
			end
		end)
		players.PlayerRemoving:Connect(function(player)
			local source = sourceOf(channel, player.UserId)
			if source then
				source:Destroy()
			end
		end)
	end

	local function createDefaults()
		local service = chatService(session.server)
		for _, className in CONFIGURATIONS do
			child(service, className, className)
		end
		if service.CreateDefaultCommands then
			local folder = child(service, "Folder", "TextChatCommands")
			for _, entry in DEFAULT_COMMANDS do
				local command = child(folder, "TextChatCommand", entry[1])
				command.PrimaryAlias, command.SecondaryAlias = entry[2], entry[3]
			end
		end
		if service.CreateDefaultTextChannels then
			local folder = child(service, "Folder", "TextChannels")
			keepSources(child(folder, "TextChannel", "RBXGeneral"), true)
			keepSources(child(folder, "TextChannel", "RBXSystem"), false)
		end
	end

	engine.onPeer(function(peer)
		if peer.isServer then
			-- the place, which may switch the defaults off, is not loaded yet; scripts start after this
			engine.defer(peer, createDefaults)
		end
	end)

	-- ------------------------------------------------------------ messages

	local function newMessage(peer, fields)
		nextMessageId += 1
		local message = engine.new(peer, "TextChatMessage")
		fields.MessageId = fields.MessageId or `message-{nextMessageId}`
		fields.Timestamp = engine.datatypes.DateTime.fromUnixTimestamp(engine.unixTime(peer))
		for name, value in fields do
			engine.setInternal(message, name, value)
		end
		return message
	end

	-- Lets the scripts of this client decorate the message (OnIncomingMessage), service first, then channel.
	local function decorate(peer, message)
		local service, channel = chatService(peer), message.TextChannel
		for _, owner in { service, channel } do
			local callback = (engine.raw(owner).callbacks or {}).OnIncomingMessage
			local changes = callback and callback(message)
			if engine.isA(changes, "TextChatMessageProperties") then
				for _, name in { "Text", "PrefixText", "Translation" } do
					if changes[name] ~= "" then
						engine.setInternal(message, name, changes[name])
					end
				end
			end
		end
	end

	local function receive(client, message)
		decorate(client, message)
		local source = message.TextSource
		table.insert(session.chatLog, {
			time = session.now,
			peer = client,
			channel = message.TextChannel.Name,
			text = message.Text,
			metadata = message.Metadata,
			from = if source then source.UserId else nil,
			system = source == nil,
		})
		engine.fire(message.TextChannel, "MessageReceived", message)
		engine.fire(chatService(client), "MessageReceived", message)
	end

	-- ------------------------------------------------------------ commands

	local function aliasMatches(command, text, alias)
		text, alias = string.lower(text), string.lower(alias)
		local mode = command.MatchMode.Name
		if alias == "" or (mode ~= "StartsWith" and #alias < 2) then
			return false
		elseif mode == "Exact" then
			return text == alias
		elseif mode == "StartsWith" then
			return text == alias or string.sub(text, 1, #alias + 1) == alias .. " "
		end
		local from = 1
		while true do
			local first, last = string.find(text, alias, from, true)
			if not first then
				return false
			end
			local before, after = string.sub(text, first - 1, first - 1), string.sub(text, last + 1, last + 1)
			if string.match(before, "^%s?$") and string.match(after, "^[%s%p]?$") then
				return true
			end
			from = first + 1
		end
	end

	-- Fires the commands this message triggers on one peer. Returns true when the message is not to be sent.
	local function runCommands(peer, source, text)
		local matches, sunk = {}, false
		for _, command in chatService(peer):GetDescendants() do
			if command:IsA("TextChatCommand") and command.Enabled then
				local alias = if aliasMatches(command, text, command.PrimaryAlias)
					then command.PrimaryAlias
					elseif aliasMatches(command, text, command.SecondaryAlias) then command.SecondaryAlias
					else nil
				if alias then
					table.insert(matches, { command = command, alias = alias })
					sunk = sunk or not command.DeliverMessage
				end
			end
		end
		for _, match in matches do
			if not (sunk and match.command.DeliverMessage) then
				engine.fire(match.command, "Triggered", source, if sunk then text else match.alias)
			end
		end
		return sunk
	end

	-- ------------------------------------------------------------ sending

	-- The server's part: commands, filter, then a copy for everybody who may see it.
	local function deliver(channel, senderId, text, metadata, messageId)
		local server = session.server
		local source = sourceOf(channel, senderId)
		if not source or not source.CanSend then
			return "InvalidTextChannelPermissions"
		elseif runCommands(server, source, text) then
			return "Success"
		elseif WebCall.problem("chat", "SendAsync", "filter") then
			return "TextFilterFailed"
		end
		local shouldDeliver = (engine.raw(channel).callbacks or {}).ShouldDeliverCallback
		local players = engine.service(server, "Players")
		local fields = {
			Text = Words.filter(text),
			PrefixText = `{players:GetPlayerByUserId(senderId).DisplayName}:`,
			Metadata = metadata,
			MessageId = messageId,
			Status = engine.Enum.TextChatMessageStatus.Success,
		}
		for _, receiver in channel:GetChildren() do
			local listener = receiver:IsA("TextSource") and players:GetPlayerByUserId(receiver.UserId)
			if listener and receiver.UserId ~= senderId and mayRead(channel, senderId, receiver.UserId) then
				local message = newMessage(server, table.clone(fields))
				message.TextChannel, message.TextSource = channel, source
				if not shouldDeliver or shouldDeliver(message, receiver) then
					OnClients.one(People.clientOf(listener), source, function(client, sourceCopy)
						local copy = table.clone(fields) :: any
						copy.TextChannel, copy.TextSource = sourceCopy.Parent, sourceCopy
						receive(client, newMessage(client, copy))
					end)
				end
			end
		end
		return "Success", fields.Text
	end

	engine.methods("TextChannel", {
		SendAsync = function(peer, self, text, metadata)
			Guards.client(peer, "TextChannel:SendAsync")
			local source = sourceOf(self, peer.player.UserId)
			local fields = {
				Text = text,
				PrefixText = `{peer.player.DisplayName}:`,
				Metadata = metadata,
				TextChannel = self,
				TextSource = source,
				Status = engine.Enum.TextChatMessageStatus.Sending,
			} :: any
			local message = newMessage(peer, fields)
			local problem = if not source or not source.CanSend
				then "InvalidTextChannelPermissions"
				elseif #text > MESSAGE_LIMIT then "MessageTooLong"
				else nil
			if #metadata > METADATA_LIMIT then
				problem = "Unknown"
				message.Text, message.Metadata = "", ""
			end
			if problem then
				engine.setInternal(message, "Status", engine.Enum.TextChatMessageStatus[problem])
				return message
			end
			local sunk = runCommands(peer, source, text)
			if not sunk then
				decorate(peer, message)
				engine.fire(chatService(peer), "SendingMessage", message)
			end

			engine.yieldFor(peer, peer.options.latency or 0)
			WebCall.wait(peer, "chat")
			local channel = engine.counterpart(self, session.server)
			local status, filtered = "InvalidTextChannelPermissions", nil
			if channel then
				status, filtered = deliver(channel, peer.player.UserId, text, metadata, message.MessageId)
			end
			engine.yieldFor(peer, peer.options.latency or 0)

			fields.Status = engine.Enum.TextChatMessageStatus[status]
			fields.Text = filtered or text
			fields.MessageId = message.MessageId
			local answer = newMessage(peer, fields)
			if status == "Success" and not sunk then
				receive(peer, answer)
			end
			return answer
		end,

		DisplaySystemMessage = function(peer, self, text, metadata)
			Guards.client(peer, "TextChannel:DisplaySystemMessage")
			local message = newMessage(peer, {
				Text = text,
				Metadata = metadata,
				TextChannel = self,
				Status = engine.Enum.TextChatMessageStatus.Success,
			})
			receive(peer, message)
			return message
		end,

		AddUserAsync = function(peer, self, user)
			Guards.server(peer, "TextChannel:AddUserAsync")
			WebCall.wait(peer, "chat")
			local userId = People.idOf(user)
			local player = engine.service(peer, "Players"):GetPlayerByUserId(userId)
			if not player or not mayChat(userId) then
				return nil, false
			end
			local existing = sourceOf(self, userId)
			if existing then
				return existing, false
			end
			return addSource(self, player, true), true
		end,

		SetDirectChatRequester = function(peer, self, requester)
			Guards.server(peer, "TextChannel:SetDirectChatRequester")
			engine.setInternal(self, "DirectChatRequester", requester)
			if self:IsDescendantOf(chatService(peer)) and not self:FindFirstChildOfClass("TextSource") then
				addSource(self, requester, true)
			end
			OnClients.all(self, function(client, copy)
				engine.setInternal(copy, "DirectChatRequester", engine.counterpart(requester, client))
			end)
		end,
	})

	local function checkedMayChat(peer, user, api)
		local userId = People.idOf(user)
		if not peer.isServer and userId ~= peer.options.userId then
			engine.fail(`TextChatService:{api} can only be called for the local player from a client`)
		end
		local answer = mayChat(userId)
		if answer == nil then
			engine.fail(`TextChatService:{api}: user {userId} is not in this server`)
		end
		return answer
	end

	engine.methods("TextChatService", {
		CanUserChatAsync = function(peer, _, user)
			WebCall.wait(peer, "chat")
			return checkedMayChat(peer, user, "CanUserChatAsync")
		end,
		CanUsersChatAsync = function(peer, _, from, to)
			Guards.server(peer, "TextChatService:CanUsersChatAsync")
			WebCall.wait(peer, "chat")
			return checkedMayChat(peer, from, "CanUsersChatAsync")
				and checkedMayChat(peer, to, "CanUsersChatAsync")
				and mayTalk(People.idOf(from), People.idOf(to))
		end,
		CanUsersDirectChatAsync = function(peer, _, requester, users)
			Guards.server(peer, "TextChatService:CanUsersDirectChatAsync")
			WebCall.wait(peer, "chat")
			checkedMayChat(peer, requester, "CanUsersDirectChatAsync")
			local found = {}
			for _, user in users do
				if mayTalk(People.idOf(requester), People.idOf(user)) then
					table.insert(found, user)
				end
			end
			return found
		end,
		GetChatGroupsAsync = function(peer, _, players)
			Guards.server(peer, "TextChatService:GetChatGroupsAsync")
			WebCall.wait(peer, "chat")
			if Guards.isStudio() then
				engine.fail("TextChatService:GetChatGroupsAsync is only available in Studio in a Team Test")
			end
			local groups = {}
			for index, player in players do
				groups[index] = table.clone(groupsOf(player.UserId) or {})
			end
			return groups
		end,
		DisplayBubble = function(peer, self, partOrCharacter, text)
			Guards.client(peer, "TextChatService:DisplayBubble")
			local message =
				newMessage(peer, { Text = text, Status = engine.Enum.TextChatMessageStatus.Success })
			engine.fire(self, "BubbleDisplayed", partOrCharacter, message)
		end,
	})

	engine.clientMethods({
		chat = function(client, text, channelName)
			local name = channelName or "RBXGeneral"
			local channel = chatService(client):FindFirstChild(name, true)
			assert(channel, `{client.name} has no chat channel {name}`)
			engine.spawn(client, function()
				channel:SendAsync(text, "")
			end)
		end,
	})
end
