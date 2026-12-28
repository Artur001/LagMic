--!strict
--[[
	Runs engine-free ModuleScripts straight from the source tree.

		local load = Modules.mount("src/shared", "Shared")
		local BallSim = load("Physics/BallSim")

	Inside the modules, require(script.Parent.X) works as it does in Roblox. Anything that needs
	Instances or services belongs in the full simulator (sim/lib/engine.luau) instead.
]]

local Vector3 = (host.compile(host.readFile("sim/lib/vector3.luau"), "=vector3"))()

local Modules = {}

local nodeMeta = {}
nodeMeta.__index = function(node, key)
	local child = rawget(node, "children")[key]
	if child then
		return child
	end
	error(`{key} is not a valid member of ModuleScript/Folder "{rawget(node, "Name")}"`, 2)
end

local function newNode(name, parent, path)
	local node
	node = setmetatable({
		Name = name,
		Parent = parent,
		children = {},
		path = path,
		FindFirstChild = function(_, childName)
			return node.children[childName]
		end,
		WaitForChild = function(_, childName)
			return node.children[childName] or error(`no child {childName}`)
		end,
	}, nodeMeta)
	return node
end

local function scan(dir, name, parent)
	local initPath = `{dir}/init.luau`
	local node = newNode(name, parent, if host.exists(initPath) then initPath else nil)
	for _, entry in host.listDir(dir) do
		local full = `{dir}/{entry}`
		if host.isDir(full) then
			node.children[entry] = scan(full, entry, node)
		else
			local base = string.match(entry, "^(.+)%.luau$")
			if
				base
				and base ~= "init"
				and not string.match(base, "%.server$")
				and not string.match(base, "%.client$")
			then
				node.children[base] = newNode(base, node, full)
			end
		end
	end
	return node
end

function Modules.mount(dir, name, extraGlobals)
	local root = scan(dir, name, nil)
	local cache = {}

	local function requireNode(node)
		local cached = cache[node]
		if cached then
			if cached.loading then
				error(`cyclic require of {node.Name}`)
			end
			return cached.value
		end
		if not node.path then
			error(`{node.Name} is a folder, not a module`)
		end
		local slot = { loading = true, value = nil }
		cache[node] = slot

		local env = {}
		for key, value in getfenv(0) :: any do
			env[key] = value
		end
		for _, key in
			{
				"assert",
				"error",
				"getmetatable",
				"ipairs",
				"next",
				"pairs",
				"pcall",
				"print",
				"rawequal",
				"rawget",
				"rawlen",
				"rawset",
				"select",
				"setmetatable",
				"tonumber",
				"tostring",
				"type",
				"typeof",
				"unpack",
				"xpcall",
				"bit32",
				"buffer",
				"coroutine",
				"debug",
				"math",
				"os",
				"string",
				"table",
				"utf8",
				"vector",
			}
		do
			env[key] = (getfenv(0) :: any)[key]
		end
		env.Vector3 = Vector3
		env.script = node
		env.require = requireNode
		env.host = nil
		for key, value in extraGlobals or {} do
			env[key] = value
		end
		host.markSafeEnv(env)

		local source = host.readFile(node.path)
		local native = string.find(source, "^%s*%-%-!native") ~= nil
			or string.find(source, "\n%-%-!native") ~= nil
		local chunk, err =
			host.compile(source, `={node.path}`, env, { native = native, overrideTypeof = false })
		if not chunk then
			error(err, 0)
		end
		slot.value = chunk()
		slot.loading = false
		return slot.value
	end

	return function(path)
		local node = root
		for part in string.gmatch(path, "[^/]+") do
			node = node.children[part] or error(`no module {path} in {dir}`)
		end
		return requireNode(node)
	end,
		root
end

Modules.Vector3 = Vector3

return Modules
