--!strict
--[[
	Copies the server's DataModel to the clients: everything below Workspace, ReplicatedStorage, Players and so on.

	Changes are collected while the server's frame runs and sent at its end. Structure (create, move, remove) is recorded
	exactly in order; property and attribute values are read when sending, so ten changes in one frame arrive as one.
	The same instance has the same `id` on every peer (raw.id, peer.byId). `raw.scope` says who may see it on the server:
	EVERYONE, one client (PlayerGui, Backpack), or nil for nobody.
]]

return function(engine, Instances, options)
	local EVERYONE = "everyone"
	local Replication = { EVERYONE = EVERYONE }
	local RAW = "\0raw"
	local session = engine.session

	local queue = {} -- changes of the current frame; raw.queued: its creation is among them and will read the latest values
	local nextId = 0

	-- ------------------------------------------------------------ recording changes on the server

	-- Collects a subtree: `items` go into one message, `private` has a scope of its own, `later` follows a frame after.
	local function collect(item, scope, items, private, later)
		if not item.class.replicated then
			return
		elseif item.ownScope and item.ownScope ~= scope then
			table.insert(private, item)
			return
		end
		if not item.id then
			nextId += 1
			item.id = nextId
		end
		item.scope = scope
		item.queued = true
		session.server.byId[item.id] = item
		table.insert(items, { raw = item, parentId = item.parent.id })
		for _, child in item.children do
			if item.arrivesInParts then
				local childItems = {}
				collect(child, scope, childItems, private, later)
				table.insert(later, childItems)
			else
				collect(child, scope, items, private, later)
			end
		end
	end

	local function add(raw, scope)
		local items, private, later = {}, {}, {}
		collect(raw, scope, items, private, later)
		if items[1] then
			table.insert(queue, { kind = "create", scope = scope, items = items })
		end
		for _, childItems in later do
			if childItems[1] then
				table.insert(queue, { kind = "create", scope = scope, items = childItems, waits = true })
			end
		end
		for _, item in private do
			add(item, item.ownScope)
		end
	end

	local function remove(raw)
		local server = session.server
		local scope, ids = raw.scope, {}
		local function visit(item)
			if item.scope == scope then
				table.insert(ids, item.id)
				server.byId[item.id] = nil
				item.scope = nil
				for _, child in item.children do
					visit(child)
				end
			elseif item.scope then
				remove(item)
			end
		end
		visit(raw)
		table.insert(queue, { kind = "remove", scope = scope, ids = ids, destroyed = raw.destroyed })
	end

	-- The parent changed, and the instance is or was visible to clients.
	function Replication.moved(raw)
		local parent = raw.parent
		local scope = if parent then parent.scope else nil
		if scope and raw.ownScope then
			scope = raw.ownScope
		end
		if raw.scope and raw.scope == scope then
			table.insert(queue, { kind = "move", scope = scope, raw = raw, parentId = parent.id })
			return
		end
		if raw.scope then
			remove(raw)
		end
		if scope then
			add(raw, scope)
		end
	end

	function Replication.propertyChanged(raw, name)
		if raw.queued then
			return
		end
		local dirty = raw.dirty
		if not dirty then
			dirty = {}
			raw.dirty = dirty
		end
		local change = dirty[name]
		if not change then
			change = { kind = "set", scope = raw.scope, raw = raw, name = name, except = raw.movingClient }
			dirty[name] = change
			table.insert(queue, change)
		elseif change.except ~= raw.movingClient then
			change.except = nil -- moved by its own client and by the server: everybody has to know
		end
	end

	function Replication.attributeChanged(raw, name)
		if raw.queued then
			return
		end
		local dirty = raw.dirtyAttributes
		if not dirty then
			dirty = {}
			raw.dirtyAttributes = dirty
		end
		if not dirty[name] then
			dirty[name] = true
			table.insert(queue, { kind = "attribute", scope = raw.scope, raw = raw, name = name })
		end
	end

	function Replication.tagChanged(raw, tag, added)
		if not raw.queued then
			table.insert(queue, { kind = "tag", scope = raw.scope, raw = raw, tag = tag, added = added })
		end
	end

	-- Repeats an engine action (terrain edits) on every client: handler(client's copy, ...).
	function Replication.action(raw, handler, ...)
		if raw.scope and not raw.queued then
			table.insert(
				queue,
				{ kind = "action", scope = raw.scope, raw = raw, handler = handler, arguments = { ... } }
			)
		end
	end

	-- ------------------------------------------------------------ turning changes into messages
	-- Messages are read by several clients and never changed. Instances travel as ids.

	local function referenceTo(instance)
		local raw = instance[RAW]
		return if raw.scope then raw.id else nil
	end

	local function describe(raw, parentId)
		local members = raw.class.members
		local props, references = {}, {}
		for name, value in raw.props do
			local member = members[name]
			if not member.replicated or name == "Name" then
				continue
			elseif typeof(value) == "Instance" then
				references[name] = referenceTo(value)
			else
				props[name] = value
			end
		end
		return {
			id = raw.id,
			parentId = parentId,
			className = raw.className,
			name = raw.name,
			props = props,
			references = references,
			attributes = if raw.attributes then table.clone(raw.attributes) else nil,
			tags = if raw.tags then table.clone(raw.tags) else nil,
			extra = raw.replicatedState,
		}
	end

	local encoders = {
		create = function(change)
			local items = {}
			for _, item in change.items do
				item.raw.queued = nil
				if item.raw.scope then -- it may be gone again already
					table.insert(items, describe(item.raw, item.parentId))
				end
			end
			return { items = items }
		end,
		remove = function(change)
			return { ids = change.ids, destroyed = change.destroyed }
		end,
		move = function(change)
			return { id = change.raw.id, parentId = change.parentId }
		end,
		set = function(change)
			local raw, name = change.raw, change.name
			raw.dirty[name] = nil
			local value = if name == "Name" then raw.name else raw.props[name]
			if typeof(value) == "Instance" then
				return { id = raw.id, name = name, reference = referenceTo(value) }
			end
			return { id = raw.id, name = name, value = value }
		end,
		attribute = function(change)
			local raw, name = change.raw, change.name
			raw.dirtyAttributes[name] = nil
			return { id = raw.id, name = name, value = raw.attributes[name] }
		end,
		tag = function(change)
			return { id = change.raw.id, tag = change.tag, added = change.added }
		end,
		action = function(change)
			return { id = change.raw.id, handler = change.handler, arguments = change.arguments }
		end,
	}

	-- ------------------------------------------------------------ applying them on a client

	local write = Instances.write

	-- The client's copy of an instance; if it has not arrived yet, the property is set as soon as it does.
	local function resolve(client, raw, name, id)
		local target = client.byId[id]
		if target then
			return target.instance
		end
		client.wanted[id] = client.wanted[id] or {}
		table.insert(client.wanted[id], { raw = raw, name = name })
		return nil
	end

	local function create(client, item)
		local raw = engine.byNetworkId(client, item.id)
		local parent = if raw then nil else engine.byNetworkId(client, item.parentId)
		if raw then -- services and the local player exist from the start
			for name, value in item.props do
				write(raw, name, value)
			end
			for name, id in item.references do
				write(raw, name, resolve(client, raw, name, id))
			end
			for name, value in item.attributes or {} do
				Instances.setAttribute(raw, name, value)
			end
			for _, tag in item.tags or {} do
				Instances.addTag(raw, tag)
			end
		elseif parent then
			raw = Instances.create(client, item.className)
			raw.id = item.id
			raw.name = item.name
			raw.view.Name = item.name
			for name, value in item.props do
				raw.props[name] = value
			end
			for name, id in item.references do
				raw.props[name] = resolve(client, raw, name, id)
			end
			raw.attributes = if item.attributes then table.clone(item.attributes) else nil
			raw.tags = if item.tags then table.clone(item.tags) else nil
			client.byId[item.id] = raw
			Instances.applySetters(raw)
			Instances.setParent(raw, parent)
		else
			return
		end
		if item.extra then
			raw.class.receiveState(raw, item.extra)
		end
		local wanted = client.wanted[item.id]
		if wanted then
			client.wanted[item.id] = nil
			for _, slot in wanted do
				if not slot.raw.destroyed then
					write(slot.raw, slot.name, raw.instance)
				end
			end
		end
		engine.remotes.instanceArrived(client, raw)
	end

	local appliers = {
		create = function(client, message)
			for _, item in message.items do
				create(client, item)
			end
		end,
		remove = function(client, message)
			for _, id in message.ids do
				local raw = client.byId[id]
				client.byId[id] = nil
				if raw and not raw.destroyed then
					if message.destroyed then
						Instances.destroy(raw)
					elseif id == message.ids[1] then
						Instances.setParent(raw, nil)
					end
				end
			end
		end,
		move = function(client, message)
			local raw, parent = client.byId[message.id], engine.byNetworkId(client, message.parentId)
			if raw and parent and not raw.destroyed then
				Instances.setParent(raw, parent)
			end
		end,
		set = function(client, message)
			local raw = client.byId[message.id]
			if raw and not raw.destroyed then
				local value = message.value
				if message.reference then
					value = resolve(client, raw, message.name, message.reference)
				end
				write(raw, message.name, value)
			end
		end,
		attribute = function(client, message)
			local raw = client.byId[message.id]
			if raw then
				Instances.setAttribute(raw, message.name, message.value)
			end
		end,
		tag = function(client, message)
			local raw = client.byId[message.id]
			if raw then
				(if message.added then Instances.addTag else Instances.removeTag)(raw, message.tag)
			end
		end,
		action = function(client, message)
			local raw = client.byId[message.id]
			if raw then
				message.handler(raw, unpack(message.arguments))
			end
		end,
	}

	local function receive(client, messages)
		client.replicating = true
		for _, message in messages do
			appliers[message.kind](client, message)
		end
		client.replicating = false
	end

	-- ------------------------------------------------------------ sending

	-- Everything a new client has to know: first what ReplicatedFirst holds, then the rest.
	local function snapshot(client)
		local function collect(raw, items)
			if raw.scope == EVERYONE or raw.scope == client then
				table.insert(items, describe(raw, raw.parent.id))
				for _, child in raw.children do
					collect(child, items)
				end
			end
			return items
		end
		local services = session.server.services
		local first = collect(services.ReplicatedFirst, {})
		local rest = {}
		for _, service in session.server.game[RAW].children do
			if service ~= services.ReplicatedFirst then
				collect(service, rest)
			end
		end
		return { { kind = "create", items = first } }, { { kind = "create", items = rest } }
	end

	local function sendSnapshot(client)
		local server, network = session.server, engine.network
		local first, rest = snapshot(client)
		network.deliver(server, client, "data", receive, client, first)
		-- the bulk takes a while, and no remote event may arrive before the instances it talks about
		client.arrivals.dataDown += client.options.loadTime
		network.deliver(server, client, "data", receive, client, rest)
		network.deliver(server, client, "data", engine.players.receivedAll, client)
		client.arrivals.remotesDown = client.arrivals.dataDown
		client.arrivals.functionsDown = client.arrivals.dataDown
	end

	-- Takes what is to be sent now out of the queue. A change that `waits` stays for one more frame, and so does
	-- everything after it, because it may build on it.
	local function takeQueue()
		for index, change in queue do
			if change.waits then
				change.waits = false
				local now = table.move(queue, 1, index - 1, 1, {})
				queue = table.move(queue, index, #queue, 1, {})
				return now
			end
		end
		local now = queue
		queue = {}
		return now
	end

	function Replication.send()
		local server, network = session.server, engine.network
		local changes = takeQueue()
		if changes[1] then
			local messages, private = {}, false
			for _, change in changes do
				local raw = change.raw
				if raw and not raw.scope then
					if raw.dirty then
						raw.dirty = nil -- hidden again before it was sent
					end
					continue
				end
				local message = encoders[change.kind](change)
				message.kind = change.kind
				table.insert(messages, message)
				if change.scope ~= EVERYONE or change.except then
					private = true
					message.scope = change.scope
					message.except = change.except
				end
			end
			for _, client in session.clients do
				if not client.joined then
					continue
				end
				local visible = messages
				if private then
					visible = {}
					for _, message in messages do
						local scope = message.scope
						if
							(scope == nil or scope == EVERYONE or scope == client)
							and message.except ~= client
						then
							table.insert(visible, message)
						end
					end
				end
				network.deliver(server, client, "data", receive, client, visible)
			end
		end
		for _, client in session.clients do
			if client.onServer and not client.joined then
				client.joined = true
				sendSnapshot(client)
			end
		end
	end

	return Replication
end
