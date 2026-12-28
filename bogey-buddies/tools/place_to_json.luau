--!strict
--[[
	Turns a built place file into the JSON that the simulated engine loads (the format is described in sim/README.md).
	Usage: lune run tools/place_to_json.luau build/place.rbxl build/place.json

	Only properties that scripts can read are kept, and only where they differ from the default. A property that scripts
	know (sim/data/api.json) but this Lune version does not is lost: it is newer than Lune's own database.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any
local serde = require("@lune/serde")

local input, output = process.args[1], process.args[2]
if not input or not output then
	error("usage: lune run tools/place_to_json.luau place.rbxl place.json", 0)
end

local api = serde.decode("json", fs.readFile("sim/data/api.json"))

-- Properties that only show another one in a different way.
local VIEWS = {
	Parent = true,
	Name = true,
	ClassName = true,
	Position = true,
	Orientation = true,
	Rotation = true,
	BrickColor = true,
	Font = true,
}
-- Where the views above are properties in their own right.
local HAS_OWN = {
	GuiObject = { "Position", "Rotation" },
	Decal = { "Rotation" },
	UIGradient = { "Rotation" },
	ParticleEmitter = { "Rotation" },
}
-- Values that files keep under a name scripts do not know: name in the file, name for scripts.
local STORED_AS = {
	Model = { WorldPivotData = "WorldPivot" },
	TriangleMeshPart = { InitialSize = "MeshSize" },
}

-- ------------------------------------------------------------ values

-- The shortest number that is the same 32-bit float.
local function short(value: number): any
	if value ~= value or value == math.huge or value == -math.huge then
		return { "number", tostring(value) }
	elseif value % 1 == 0 then
		return value
	end
	for digits = 1, 9 do
		local rounded = tonumber(string.format(`%.{digits}g`, value)) :: number
		if vector.create(rounded, 0, 0) == vector.create(value, 0, 0) then
			return rounded
		end
	end
	return value
end

local function numbers(typeName: string, ...: number): { any }
	local out: { any } = { typeName, ... }
	for index = 2, #out do
		out[index] = short(out[index])
	end
	return out
end

local function bits(value: any, names: { string }): number
	local mask = 0
	for index, name in names do
		if value[name] then
			mask += 2 ^ (index - 1)
		end
	end
	return mask
end

local referenced: { [any]: number } = {}
local referenceCount = 0

local encoders: { [string]: (any) -> any } = {
	string = function(value)
		return value
	end,
	boolean = function(value)
		return value
	end,
	number = short,
	EnumItem = function(value)
		return { "Enum", value.Value }
	end,
	Instance = function(value)
		if not referenced[value] then
			referenceCount += 1
			referenced[value] = referenceCount
		end
		return { "Ref", referenced[value] }
	end,
	Vector3 = function(value)
		return numbers("Vector3", value.X, value.Y, value.Z)
	end,
	Vector2 = function(value)
		return numbers("Vector2", value.X, value.Y)
	end,
	CFrame = function(value)
		return numbers("CFrame", value:GetComponents())
	end,
	Color3 = function(value)
		return numbers("Color3", value.R, value.G, value.B)
	end,
	BrickColor = function(value)
		return { "BrickColor", value.Number }
	end,
	UDim = function(value)
		return numbers("UDim", value.Scale, value.Offset)
	end,
	UDim2 = function(value)
		return numbers("UDim2", value.X.Scale, value.X.Offset, value.Y.Scale, value.Y.Offset)
	end,
	Rect = function(value)
		return numbers("Rect", value.Min.X, value.Min.Y, value.Max.X, value.Max.Y)
	end,
	NumberRange = function(value)
		return numbers("NumberRange", value.Min, value.Max)
	end,
	NumberSequence = function(value)
		local out = {}
		for _, keypoint in value.Keypoints do
			table.insert(out, keypoint.Time)
			table.insert(out, keypoint.Value)
			table.insert(out, keypoint.Envelope)
		end
		return numbers("NumberSequence", table.unpack(out))
	end,
	ColorSequence = function(value)
		local out = {}
		for _, keypoint in value.Keypoints do
			table.insert(out, keypoint.Time)
			table.insert(out, keypoint.Value.R)
			table.insert(out, keypoint.Value.G)
			table.insert(out, keypoint.Value.B)
		end
		return numbers("ColorSequence", table.unpack(out))
	end,
	Ray = function(value)
		local origin, direction = value.Origin, value.Direction
		return numbers("Ray", origin.X, origin.Y, origin.Z, direction.X, direction.Y, direction.Z)
	end,
	Vector3int16 = function(value)
		return numbers("Vector3int16", value.X, value.Y, value.Z)
	end,
	Vector2int16 = function(value)
		return numbers("Vector2int16", value.X, value.Y)
	end,
	Font = function(value)
		return { "Font", value.Family, value.Weight.Name, value.Style.Name }
	end,
	Content = function(value)
		return if value.Uri then { "Content", value.Uri } else { "Content" }
	end,
	PhysicalProperties = function(value)
		return numbers(
			"PhysicalProperties",
			value.Density,
			value.Friction,
			value.Elasticity,
			value.FrictionWeight,
			value.ElasticityWeight
		)
	end,
	Faces = function(value)
		return { "Faces", bits(value, { "Right", "Top", "Back", "Left", "Bottom", "Front" }) }
	end,
	Axes = function(value)
		return { "Axes", bits(value, { "X", "Y", "Z" }) }
	end,
}

local function encode(value: any, what: string): any
	local encoder = encoders[typeof(value)]
	if not encoder then
		error(`{what} is a {typeof(value)}, which this tool cannot convert`, 0)
	end
	return encoder(value)
end

-- Files store 32-bit floats, and there is more than one way to write such a number.
local function same(a: any, b: any): boolean
	if type(a) == "number" and type(b) == "number" then
		return a == b or vector.create(a, 0, 0) == vector.create(b, 0, 0)
	elseif type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	elseif #a ~= #b then
		return false
	end
	for index, item in a do
		if not same(item, b[index]) then
			return false
		end
	end
	return true
end

-- ------------------------------------------------------------ classes

type Property = { name: string, storedAs: string, default: any }

local function read(instance: any, name: string): (boolean, any)
	return pcall(function()
		return instance[name]
	end)
end

local propertiesOf: { [string]: { Property } } = {}

local function findProperties(className: string): { Property }
	if not api.classes[className] then
		error(`class {className} is not in sim/data/api.json; is the file older than the place?`, 0)
	end
	local ancestors = {}
	local current = className
	while api.classes[current] do
		table.insert(ancestors, 1, current)
		current = api.classes[current].s
	end
	local defaults, storedAs, views = {}, {}, table.clone(VIEWS)
	for _, ancestor in ancestors do
		for name, value in api.classes[ancestor].d or {} do
			defaults[name] = value
		end
		for stored, name in STORED_AS[ancestor] or {} do
			storedAs[name] = stored
		end
		for _, name in HAS_OWN[ancestor] or {} do
			views[name] = nil
		end
	end
	local sample = roblox.Instance.new(className)
	local found = {}
	for _, ancestor in ancestors do
		for name, info in api.classes[ancestor].p or {} do
			local flags, alias = info[2] or "", info[5]
			local isOldSpelling = alias ~= nil and string.find(flags, "d", 1, true) ~= nil
			if views[name] or isOldSpelling then
				continue
			end
			local stored = storedAs[name] or name
			local ok, problem = read(sample, stored)
			if ok or string.find(tostring(problem), "missing default value", 1, true) then
				table.insert(found, { name = name, storedAs = stored, default = defaults[name] })
			end
		end
	end
	return found
end

-- ------------------------------------------------------------ instances

local nodeOf: { [any]: any } = {}
local count = 0

local function convert(instance: any): any
	local className = instance.ClassName
	local properties = propertiesOf[className]
	if not properties then
		properties = findProperties(className)
		propertiesOf[className] = properties
	end
	count += 1
	local node: any = { c = className }
	nodeOf[instance] = node
	if instance.Name ~= className then
		node.n = instance.Name
	end
	local values = {}
	for _, property in properties do
		local ok, value = read(instance, property.storedAs)
		if
			ok
			and value ~= nil
			and typeof(value) ~= "UniqueId"
			and typeof(value) ~= "SecurityCapabilities"
		then
			local encoded = encode(value, `{className}.{property.name}`)
			if not same(encoded, property.default) then
				values[property.name] = encoded
			end
		end
	end
	if next(values) then
		node.p = values
	end
	local attributes = {}
	for name, value in instance:GetAttributes() do
		attributes[name] = if typeof(value) == "EnumItem"
			then { "EnumItem", tostring(value.EnumType), value.Value }
			else encode(value, `attribute {name}`)
	end
	if next(attributes) then
		node.a = attributes
	end
	local tags = instance:GetTags()
	if #tags > 0 then
		node.t = tags
	end
	local children = instance:GetChildren()
	if #children > 0 then
		local list = table.create(#children)
		for index, child in children do
			list[index] = convert(child)
		end
		node.k = list
	end
	return node
end

local root = convert(roblox.deserializePlace(fs.readFile(input)))
for instance, id in referenced do
	local node = nodeOf[instance]
	if node then
		node.id = id
	end
end
fs.writeFile(output, serde.encode("json", root))
print(`{output}: {count} instances`)
