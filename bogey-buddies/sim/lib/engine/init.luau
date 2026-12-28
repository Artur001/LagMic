--!strict
--[[
	Entry point of the simulated Roblox engine: Engine.launch(options) -> session. See sim/README.md.

	The API database and the value types are loaded once per process. Everything else is created anew by every launch, so
	sessions cannot influence each other.
]]

local ROOT = "sim/lib/engine/"
local API_PATH = "sim/data/api.json"

local function load(path)
	local source = host.readFile(ROOT .. path)
	return assert(host.compile(source, `=[engine]{path}`, nil, { native = true }))()
end

local api = host.jsonDecode(host.readFile(API_PATH))
local datatypes = load("core/datatypes.luau")
datatypes.setup(api)

local included = {}
local function include(path)
	if included[path] == nil then
		included[path] = load(path)
	end
	return included[path]
end

local Engine = {}

local function loadFolder(engine, folder)
	if not host.isDir(ROOT .. folder) then
		return
	end
	for _, name in host.listDir(ROOT .. folder) do
		if string.sub(name, -5) == ".luau" then
			include(`{folder}/{name}`)(engine)
		end
	end
end

function Engine.launch(options)
	options = table.clone(options or {})
	options.latency = options.latency or 0.05
	options.jitter = options.jitter or 0

	local engine = {
		datatypes = datatypes,
		Enum = datatypes.Enum,
		object = datatypes.object,
		fail = include("core/errors.luau").fail,
		include = include,
		apiVersion = api.version,
	} :: any
	local session = include("core/session.luau")(engine, options)
	local scheduler = include("core/scheduler.luau")(engine)
	local signals = include("core/signals.luau")(engine, scheduler)
	local types = include("core/types.luau")(engine)
	local Instances = include("core/instances.luau")(engine, api, types, signals)
	engine.scheduler = scheduler
	engine.encoding = include("core/encoding.luau")
	engine.network = include("core/network.luau")(engine, scheduler, options)
	engine.replication = include("core/replication.luau")(engine, Instances)
	engine.scripts = include("core/scripts.luau")(engine, Instances, scheduler)
	engine.runService = include("core/runservice.luau")(engine, Instances, options)
	include("core/objects.luau")(engine, Instances, signals, scheduler, types)
	local dataModel = include("core/datamodel.luau")(engine, Instances, options)
	engine.remotes = include("core/remotes.luau")(engine, Instances, scheduler, signals)
	engine.players = include("core/players.luau")(engine, Instances, options)
	local space = include("core/space.luau")(engine)
	local parts = include("core/parts.luau")(engine, Instances, space)
	local models = include("core/models.luau")(engine, Instances, parts)
	engine.characters = include("core/characters.luau")(engine, Instances, parts, models)
	engine.camera = include("core/camera.luau")(engine, Instances)
	local terrain = include("core/terrain.luau")(engine, Instances)
	include("core/world.luau")(engine, Instances, parts, terrain, space)
	include("core/tweens.luau")(engine, Instances)
	include("core/common.luau")(engine, Instances)

	-- engine.signal(peer, name) -> signal for scripts, function that fires it
	function engine.signal(peer, name)
		local signal = signals.new(peer, name)
		return signal.object, function(...)
			signals.fire(signal, ...)
		end
	end

	loadFolder(engine, "services")
	loadFolder(engine, "gui")

	session:newPeer("server", true, { name = "server" })
	local place = options.place
	if type(place) == "string" then
		place = host.jsonDecode(host.readFile(place))
	end
	dataModel.load(session.server, place or {})
	return session
end

return Engine
