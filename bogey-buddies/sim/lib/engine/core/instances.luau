--!strict
--[[
	Instances: storage, property access, the tree, and the registry other files use to give classes behaviour.

	Scripts hold an empty userdata. Its metatable is the `raw` record of the instance (see sim/README.md); the record's
	`__index` is a plain table, the "view". Whatever is in the view is read without running any code, which keeps property
	reads fast. A miss ends up in readMember(), which knows the class and puts plain values into the view.
	Properties with a getter never enter the view.
]]

return function(engine, api, types, signals)
	local Instances = {}
	local fail = engine.fail
	local fire = signals.fire
	local userdata = host.userdata
	local RAW = "\0raw"

	-- Script-facing properties that are stored under another name in place files. The API dump calls them "not
	-- replicated", but the engine does send the value.
	local REPLICATED_ANYWAY = {
		BasePart = { "CFrame", "Color", "Size", "CollisionGroup", "MaterialVariant" },
		Part = { "Shape" },
		Humanoid = { "Health" },
		Fire = { "Heat", "Size" },
		Smoke = { "Opacity", "RiseVelocity", "Size" },
		Sound = { "Playing", "PlaybackSpeed", "TimePosition" },
		VideoFrame = { "Playing", "TimePosition" },
		Model = { "WorldPivot" },
		WeldConstraint = { "Enabled", "Part0", "Part1" },
		DoubleConstrainedValue = { "Value" },
		IntConstrainedValue = { "Value" },
		TrussPart = { "Style" },
	}

	-- ------------------------------------------------------------ registry

	local behaviours = {} -- class name -> what was registered for exactly this class
	local classes = {} -- class name -> class record, built on first use

	-- What can be registered for the members of a class: { key in the API database, what error messages call it }.
	local SECTIONS = {
		methods = { "m", "method" },
		directMethods = { "m", "method" },
		getters = { "p", "property" },
		setters = { "p", "property" },
		derived = { "p", "property" },
		writers = { "p", "property" },
		callbacks = { "c", "callback" },
		connected = { "e", "event" },
	}

	local function behaviourOf(className)
		if not api.classes[className] then
			error(`rosim: there is no class {className} in the Roblox API`, 3)
		end
		if classes[className] then
			error(`rosim: {className} is already in use, register its behaviour while the engine loads`, 3)
		end
		local behaviour = behaviours[className]
		if not behaviour then
			behaviour = { hooks = {} }
			for section in SECTIONS do
				behaviour[section] = {}
			end
			behaviours[className] = behaviour
		end
		return behaviour
	end

	local function isKnown(className, dumpKey, name)
		local info = api.classes[className]
		while info do
			if info[dumpKey] and info[dumpKey][name] then
				return true
			end
			info = api.classes[info.s]
		end
		return false
	end

	local function register(section)
		local dumpKey, what = SECTIONS[section][1], SECTIONS[section][2]
		return function(className, functions)
			local target = behaviourOf(className)[section]
			for name, callback in functions do
				if not isKnown(className, dumpKey, name) then
					error(`rosim: {className} has no {what} {name} in the Roblox API`, 2)
				end
				target[name] = callback
			end
		end
	end

	engine.methods = register("methods")
	engine.getters = register("getters")
	engine.setters = register("setters")
	engine.callbacks = register("callbacks")
	-- The rest is for the core, where speed matters or a property is another view of the same value:
	-- methods that receive exactly what the script passed (self, ...) and check it themselves,
	engine.directMethods = register("directMethods")
	-- derived(raw) computes a value that is remembered until Instances.touch() or a write forgets it,
	engine.derived = register("derived")
	-- writers(raw, value) replace storing: value already has the right type,
	engine.writers = register("writers")
	-- connected(peer, self) runs when a script connects to an event.
	engine.connected = register("connected")

	local function registerHook(name)
		return function(className, callback)
			local hooks = behaviourOf(className).hooks
			hooks[name] = hooks[name] or {}
			table.insert(hooks[name], callback)
		end
	end
	engine.onCreate = registerHook("onCreate")
	engine.onChanged = registerHook("onChanged")
	engine.onDestroy = registerHook("onDestroy")
	engine.onEnterGame = registerHook("onEnterGame") -- became a descendant of the DataModel
	engine.onLeaveGame = registerHook("onLeaveGame")
	engine.onEnterWorld = registerHook("onEnterWorld") -- became a descendant of Workspace
	engine.onLeaveWorld = registerHook("onLeaveWorld")

	local HOOKS =
		{ "onCreate", "onChanged", "onDestroy", "onEnterGame", "onLeaveGame", "onEnterWorld", "onLeaveWorld" }

	-- ------------------------------------------------------------ classes

	local function selfError(name)
		fail(`Expected ':' not '.' calling member function {name}`)
	end

	-- Wraps an implementation: finds the peer, checks and converts the arguments.
	local function makeMethod(name, implementation, parameters)
		local checks = {}
		for position, parameter in parameters or {} do
			if parameter[2] == "Tuple" then
				break
			end
			checks[position] = types.parameter(position, parameter)
		end
		local count = #checks
		local first, second = checks[1], checks[2]
		if count == 0 then
			return function(self, ...)
				if typeof(self) ~= "Instance" then
					selfError(name)
				end
				return implementation(self[RAW].peer, self, ...)
			end
		elseif count == 1 then
			return function(self, a, ...)
				if typeof(self) ~= "Instance" then
					selfError(name)
				end
				return implementation(self[RAW].peer, self, first(a), ...)
			end
		elseif count == 2 then
			return function(self, a, b, ...)
				if typeof(self) ~= "Instance" then
					selfError(name)
				end
				return implementation(self[RAW].peer, self, first(a), second(b), ...)
			end
		end
		return function(self, ...)
			if typeof(self) ~= "Instance" then
				selfError(name)
			end
			local given = select("#", ...)
			local arguments = { ... }
			for position = 1, count do
				arguments[position] = checks[position](arguments[position])
			end
			return implementation(self[RAW].peer, self, unpack(arguments, 1, math.max(given, count)))
		end
	end

	local function newMember(className, kind, name, info)
		if kind == "property" then
			local code, flags = info[1], info[2] or ""
			local writeCapability = if info[3] ~= "" then info[3] else nil
			local readCapability = if info[4] ~= "" then info[4] else nil
			return {
				kind = kind,
				name = name,
				owner = className,
				type = code,
				convert = types.converter(code),
				nullable = string.sub(code, 1, 1) == "@"
					or string.sub(code, -1) == "?"
					or code == "PhysicalProperties",
				readOnly = string.find(flags, "r", 1, true) ~= nil,
				writeCapability = writeCapability,
				readCapability = readCapability,
				replicated = string.find(flags, "n", 1, true) == nil
					or (
						REPLICATED_ANYWAY[className] ~= nil
						and table.find(REPLICATED_ANYWAY[className], name) ~= nil
					),
				alias = info[5],
			}
		elseif kind == "method" then
			return {
				kind = kind,
				name = name,
				owner = className,
				parameters = info[2],
				capability = if info[4] ~= "" then info[4] else nil,
				alias = info[5],
			}
		end
		return {
			kind = kind,
			name = name,
			owner = className,
			capability = if info[2] ~= "" then info[2] else nil,
			alias = info[3],
		}
	end

	local function extended(list, more)
		if not more then
			return list
		end
		local out = if list then table.clone(list) else {}
		table.move(more, 1, #more, #out + 1, out)
		return out
	end

	local readMember, writeMember
	local viewMeta = {} -- filled in below

	local function buildClass(className)
		local info = api.classes[className]
		if not info then
			return nil
		end
		local parent = if api.classes[info.s] then Instances.classOf(info.s) else nil
		local tags = info.t or ""
		local members = if parent then table.clone(parent.members) else {}
		local class = {
			name = className,
			parent = parent,
			members = members,
			ancestors = if parent then table.clone(parent.ancestors) else {},
			defaults = if parent then table.clone(parent.defaults) else {},
			hooked = if parent then table.clone(parent.hooked) else {}, -- properties with a setter
			creatable = not string.find(tags, "N", 1, true),
			service = string.find(tags, "S", 1, true) ~= nil,
			replicated = not string.find(tags, "R", 1, true),
		}
		class.ancestors[className] = true
		for kind, key in { property = "p", method = "m", event = "e", callback = "c" } do
			for name, memberInfo in info[key] or {} do
				members[name] = newMember(className, kind, name, memberInfo)
			end
		end
		for name, value in info.d or {} do
			local member = members[name]
			if member and member.kind == "property" then
				class.defaults[name] = engine.datatypes.decode(value, member.type)
			end
		end
		for name in info.p or {} do
			if class.defaults[name] == nil then
				class.defaults[name] = types.zero(members[name].type)
			end
		end
		class.defaults.Name = className
		class.defaults.ClassName = className

		local behaviour = behaviours[className]
		if behaviour then
			local function own(name)
				local member = members[name]
				if member.owner ~= className then
					member = table.clone(member)
					member.owner = className
					member.call = nil
					members[name] = member
				end
				return member
			end
			for name, implementation in behaviour.methods do
				local member = own(name)
				member.call = makeMethod(name, implementation, member.parameters)
			end
			for name, implementation in behaviour.directMethods do
				own(name).call = implementation
			end
			for name, getter in behaviour.getters do
				own(name).get = getter
			end
			for name, derive in behaviour.derived do
				own(name).derive = derive
			end
			for name, writer in behaviour.writers do
				own(name).write = writer
			end
			for name, setter in behaviour.setters do
				own(name).set = setter
				class.hooked[name] = true
			end
			for name, assigned in behaviour.callbacks do
				own(name).assigned = assigned
			end
			for name, connected in behaviour.connected do
				own(name).connected = connected
			end
		end
		for name in info.m or {} do
			local member = members[name]
			local target = if member.alias then members[member.alias] else nil
			if not member.call and target and target.kind == "method" then
				member.call = target.call -- deprecated spelling, e.g. :clone()
			end
		end
		for _, hook in HOOKS do
			class[hook] = extended(
				if parent then parent[hook] else nil,
				if behaviour then behaviour.hooks[hook] else nil
			)
		end
		class.changedPassesValue = class.ancestors.ValueBase == true
		class.propsMeta = { __index = class.defaults }
		class.template = {
			__newindex = writeMember,
			__type = "Instance",
			__metatable = "The metatable is locked",
			__tostring = function(self)
				return self[RAW].name
			end,
			className = className,
			class = class,
		}
		return class
	end

	function Instances.classOf(className)
		local class = classes[className]
		if not class then
			class = buildClass(className)
			classes[className] = class
		end
		return class
	end

	-- ------------------------------------------------------------ creation

	local nextLocalId = 0

	function Instances.create(peer, className)
		local class = classes[className] or Instances.classOf(className)
		if not class then
			error(`rosim: there is no class {className} in the Roblox API`, 2)
		end
		nextLocalId += 1
		local raw = table.clone(class.template)
		local view = setmetatable({ [RAW] = raw, Name = className, ClassName = className }, viewMeta)
		raw.__index = view
		raw.view = view
		raw.name = className
		raw.peer = peer
		raw.localId = nextLocalId
		raw.props = setmetatable({}, class.propsMeta)
		raw.children = {}
		raw.destroyed = false
		raw.inGame = false
		raw.inWorld = false
		raw.instance = userdata(raw)
		if class.onCreate then
			for _, hook in class.onCreate do
				hook(peer, raw.instance)
			end
		end
		return raw
	end

	-- ------------------------------------------------------------ names and paths

	function Instances.fullName(raw)
		local parts = { raw.name }
		local current = raw.parent
		while current and current.className ~= "DataModel" do
			table.insert(parts, 1, current.name)
			current = current.parent
		end
		return table.concat(parts, ".")
	end
	local fullName = Instances.fullName

	local INDEX_FROM = 12 -- children from which a name index pays off

	function Instances.findChild(raw, name)
		local children = raw.children
		local index = raw.nameIndex
		if index then
			return index[name]
		end
		if #children < INDEX_FROM then
			for _, child in children do
				if child.name == name then
					return child
				end
			end
			return nil
		end
		index = {}
		for _, child in children do
			if index[child.name] == nil then
				index[child.name] = child
			end
		end
		raw.nameIndex = index
		return index[name]
	end
	local findChild = Instances.findChild

	local function notAMember(raw, key)
		fail(`{tostring(key)} is not a valid member of {raw.className} "{fullName(raw)}"`)
	end

	-- ------------------------------------------------------------ signals of an instance

	-- The signal record of an event member, created on first use.
	local function eventSignal(raw, name)
		local events = raw.events
		if not events then
			events = {}
			raw.events = events
		end
		local signal = events[name]
		if not signal then
			signal = signals.new(raw.peer, `{raw.className}.{name}`)
			signal.dead = raw.destroyed
			events[name] = signal
			local hook = raw.class.members[name].connected
			if hook then
				signal.onConnect = function()
					hook(raw.peer, raw.instance)
				end
			end
		end
		return signal
	end
	Instances.eventSignal = eventSignal

	-- Signals for one property ("property") or one attribute ("attribute").
	function Instances.namedSignal(raw, section, name)
		local key = section .. "Signals"
		local list = raw[key]
		if not list then
			list = {}
			raw[key] = list
		end
		local signal = list[name]
		if not signal then
			signal = signals.new(raw.peer, `{raw.className}.{name} changed`)
			signal.dead = raw.destroyed
			list[name] = signal
		end
		return signal
	end

	-- Raw version of engine.fire: costs next to nothing when nobody listens.
	local function fireRaw(raw, name, ...)
		local events = raw.events
		if events then
			local signal = events[name]
			if signal then
				fire(signal, ...)
			end
		end
	end
	Instances.fire = fireRaw

	function engine.fire(instance, name, ...)
		local raw = instance[RAW]
		local member = raw.class.members[name]
		if not member or member.kind ~= "event" then
			error(`rosim: {raw.className} has no event {name} in the Roblox API`, 2)
		end
		fireRaw(raw, name, ...)
	end

	-- ------------------------------------------------------------ change notification

	-- Tells everybody interested that a property has a new value. `replicate`: the server sends it to the clients.
	local function changed(raw, name, replicate)
		local class = raw.class
		if class.onChanged then
			for _, hook in class.onChanged do
				hook(raw.peer, raw.instance, name)
			end
		end
		local propertySignals = raw.propertySignals
		if propertySignals and propertySignals[name] then
			fire(propertySignals[name])
		end
		local events = raw.events
		if events and events.Changed then
			if not class.changedPassesValue then
				fire(events.Changed, name)
			elseif name == "Value" then
				fire(events.Changed, raw.props.Value)
			end
		end
		if replicate and raw.scope then
			engine.replication.propertyChanged(raw, name)
		end
	end
	Instances.changed = changed

	-- Stores a value that already has the right type.
	local function store(raw, member, value)
		local name = member.name
		local props = raw.props
		local old = props[name]
		if old == value then
			return
		end
		props[name] = value
		if not member.get then
			raw.view[name] = value
		end
		if member.set then
			member.set(raw.peer, raw.instance, value, old)
		end
		changed(raw, name, member.replicated)
	end
	Instances.store = store

	-- Writes a property as the engine; the value already has the right type.
	function Instances.write(raw, name, value)
		local member = raw.class.members[name]
		if member.write then
			member.write(raw, value)
		else
			store(raw, member, value)
		end
	end

	-- Forgets a value that a getter computed or that depends on another property.
	function Instances.touch(raw, name)
		raw.view[name] = nil
		changed(raw, name, false)
	end

	-- ------------------------------------------------------------ reading

	function readMember(view, key)
		local raw = rawget(view, RAW)
		local member = raw.class.members[key]
		if member then
			local kind = member.kind
			if kind == "property" then
				if member.readCapability then
					fail(
						`The current thread cannot access '{key}' (lacking capability {member.readCapability})`
					)
				end
				if member.get then
					return member.get(raw.peer, raw.instance)
				end
				if member.derive then
					local value = member.derive(raw)
					view[key] = value
					return value
				end
				local alias = member.alias
				if alias then
					local target = raw.class.members[alias]
					if target and target.type == member.type then
						return raw.instance[alias]
					end
				end
				local value = raw.props[key]
				if value ~= nil then
					view[key] = value
				end
				return value
			elseif kind == "method" then
				if member.capability then
					fail(`The current thread cannot call '{key}' (lacking capability {member.capability})`)
				end
				local call = member.call
				if not call then
					call = function()
						fail(`{raw.className}:{key} is not implemented in rosim`)
					end
				end
				view[key] = call
				return call
			elseif kind == "event" then
				if member.capability then
					fail(`The current thread cannot access '{key}' (lacking capability {member.capability})`)
				end
				local alias = member.alias
				if alias and raw.class.members[alias] and raw.class.members[alias].kind == "event" then
					key = alias
				end
				local signal = eventSignal(raw, key).object
				view[key] = signal
				return signal
			end
			fail(
				`{key} is a callback member of {raw.className}; you can only set the callback value, get is not available`
			)
		end
		if type(key) == "string" then
			local child = findChild(raw, key)
			if child then
				return child.instance
			end
		end
		return notAMember(raw, key)
	end
	viewMeta.__index = readMember

	-- ------------------------------------------------------------ writing

	local function assignCallback(raw, member, value)
		if member.capability then
			fail(`The current thread cannot write '{member.name}' (lacking capability {member.capability})`)
		end
		if value ~= nil and type(value) ~= "function" then
			fail(`Unable to assign property {member.name}. function expected, got {typeof(value)}`)
		end
		local callbacks = raw.callbacks
		if not callbacks then
			callbacks = {}
			raw.callbacks = callbacks
		end
		callbacks[member.name] = value
		if member.assigned then
			member.assigned(raw.peer, raw.instance, value)
		end
	end

	local function convertForProperty(member, value)
		if value == nil then
			if member.nullable then
				return nil
			end
			fail(`Unable to assign property {member.name}. {types.describe(member.type)} expected, got nil`)
		end
		local converted, ok = member.convert(value)
		if not ok then
			fail(
				`Unable to assign property {member.name}. {types.describe(member.type)} expected, got {types.describeValue(
					value
				)}`
			)
		end
		return converted
	end

	function writeMember(self, key, value)
		local raw = self[RAW]
		local member = raw.class.members[key]
		if not member then
			notAMember(raw, key)
		end
		if member.kind ~= "property" then
			if member.kind == "callback" then
				return assignCallback(raw, member, value)
			end
			fail(
				`{key} is {if member.kind == "event" then "an event" else "a function"} of {raw.className} and cannot be assigned to`
			)
		end
		if member.readOnly then
			fail(`Unable to assign property {key}. Property is read only`)
		elseif member.writeCapability then
			fail(`The current thread cannot write '{key}' (lacking capability {member.writeCapability})`)
		end
		value = convertForProperty(member, value)
		if member.alias then
			local target = raw.class.members[member.alias]
			if target and target.type == member.type then
				member = target
			end
		end
		if member.write then
			return member.write(raw, value)
		end
		store(raw, member, value)
	end

	-- ------------------------------------------------------------ the tree

	local function descendants(raw, out)
		for _, child in raw.children do
			table.insert(out, child)
			if child.children[1] then
				descendants(child, out)
			end
		end
		return out
	end
	Instances.descendants = function(raw)
		return descendants(raw, {})
	end

	local function runHooks(raw, name)
		local hooks = raw.class[name]
		if hooks then
			for _, hook in hooks do
				hook(raw.peer, raw.instance)
			end
		end
	end

	-- Updates inGame (below the DataModel) and inWorld (below Workspace) of a whole subtree after it moved.
	local function settle(raw, inGame, inWorld)
		local wasInGame, wasInWorld = raw.inGame, raw.inWorld
		raw.inGame = inGame
		raw.inWorld = inWorld
		if inGame ~= wasInGame then
			runHooks(raw, if inGame then "onEnterGame" else "onLeaveGame")
		end
		if inWorld ~= wasInWorld then
			runHooks(raw, if inWorld then "onEnterWorld" else "onLeaveWorld")
		end
		if raw.children[1] then
			for _, child in table.clone(raw.children) do
				if child.parent == raw and (child.inGame ~= inGame or child.inWorld ~= inWorld) then
					settle(child, inGame, inWorld)
				end
			end
		end
	end

	local function fireToAncestors(start, name, raw)
		local list = nil
		local ancestor = start
		while ancestor do
			local events = ancestor.events
			local signal = if events then events[name] else nil
			if signal and signal.connections[1] then
				if not list then
					list = descendants(raw, { raw })
				end
				for _, item in list do
					fire(signal, item.instance)
				end
			end
			ancestor = ancestor.parent
		end
	end

	local function fireAncestry(raw, child, parent)
		fireRaw(raw, "AncestryChanged", child, parent)
		if raw.class.ancestors.BaseScript and raw.inGame then
			engine.scripts.consider(raw)
		end
		for _, item in raw.children do
			fireAncestry(item, child, parent)
		end
	end

	-- Moves an instance. No checks: use writeParent for anything a script asked for.
	local function setParent(raw, parent)
		local old = raw.parent
		if old == parent then
			return
		end
		local instance = raw.instance
		if old then
			fireToAncestors(old, "DescendantRemoving", raw)
			local siblings = old.children
			local index = if siblings[#siblings] == raw then #siblings else table.find(siblings, raw)
			table.remove(siblings, index)
			old.nameIndex = nil
			fireRaw(old, "ChildRemoved", instance)
		end
		raw.parent = parent
		local parentInstance = if parent then parent.instance else nil
		raw.view.Parent = parentInstance
		raw.props.Parent = parentInstance
		if parent then
			table.insert(parent.children, raw)
			local index = parent.nameIndex
			if index and index[raw.name] == nil then
				index[raw.name] = raw
			end
			fireRaw(parent, "ChildAdded", instance)
			fireToAncestors(parent, "DescendantAdded", raw)
			if parent.childWaiters then
				Instances.childAppeared(parent, raw)
			end
		end
		changed(raw, "Parent", false)

		if raw.scope or (parent and parent.scope) then
			engine.replication.moved(raw)
		end
		raw.peer.treeVersion += 1
		local inGame = parent ~= nil and parent.inGame
		local inWorld = inGame and (parent.inWorld or parent.className == "Workspace")
		if raw.inGame ~= inGame or raw.inWorld ~= inWorld then
			settle(raw, inGame, inWorld)
		end
		fireAncestry(raw, instance, parentInstance)
	end
	Instances.setParent = setParent

	-- Moves an instance the way scripts may; parent is a raw record or nil.
	local function writeParent(raw, parent)
		if raw.parent == parent then
			return
		end
		local newName = if parent then parent.name else "NULL"
		if raw.destroyed or raw.parentLocked then
			local current = if raw.parent then raw.parent.name else "NULL"
			fail(
				`The Parent property of {raw.name} is locked, current parent: {current}, new parent {newName}`
			)
		end
		if parent then
			if parent.peer ~= raw.peer then
				error(`rosim: {fullName(raw)} and its new parent belong to different machines`, 0)
			end
			if parent == raw then
				fail(`Attempt to set {raw.name} as its own parent`)
			end
			local ancestor = parent.parent
			while ancestor do
				if ancestor == raw then
					fail(
						`Attempt to set parent of {raw.name} to {newName} would result in circular reference`
					)
				end
				ancestor = ancestor.parent
			end
		end
		setParent(raw, parent)
	end
	Instances.writeParent = writeParent

	local function writeName(raw, value)
		if raw.name == value then
			return
		end
		raw.name = value
		raw.view.Name = value
		raw.props.Name = value
		local parent = raw.parent
		if parent then
			parent.nameIndex = nil
			if parent.childWaiters then
				Instances.childAppeared(parent, raw)
			end
		end
		changed(raw, "Name", true)
	end

	-- ------------------------------------------------------------ destroying

	local function kill(raw)
		for _, section in { "events", "propertySignals", "attributeSignals" } do
			for _, signal in raw[section] or {} do
				signals.kill(signal)
			end
		end
	end

	local function destroy(raw)
		if raw.destroyed then
			return
		end
		local hooks = raw.class.onDestroy
		if hooks then
			for _, hook in hooks do
				hook(raw.peer, raw.instance)
			end
		end
		fireRaw(raw, "Destroying")
		raw.destroyed = true
		setParent(raw, nil)
		for _, child in table.clone(raw.children) do
			destroy(child)
		end
		kill(raw)
	end
	Instances.destroy = destroy

	-- ------------------------------------------------------------ copying

	-- Runs the registered setters for values that were filled in directly (Clone, place files, replication).
	function Instances.applySetters(raw)
		local class = raw.class
		for name in class.hooked do
			local value = rawget(raw.props, name)
			if value ~= nil then
				class.members[name].set(raw.peer, raw.instance, value, class.defaults[name])
			end
		end
	end

	local function copy(raw, copies)
		if raw.props.Archivable == false then
			return nil
		end
		local new = Instances.create(raw.peer, raw.className)
		copies[raw.instance] = new
		for name, value in raw.props do
			if name ~= "Parent" then
				new.props[name] = value
			end
		end
		new.name = raw.name
		new.view.Name = raw.name
		if raw.attributes then
			new.attributes = table.clone(raw.attributes)
		end
		if raw.tags then
			new.tags = table.clone(raw.tags)
		end
		for _, child in raw.children do
			local childCopy = copy(child, copies)
			if childCopy then
				setParent(childCopy, new)
			end
		end
		return new
	end

	function Instances.clone(raw)
		local copies = {}
		local root = copy(raw, copies)
		if not root then
			return nil
		end
		for _, new in copies do
			for name, value in new.props do
				if typeof(value) == "Instance" and copies[value] then
					new.props[name] = copies[value].instance
				end
			end
			Instances.applySetters(new)
		end
		return root
	end

	-- ------------------------------------------------------------ for scripts

	-- Objects that scripts create are called like their class, with these exceptions.
	local USUAL_NAMES = {
		BindableEvent = "Event",
		BindableFunction = "Function",
		BlockMesh = "Mesh",
		SpecialMesh = "Mesh",
		TrussPart = "Truss",
		WedgePart = "Wedge",
	}
	for _, kind in
		{ "Bool", "BrickColor", "CFrame", "Color3", "Int", "Number", "Object", "Ray", "String", "Vector3" }
	do
		USUAL_NAMES[kind .. "Value"] = "Value"
	end

	-- Instance.new(className, parent)
	function Instances.scriptNew(peer, className, parent)
		if type(className) ~= "string" then
			fail(`invalid argument #1 to 'new' (string expected, got {typeof(className)})`)
		end
		local class = Instances.classOf(className)
		if not class or not class.creatable then
			fail(`Unable to create an Instance of type "{className}"`)
		end
		if parent ~= nil and typeof(parent) ~= "Instance" then
			fail(`invalid argument #2 to 'new' (Instance expected, got {typeof(parent)})`)
		end
		local raw = Instances.create(peer, className)
		local name = USUAL_NAMES[className]
		if name then
			raw.name = name
			raw.view.Name = name
		end
		if parent then
			writeParent(raw, parent[RAW])
		end
		return raw.instance
	end

	engine.writers("Instance", {
		Parent = function(raw, value)
			writeParent(raw, if value then value[RAW] else nil)
		end,
		Name = writeName,
	})

	-- ------------------------------------------------------------ for engine code

	function engine.raw(instance)
		return instance[RAW]
	end

	function engine.isA(instance, className)
		return typeof(instance) == "Instance" and instance[RAW].class.ancestors[className] == true
	end

	function engine.new(peer, className, parent)
		local raw = Instances.create(peer, className)
		if parent then
			writeParent(raw, parent[RAW])
		end
		return raw.instance
	end

	function engine.setInternal(instance, name, value)
		local raw = instance[RAW]
		local member = raw.class.members[name]
		if not member or member.kind ~= "property" then
			error(`rosim: {raw.className} has no property {name} in the Roblox API`, 2)
		end
		Instances.write(raw, name, convertForProperty(member, value))
	end

	return Instances
end
