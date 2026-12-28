--!nonstrict
--[[
	MessagingService: messages between the servers of one game, here between all sessions of the
	process. A message is delivered on the receiving session's own clock, so a second session only
	sees it once the test lets that session run.

	session.options.messaging: latency and fail as in logic/WebCall.luau, and
		delivery  seconds until a subscriber gets a message (default 1)
]]

local TOPIC_LIMIT = 80
local MESSAGE_LIMIT = 1024
local DEFAULT_DELIVERY = 1

return function(engine)
	local StoredValue = engine.include("services/logic/StoredValue.luau")
	local Shared = engine.include("services/logic/SharedCloud.luau")
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)

	local mailbox = {} -- messages on their way to this session
	local mine = {} -- the subscribers of this session

	-- A topic does not keep a session alive that no test uses any more: hundreds of megabytes each.
	local function subscribersOf(topic)
		Shared.topics = Shared.topics or {}
		Shared.topics[topic] = Shared.topics[topic]
			or { count = 0, list = setmetatable({}, { __mode = "v" }) }
		return Shared.topics[topic]
	end

	local function checkTopic(topic)
		if topic == "" or #topic > TOPIC_LIMIT then
			engine.fail(`MessagingService: the topic must have 1 to {TOPIC_LIMIT} characters`)
		end
	end

	engine.onFrame(function(peer, dt)
		if not peer.isServer or #mailbox == 0 then
			return
		end
		local waiting = mailbox
		mailbox = {}
		for _, letter in waiting do
			letter.delay -= dt
			if letter.delay > 0 then
				table.insert(mailbox, letter)
			else
				letter.fire({ Data = letter.data, Sent = letter.sent })
			end
		end
	end)

	engine.methods("MessagingService", {
		SubscribeAsync = function(peer, _, topic, callback)
			Guards.server(peer, "MessagingService:SubscribeAsync")
			checkTopic(topic)
			WebCall.call(peer, "messaging", "MessagingService:SubscribeAsync")
			local signal, fire = engine.signal(peer, topic)
			local connection = signal:Connect(callback)
			local subscriber = {
				connection = connection,
				receive = function(data, sent)
					local delivery = WebCall.options("messaging").delivery or DEFAULT_DELIVERY
					table.insert(mailbox, { fire = fire, data = data, sent = sent, delay = delivery })
				end,
			}
			table.insert(mine, subscriber)
			local subscribers = subscribersOf(topic)
			subscribers.count += 1
			subscribers.list[subscribers.count] = subscriber
			return connection
		end,

		PublishAsync = function(peer, _, topic, message)
			Guards.server(peer, "MessagingService:PublishAsync")
			checkTopic(topic)
			local copy, report = StoredValue.copy(message, typeof)
			if report.problem then
				engine.fail(`MessagingService: a {report.problem} cannot be sent`)
			elseif report.length > MESSAGE_LIMIT then
				engine.fail(`MessagingService: Message must be less than {MESSAGE_LIMIT} bytes`)
			end
			WebCall.call(peer, "messaging", "MessagingService:PublishAsync")
			local subscribers = subscribersOf(topic)
			for index = 1, subscribers.count do
				local subscriber = subscribers.list[index]
				if subscriber and subscriber.connection.Connected then
					subscriber.receive((StoredValue.copy(copy, typeof)), engine.unixTime(peer))
				end
			end
		end,
	})
end
