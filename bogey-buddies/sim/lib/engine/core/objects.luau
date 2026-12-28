--!strict
--[[
	The methods every instance has: searching the tree, cloning and destroying, attributes, tags (with CollectionService)
	and change signals. These are called all the time, so they check their arguments themselves (engine.directMethods).
]]

return function(engine, Instances, signals, scheduler, types)
	local RAW = "\0raw"
	local fail = engine.fail
	local fullName = Instances.fullName
	local findChild = Instances.findChild

	local function rawOf(self, method)
		if typeof(self) ~= "Instance" then
			fail(`Expected ':' not '.' calling member function {method}`)
		end
		return self[RAW]
	end

	local function text(value, position)
		if type(value) == "string" then
			return value
		elseif value == nil then
			fail(`Argument {position} missing or nil`)
		elseif type(value) == "number" then
			return tostring(value)
		end
		return fail(`Unable to cast {types.describeValue(value)} to string`)
	end

	local function instanceOrNil(value, position)
		if value ~= nil and typeof(value) ~= "Instance" then
			fail(`Unable to cast {types.describeValue(value)} to Instance (argument {position})`)
		end
		return if value then value[RAW] else nil
	end

	local function result(raw)
		return if raw then raw.instance else nil
	end

	local function toInstances(raws)
		local out = table.create(#raws)
		for index, raw in raws do
			out[index] = raw.instance
		end
		return out
	end

	-- ------------------------------------------------------------ searching

	local function findDescendant(raw, name)
		for _, child in raw.children do
			if child.name == name then
				return child
			end
			local found = if child.children[1] then findDescendant(child, name) else nil
			if found then
				return found
			end
		end
		return nil
	end

	local function findWhichIsA(raw, className, recursive)
		for _, child in raw.children do
			if child.class.ancestors[className] then
				return child
			end
			local found = if recursive then findWhichIsA(child, className, true) else nil
			if found then
				return found
			end
		end
		return nil
	end

	local function findAncestor(raw, test)
		local ancestor = raw.parent
		while ancestor do
			if test(ancestor) then
				return ancestor.instance
			end
			ancestor = ancestor.parent
		end
		return nil
	end

	local function isDescendantOf(raw, ancestor)
		local current = raw.parent
		while current do
			if current == ancestor then
				return true
			end
			current = current.parent
		end
		return ancestor == nil
	end

	engine.directMethods("Object", {
		IsA = function(self, className)
			return rawOf(self, "IsA").class.ancestors[text(className, 1)] == true
		end,
		GetPropertyChangedSignal = function(self, name)
			local raw = rawOf(self, "GetPropertyChangedSignal")
			name = text(name, 1)
			local member = raw.class.members[name]
			if not member or member.kind ~= "property" then
				fail(`{name} is not a valid property name.`)
			end
			return Instances.namedSignal(raw, "property", name).object
		end,
	})

	engine.directMethods("Instance", {
		FindFirstChild = function(self, name, recursive)
			local raw = rawOf(self, "FindFirstChild")
			name = text(name, 1)
			return result(if recursive then findDescendant(raw, name) else findChild(raw, name))
		end,
		FindFirstChildOfClass = function(self, className)
			local raw = rawOf(self, "FindFirstChildOfClass")
			className = text(className, 1)
			for _, child in raw.children do
				if child.className == className then
					return child.instance
				end
			end
			return nil
		end,
		FindFirstChildWhichIsA = function(self, className, recursive)
			return result(
				findWhichIsA(rawOf(self, "FindFirstChildWhichIsA"), text(className, 1), recursive == true)
			)
		end,
		FindFirstAncestor = function(self, name)
			name = text(name, 1)
			return findAncestor(rawOf(self, "FindFirstAncestor"), function(raw)
				return raw.name == name
			end)
		end,
		FindFirstAncestorOfClass = function(self, className)
			className = text(className, 1)
			return findAncestor(rawOf(self, "FindFirstAncestorOfClass"), function(raw)
				return raw.className == className
			end)
		end,
		FindFirstAncestorWhichIsA = function(self, className)
			className = text(className, 1)
			return findAncestor(rawOf(self, "FindFirstAncestorWhichIsA"), function(raw)
				return raw.class.ancestors[className] == true
			end)
		end,
		FindFirstDescendant = function()
			fail("FindFirstDescendant is not enabled")
		end,
		GetChildren = function(self)
			return toInstances(rawOf(self, "GetChildren").children)
		end,
		GetDescendants = function(self)
			return toInstances(Instances.descendants(rawOf(self, "GetDescendants")))
		end,
		IsDescendantOf = function(self, ancestor)
			return isDescendantOf(rawOf(self, "IsDescendantOf"), instanceOrNil(ancestor, 1))
		end,
		IsAncestorOf = function(self, descendant)
			local raw = rawOf(self, "IsAncestorOf")
			local other = instanceOrNil(descendant, 1) or fail("Argument 1 missing or nil")
			return isDescendantOf(other, raw)
		end,
		GetFullName = function(self)
			return fullName(rawOf(self, "GetFullName"))
		end,
		GetActor = function(self)
			return findAncestor(rawOf(self, "GetActor"), function(raw)
				return raw.className == "Actor"
			end)
		end,
	})

	-- ------------------------------------------------------------ WaitForChild
	-- Waiting threads sit in raw.childWaiters; instances.luau reports every new child and every rename.

	local INFINITE_YIELD_AFTER = 5

	function Instances.childAppeared(parent, child)
		local waiters = parent.childWaiters
		for index = #waiters, 1, -1 do
			local waiter = waiters[index]
			if waiter.name == child.name then
				table.remove(waiters, index)
				scheduler.enqueueThread(parent.peer, waiter.thread, child.instance)
			end
		end
	end

	local function stillWaiting(raw, waiter)
		return raw.childWaiters ~= nil and table.find(raw.childWaiters, waiter) ~= nil
	end

	engine.methods("Instance", {
		WaitForChild = function(peer, self, name, timeout)
			local raw = self[RAW]
			local child = findChild(raw, name)
			if child then
				return child.instance
			end
			local waiter = { name = name, thread = coroutine.running() }
			raw.childWaiters = raw.childWaiters or {}
			table.insert(raw.childWaiters, waiter)
			engine.delay(peer, timeout or INFINITE_YIELD_AFTER, function()
				if not stillWaiting(raw, waiter) then
					return
				elseif timeout then
					table.remove(raw.childWaiters, table.find(raw.childWaiters, waiter))
					scheduler.resume(peer, waiter.thread, nil)
				else
					engine.warn(peer, `Infinite yield possible on '{fullName(raw)}:WaitForChild("{name}")'`)
				end
			end)
			return coroutine.yield()
		end,

		-- ------------------------------------------------------------ copying and removing
		Clone = function(_, self)
			local raw = self[RAW]
			if raw.class.service or raw.className == "Player" or raw.className == "DataModel" then
				fail(`{raw.className} cannot be cloned`)
			end
			return result(Instances.clone(raw))
		end,
		Destroy = function(_, self)
			local raw = self[RAW]
			if raw.class.service or raw.parentLocked then
				fail(`The Parent property of {raw.name} is locked`)
			end
			Instances.destroy(raw)
		end,
		Remove = function(_, self)
			Instances.writeParent(self[RAW], nil)
		end,
		ClearAllChildren = function(_, self)
			for _, child in table.clone(self[RAW].children) do
				if not child.parentLocked then
					Instances.destroy(child)
				end
			end
		end,
		IsPropertyModified = function(_, self, name)
			local raw = self[RAW]
			local member = raw.class.members[name]
			if not member or member.kind ~= "property" then
				fail(`{name} is not a valid property name.`)
			end
			local value = rawget(raw.props, name)
			return value ~= nil and value ~= raw.class.defaults[name]
		end,
		ResetPropertyToDefault = function(_, self, name)
			local raw = self[RAW]
			local member = raw.class.members[name]
			if not member or member.kind ~= "property" then
				fail(`{name} is not a valid property name.`)
			end
			engine.setInternal(self, name, raw.class.defaults[name])
		end,
		GetStyled = function(_, self, name)
			return self[name] -- there are no style sheets here
		end,
	})

	-- ------------------------------------------------------------ attributes

	local ATTRIBUTE_TYPES = {}
	for _, name in
		{
			"string",
			"boolean",
			"number",
			"UDim",
			"UDim2",
			"BrickColor",
			"Color3",
			"Vector2",
			"Vector3",
			"CFrame",
			"NumberSequence",
			"ColorSequence",
			"NumberRange",
			"Rect",
			"Font",
			"EnumItem",
		}
	do
		ATTRIBUTE_TYPES[name] = true
	end

	-- Stores an attribute and tells everybody. No checks, also used by replication.
	function Instances.setAttribute(raw, name, value)
		local attributes = raw.attributes
		if not attributes then
			attributes = {}
			raw.attributes = attributes
		end
		if attributes[name] == value then
			return
		end
		attributes[name] = value
		local own = raw.attributeSignals
		if own and own[name] then
			signals.fire(own[name])
		end
		Instances.fire(raw, "AttributeChanged", name)
		if raw.scope then
			engine.replication.attributeChanged(raw, name)
		end
	end

	local function attributeName(name)
		if #name == 0 then
			fail("Attribute name cannot be empty")
		elseif #name > 100 then
			fail("Attribute name is longer than 100 characters")
		elseif string.find(name, "[^%w_%.%-/]") then
			fail(`"{name}" is not a valid attribute name: only letters, digits and _ . - / are allowed`)
		elseif string.sub(name, 1, 3) == "RBX" then
			fail(`"{name}" is not a valid attribute name: names that start with RBX are reserved`)
		end
		return name
	end

	engine.directMethods("Instance", {
		GetAttribute = function(self, name)
			local attributes = rawOf(self, "GetAttribute").attributes
			name = text(name, 1)
			return if attributes then attributes[name] else nil
		end,
		SetAttribute = function(self, name, value)
			local raw = rawOf(self, "SetAttribute")
			name = attributeName(text(name, 1))
			if value ~= nil and not ATTRIBUTE_TYPES[typeof(value)] then
				fail(`{typeof(value)} is not a supported attribute type`)
			end
			Instances.setAttribute(raw, name, value)
		end,
		GetAttributes = function(self)
			return table.clone(rawOf(self, "GetAttributes").attributes or {})
		end,
		GetAttributeChangedSignal = function(self, name)
			local raw = rawOf(self, "GetAttributeChangedSignal")
			return Instances.namedSignal(raw, "attribute", text(name, 1)).object
		end,
	})

	-- ------------------------------------------------------------ tags
	-- peer.tagged[tag] is an array of the tagged instances in the DataModel plus the position of each, so that adding and
	-- removing stays cheap with thousands of them.

	local function tagSignal(peer, kind, tag)
		local list = peer.tagSignals[kind]
		if not list[tag] then
			list[tag] = signals.new(peer, `CollectionService {tag} {kind}`)
		end
		return list[tag]
	end

	local function enter(raw, tag)
		local peer = raw.peer
		local group = peer.tagged[tag]
		if not group then
			group = { list = {}, position = {} }
			peer.tagged[tag] = group
		end
		table.insert(group.list, raw)
		group.position[raw] = #group.list
		if peer.tagSignals.added[tag] then
			signals.fire(peer.tagSignals.added[tag], raw.instance)
		end
	end

	local function leave(raw, tag)
		local peer = raw.peer
		local group = peer.tagged[tag]
		local position = group.position[raw]
		local last = table.remove(group.list)
		if last ~= raw then
			group.list[position] = last
			group.position[last] = position
		end
		group.position[raw] = nil
		if peer.tagSignals.removed[tag] then
			signals.fire(peer.tagSignals.removed[tag], raw.instance)
		end
	end

	engine.onPeer(function(peer)
		peer.tagged = {}
		peer.tagSignals = { added = {}, removed = {} }
	end)
	engine.onEnterGame("Instance", function(_, self)
		local raw = self[RAW]
		for _, tag in raw.tags or {} do
			enter(raw, tag)
		end
	end)
	engine.onLeaveGame("Instance", function(_, self)
		local raw = self[RAW]
		for _, tag in raw.tags or {} do
			leave(raw, tag)
		end
	end)

	function Instances.addTag(raw, tag)
		local tags = raw.tags or {}
		raw.tags = tags
		if table.find(tags, tag) then
			return
		end
		table.insert(tags, tag)
		if raw.inGame then
			enter(raw, tag)
		end
		if raw.scope then
			engine.replication.tagChanged(raw, tag, true)
		end
	end

	function Instances.removeTag(raw, tag)
		local index = if raw.tags then table.find(raw.tags, tag) else nil
		if not index then
			return
		end
		table.remove(raw.tags, index)
		if raw.inGame then
			leave(raw, tag)
		end
		if raw.scope then
			engine.replication.tagChanged(raw, tag, false)
		end
	end

	local function hasTag(raw, tag)
		return raw.tags ~= nil and table.find(raw.tags, tag) ~= nil
	end

	engine.methods("Instance", {
		AddTag = function(_, self, tag)
			if tag == "" then
				fail("Tag names cannot be empty")
			end
			Instances.addTag(self[RAW], tag)
		end,
		RemoveTag = function(_, self, tag)
			Instances.removeTag(self[RAW], tag)
		end,
		HasTag = function(_, self, tag)
			return hasTag(self[RAW], tag)
		end,
		GetTags = function(_, self)
			return table.clone(self[RAW].tags or {})
		end,
	})

	engine.methods("CollectionService", {
		AddTag = function(_, _, instance, tag)
			Instances.addTag(instance[RAW], tag)
		end,
		RemoveTag = function(_, _, instance, tag)
			Instances.removeTag(instance[RAW], tag)
		end,
		HasTag = function(_, _, instance, tag)
			return hasTag(instance[RAW], tag)
		end,
		GetTags = function(_, _, instance)
			return table.clone(instance[RAW].tags or {})
		end,
		GetTagged = function(peer, _, tag)
			local group = peer.tagged[tag]
			return if group then toInstances(group.list) else {}
		end,
		GetAllTags = function(peer)
			local all = {}
			for tag, group in peer.tagged do
				if group.list[1] then
					table.insert(all, tag)
				end
			end
			table.sort(all)
			return all
		end,
		GetInstanceAddedSignal = function(peer, _, tag)
			return tagSignal(peer, "added", tag).object
		end,
		GetInstanceRemovedSignal = function(peer, _, tag)
			return tagSignal(peer, "removed", tag).object
		end,
	})
end
