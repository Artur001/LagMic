--!strict
--[[
	Value types that are not Instances. The hot ones (Vector3, CFrame, UDim2, ...) are native, see sim/host/datatypes.cpp;
	the rest are built here from empty userdata objects, so typeof() and type() answer like Roblox.
	This file runs once per process: values never change, so all peers and sessions can share them.

	decode() turns the JSON encoding of api.json and place files into values: plain JSON or { "Type", ... }.
]]

host.installVector3()

local native = host.datatypes
local Vector3, Vector2, CFrame, Color3 = native.Vector3, native.Vector2, native.CFrame, native.Color3
local LOCKED = "The metatable is locked"

local Datatypes = {}
for name, library in native do
	Datatypes[name] = library
end

-- ------------------------------------------------------------ building blocks

local missingMember = {}

local function missing(typeName)
	local metatable = missingMember[typeName]
	if not metatable then
		metatable = {
			__index = function(_, key)
				error(`{tostring(key)} is not a valid member of {typeName}`, 2)
			end,
		}
		missingMember[typeName] = metatable
	end
	return metatable
end

-- A read-only value. `fields` becomes its storage and must not be used afterwards; methods live in the same table.
local function object(typeName, fields, methods, text, equals)
	if methods then
		for name, method in methods do
			fields[name] = method
		end
	end
	return host.userdata({
		__index = setmetatable(fields, missing(typeName)),
		__newindex = function(_, key)
			error(`{tostring(key)} cannot be assigned to`, 2)
		end,
		__type = typeName,
		__tostring = text or function()
			return typeName
		end,
		__eq = equals,
		__metatable = LOCKED,
	})
end
Datatypes.object = object

local function expect(value, typeName, position, functionName, level)
	if typeof(value) ~= typeName then
		local got = if value == nil then "no value" else typeof(value)
		error(
			`invalid argument #{position} to '{functionName}' ({typeName} expected, got {got})`,
			(level or 2) + 1
		)
	end
	return value
end

local function optional(value, typeName, position, functionName, default)
	if value == nil then
		return default
	end
	return expect(value, typeName, position, functionName, 3)
end

-- ------------------------------------------------------------ Enum

local enumData = nil -- set by Datatypes.setup
local enums = {}
local enumList = nil

local function makeEnum(name)
	local flat = enumData[name]
	if not flat then
		return nil
	end
	local enum
	local fields, items, byValue = {}, {}, {}
	enum = host.userdata({
		__index = setmetatable(fields, {
			__index = function(_, key)
				error(`{tostring(key)} is not a valid member of "Enum.{name}"`, 2)
			end,
		}),
		__newindex = function(_, key)
			error(`{tostring(key)} cannot be assigned to`, 2)
		end,
		__type = "Enum",
		__tostring = function()
			return name
		end,
		__metatable = LOCKED,
	})
	for index = 1, #flat, 2 do
		local itemName, value = flat[index], flat[index + 1]
		local text = `Enum.{name}.{itemName}`
		local item = object("EnumItem", { Name = itemName, Value = value, EnumType = enum }, {
			IsA = function(_, enumName)
				return enumName == name
			end,
		}, function()
			return text
		end)
		fields[itemName] = item
		if byValue[value] == nil then
			byValue[value] = item
		end
		table.insert(items, item)
	end
	fields.GetEnumItems = function()
		return table.clone(items)
	end
	fields.FromName = function(_, itemName)
		local found = rawget(fields, itemName)
		return if typeof(found) == "EnumItem" then found else nil
	end
	fields.FromValue = function(_, value)
		return byValue[value]
	end
	enums[name] = { enum = enum, fields = fields, byValue = byValue }
	return enums[name]
end

local function enumRecord(name)
	return enums[name] or makeEnum(name)
end

-- EnumItem, item name or number -> EnumItem of that enum, or nil when it does not fit.
function Datatypes.toEnumItem(enumName, value)
	local record = enumRecord(enumName)
	if typeof(value) == "EnumItem" then
		return if value.EnumType == record.enum then value else nil
	elseif type(value) == "string" then
		local item = rawget(record.fields, value)
		return if typeof(item) == "EnumItem" then item else nil
	elseif type(value) == "number" then
		return record.byValue[value]
	end
	return nil
end

function Datatypes.firstEnumItem(enumName)
	return rawget(enumRecord(enumName).fields, enumData[enumName][1])
end

Datatypes.Enum = host.userdata({
	__index = function(_, name)
		if name == "GetEnums" then
			return function()
				if not enumList then
					local names = {}
					for enumName in enumData do
						table.insert(names, enumName)
					end
					table.sort(names)
					enumList = {}
					for _, enumName in names do
						table.insert(enumList, enumRecord(enumName).enum)
					end
				end
				return table.clone(enumList)
			end
		end
		local record = enumRecord(name)
		if not record then
			error(`{tostring(name)} is not a valid member of "Enum"`, 2)
		end
		return record.enum
	end,
	__type = "Enums",
	__tostring = function()
		return "Enums"
	end,
	__metatable = LOCKED,
})

-- ------------------------------------------------------------ NumberRange, sequences

local function numberRange(min, max)
	return object("NumberRange", { Min = min, Max = max }, nil, function()
		return `{min} {max}`
	end, function(a, b)
		return a.Min == b.Min and a.Max == b.Max
	end)
end

Datatypes.NumberRange = {
	new = function(minimum, maximum)
		expect(minimum, "number", 1, "new")
		maximum = optional(maximum, "number", 2, "new", minimum)
		if minimum > maximum then
			error("NumberRange: invalid range", 2)
		end
		return numberRange(minimum, maximum)
	end,
}

local function numberKeypoint(time, value, envelope)
	return object(
		"NumberSequenceKeypoint",
		{ Time = time, Value = value, Envelope = envelope },
		nil,
		function()
			return `{time} {value} {envelope}`
		end,
		function(a, b)
			return a.Time == b.Time and a.Value == b.Value and a.Envelope == b.Envelope
		end
	)
end

Datatypes.NumberSequenceKeypoint = {
	new = function(time, value, envelope)
		expect(time, "number", 1, "new")
		expect(value, "number", 2, "new")
		return numberKeypoint(time, value, optional(envelope, "number", 3, "new", 0))
	end,
}

local function sameKeypoints(a, b)
	local first, second = a.Keypoints, b.Keypoints
	if #first ~= #second then
		return false
	end
	for index, keypoint in first do
		if keypoint ~= second[index] then
			return false
		end
	end
	return true
end

local function sequence(typeName, keypointType, keypoints)
	if type(keypoints) ~= "table" then
		error(`{typeName}.new(): table expected.`, 3)
	end
	if #keypoints < 2 then
		error(`{typeName}: requires at least 2 keypoints`, 3)
	elseif #keypoints > 20 then
		error(`{typeName}: supports at most 20 keypoints`, 3)
	end
	local previous = 0
	for index, keypoint in keypoints do
		if typeof(keypoint) ~= keypointType then
			error(`{typeName}.new(): table of {keypointType}s expected.`, 3)
		end
		if keypoint.Time < previous then
			error(`{typeName}: all keypoints must be ordered by time`, 3)
		end
		previous = keypoint.Time
		if index == 1 and keypoint.Time ~= 0 then
			error(`{typeName} must start at time=0.0`, 3)
		end
	end
	if math.abs(previous - 1) > 1e-4 then
		error(`{typeName} must end at time=1.0`, 3)
	end
	keypoints = table.freeze(table.clone(keypoints))
	return object(typeName, { Keypoints = keypoints }, nil, function()
		local parts = {}
		for _, keypoint in keypoints do
			table.insert(parts, tostring(keypoint))
		end
		return table.concat(parts, " ")
	end, sameKeypoints)
end

Datatypes.NumberSequence = {
	new = function(first, second)
		if type(first) == "number" then
			second = optional(second, "number", 2, "new", first)
			first = { numberKeypoint(0, first, 0), numberKeypoint(1, second, 0) }
		end
		return sequence("NumberSequence", "NumberSequenceKeypoint", first)
	end,
}

local function colorKeypoint(time, color)
	return object("ColorSequenceKeypoint", { Time = time, Value = color }, nil, function()
		return `{time} {color.R} {color.G} {color.B} 0`
	end, function(a, b)
		return a.Time == b.Time and a.Value == b.Value
	end)
end

Datatypes.ColorSequenceKeypoint = {
	new = function(time, color)
		expect(time, "number", 1, "new")
		return colorKeypoint(time, expect(color, "Color3", 2, "new"))
	end,
}

Datatypes.ColorSequence = {
	new = function(first, second)
		if typeof(first) == "Color3" then
			second = optional(second, "Color3", 2, "new", first)
			first = { colorKeypoint(0, first), colorKeypoint(1, second) }
		end
		return sequence("ColorSequence", "ColorSequenceKeypoint", first)
	end,
}

-- ------------------------------------------------------------ BrickColor

local brickByNumber, brickByName, brickList = {}, {}, {}

local function nearestBrickColor(color)
	local best, bestDistance = nil, math.huge
	for _, brick in brickList do
		local c = brick.Color
		local distance = (c.R - color.R) ^ 2 + (c.G - color.G) ^ 2 + (c.B - color.B) ^ 2
		if distance < bestDistance then
			best, bestDistance = brick, distance
		end
	end
	return best
end
Datatypes.nearestBrickColor = nearestBrickColor

local function newBrickColor(value, g, b)
	if type(value) == "number" and g ~= nil then
		return nearestBrickColor(Color3.new(value, g, b))
	elseif type(value) == "number" then
		return brickByNumber[value] or brickByNumber[194]
	elseif type(value) == "string" then
		return brickByName[value] or brickByNumber[194]
	elseif typeof(value) == "Color3" then
		return nearestBrickColor(value)
	end
	error(`invalid argument #1 to 'new' (string expected, got {typeof(value)})`, 2)
end

Datatypes.BrickColor = { new = newBrickColor, New = newBrickColor }

local function setupBrickColors(flat)
	for index = 1, #flat, 5 do
		local number, name = flat[index], flat[index + 1]
		local color = Color3.fromRGB(flat[index + 2], flat[index + 3], flat[index + 4])
		local brick = object(
			"BrickColor",
			{
				Number = number,
				number = number,
				Name = name,
				name = name,
				Color = color,
				r = color.R,
				g = color.G,
				b = color.B,
			},
			nil,
			function()
				return name
			end
		)
		table.insert(brickList, brick)
		brickByNumber[number] = brick
		brickByName[name] = brickByName[name] or brick
	end
	for name, number in
		{
			White = 1,
			Gray = 194,
			DarkGray = 199,
			Black = 26,
			Red = 21,
			Yellow = 24,
			Green = 28,
			Blue = 23,
		}
	do
		Datatypes.BrickColor[name] = function()
			return brickByNumber[number]
		end
	end
	Datatypes.BrickColor.palette = function(index)
		return brickList[index + 1] or error("BrickColor: palette value must be in the range 0 to 127", 2)
	end
end

-- ------------------------------------------------------------ TweenInfo, Font, PhysicalProperties, PathWaypoint

local function enumArgument(value, enumName, position, functionName, default)
	if value == nil then
		return default
	end
	local item = Datatypes.toEnumItem(enumName, value)
	if not item then
		error(
			`invalid argument #{position} to '{functionName}' ({enumName} expected, got {typeof(value)})`,
			3
		)
	end
	return item
end

local function fieldsEqual(names)
	return function(a, b)
		for _, name in names do
			if a[name] ~= b[name] then
				return false
			end
		end
		return true
	end
end

local tweenFields = { "Time", "EasingStyle", "EasingDirection", "RepeatCount", "Reverses", "DelayTime" }
local sameTweenInfo = fieldsEqual(tweenFields)

Datatypes.TweenInfo = {
	new = function(time, style, direction, repeatCount, reverses, delayTime)
		local fields = {
			Time = optional(time, "number", 1, "new", 1),
			EasingStyle = enumArgument(style, "EasingStyle", 2, "new", Datatypes.Enum.EasingStyle.Quad),
			EasingDirection = enumArgument(
				direction,
				"EasingDirection",
				3,
				"new",
				Datatypes.Enum.EasingDirection.Out
			),
			RepeatCount = optional(repeatCount, "number", 4, "new", 0),
			Reverses = optional(reverses, "boolean", 5, "new", false),
			DelayTime = optional(delayTime, "number", 6, "new", 0),
		}
		return object("TweenInfo", fields, nil, function(self)
			return `Time:{self.Time} DelayTime:{self.DelayTime} RepeatCount:{self.RepeatCount} Reverses:{self.Reverses} `
				.. `EasingDirection:{self.EasingDirection.Name} EasingStyle:{self.EasingStyle.Name}`
		end, sameTweenInfo)
	end,
}

local FONT_ENUM = {
	Legacy = "LegacyArial",
	Arial = "Arimo",
	ArialBold = "Arimo Bold",
	SourceSans = "SourceSansPro",
	SourceSansBold = "SourceSansPro Bold",
	SourceSansLight = "SourceSansPro Light",
	SourceSansItalic = "SourceSansPro Regular Italic",
	SourceSansSemibold = "SourceSansPro SemiBold",
	Bodoni = "AccanthisADFStd",
	Garamond = "Guru",
	Cartoon = "ComicNeueAngular",
	Code = "Inconsolata",
	Highway = "HighwayGothic",
	SciFi = "Zekton",
	Arcade = "PressStart2P",
	Fantasy = "Balthazar",
	Antique = "RomanAntique",
	Gotham = "Montserrat",
	GothamMedium = "Montserrat Medium",
	GothamBold = "Montserrat Bold",
	GothamBlack = "Montserrat Heavy",
	BuilderSansMedium = "BuilderSans Medium",
	BuilderSansBold = "BuilderSans Bold",
	BuilderSansExtraBold = "BuilderSans ExtraBold",
	ArimoBold = "Arimo Bold",
}

local sameFont = fieldsEqual({ "Family", "Weight", "Style" })

local function newFont(family, weight, style)
	local bold = weight.Value >= 600
	return object("Font", { Family = family, Weight = weight, Style = style, Bold = bold }, nil, function()
		return `Font \{ Family = {family}, Weight = {weight.Name}, Style = {style.Name} }`
	end, sameFont)
end

local function fontArguments(weight, style, functionName)
	local fontWeight = enumArgument(weight, "FontWeight", 2, functionName, Datatypes.Enum.FontWeight.Regular)
	return fontWeight, enumArgument(style, "FontStyle", 3, functionName, Datatypes.Enum.FontStyle.Normal)
end

Datatypes.Font = {
	new = function(family, weight, style)
		expect(family, "string", 1, "new")
		return newFont(family, fontArguments(weight, style, "new"))
	end,
	fromName = function(name, weight, style)
		expect(name, "string", 1, "fromName")
		return newFont(`rbxasset://fonts/families/{name}.json`, fontArguments(weight, style, "fromName"))
	end,
	fromId = function(id, weight, style)
		expect(id, "number", 1, "fromId")
		return newFont(`rbxassetid://{id}`, fontArguments(weight, style, "fromId"))
	end,
	fromEnum = function(font)
		local item = enumArgument(font, "Font", 1, "fromEnum")
		if not item or item.Name == "Unknown" then
			error("Font.fromEnum: a Font enum other than Unknown is required", 2)
		end
		local family, weight, style =
			table.unpack(string.split(FONT_ENUM[item.Name] or item.Name, " ") :: { any })
		return Datatypes.Font.fromName(family, weight or "Regular", style or "Normal")
	end,
}

-- The enum item that describes a Font value, Unknown when there is none.
function Datatypes.fontToEnum(font)
	for _, item in Datatypes.Enum.Font:GetEnumItems() do
		if item.Name ~= "Unknown" and Datatypes.Font.fromEnum(item) == font then
			return item
		end
	end
	return Datatypes.Enum.Font.Unknown
end

local physicalFields =
	{ "Density", "Friction", "Elasticity", "FrictionWeight", "ElasticityWeight", "AcousticAbsorption" }
local samePhysical = fieldsEqual(physicalFields)

Datatypes.PhysicalProperties = {
	new = function(density, friction, elasticity, frictionWeight, elasticityWeight, absorption)
		if typeof(density) == "EnumItem" then
			enumArgument(density, "Material", 1, "new")
			density, friction, elasticity = 0.7, 0.3, 0.5
		end
		local function limited(value, position, low, high)
			return math.clamp(expect(value, "number", position, "new", 3), low, high)
		end
		return object(
			"PhysicalProperties",
			{
				Density = limited(density, 1, 0.0001, 100),
				Friction = limited(friction, 2, 0, 2),
				Elasticity = limited(elasticity, 3, 0, 1),
				FrictionWeight = limited(frictionWeight or 1, 4, 0, 100),
				ElasticityWeight = limited(elasticityWeight or 1, 5, 0, 100),
				AcousticAbsorption = limited(absorption or 1, 6, 0, 1),
			},
			nil,
			function(self)
				return `{self.Density}, {self.Friction}, {self.Elasticity}, {self.FrictionWeight}, {self.ElasticityWeight}`
			end,
			samePhysical
		)
	end,
}

Datatypes.PathWaypoint = {
	new = function(position, action, label)
		return object("PathWaypoint", {
			Position = optional(position, "Vector3", 1, "new", Vector3.zero),
			Action = enumArgument(
				action,
				"PathWaypointAction",
				2,
				"new",
				Datatypes.Enum.PathWaypointAction.Walk
			),
			Label = optional(label, "string", 3, "new", ""),
		})
	end,
}

-- ------------------------------------------------------------ Axes, Faces, int16 vectors, Region3

local function sideSet(typeName, names)
	return {
		new = function(...)
			local fields = {}
			for _, name in names do
				fields[name] = false
			end
			for index = 1, select("#", ...) do
				local item = select(index, ...)
				if typeof(item) ~= "EnumItem" or rawget(fields, item.Name) == nil then
					error(`invalid argument #{index} to 'new' (NormalId expected, got {typeof(item)})`, 2)
				end
				fields[item.Name] = true
			end
			return object(typeName, fields, nil, function(self)
				local parts = {}
				for _, name in names do
					if self[name] then
						table.insert(parts, name)
					end
				end
				return table.concat(parts, ", ")
			end, fieldsEqual(names))
		end,
	}
end

Datatypes.Faces = sideSet("Faces", { "Right", "Top", "Back", "Left", "Bottom", "Front" })
Datatypes.Axes = sideSet("Axes", { "X", "Y", "Z" })

local function int16(value)
	return math.clamp(if value >= 0 then math.floor(value) else math.ceil(value), -32768, 32767)
end

local function int16Vector(typeName, axes)
	local library = {}
	local function make(values)
		local fields = {}
		for index, axis in axes do
			local value = int16(values[index] or 0)
			fields[axis] = value
			fields[string.lower(axis)] = value
		end
		return host.userdata({
			__index = setmetatable(fields, missing(typeName)),
			__type = typeName,
			__metatable = LOCKED,
			__tostring = function(self)
				local parts = {}
				for _, axis in axes do
					table.insert(parts, self[axis])
				end
				return table.concat(parts, ", ")
			end,
			__eq = fieldsEqual(axes),
			__add = library.add,
			__sub = library.sub,
			__mul = library.mul,
			__div = library.div,
		})
	end
	local function operator(combine, scalars)
		return function(a, b)
			local values = {}
			for index, axis in axes do
				local x = if scalars and type(a) == "number" then a else a[axis]
				local y = if scalars and type(b) == "number" then b else b[axis]
				values[index] = combine(x, y)
			end
			return make(values)
		end
	end
	library.add = operator(function(x, y)
		return x + y
	end, false)
	library.sub = operator(function(x, y)
		return x - y
	end, false)
	library.mul = operator(function(x, y)
		return x * y
	end, true)
	library.div = operator(function(x, y)
		return x / y
	end, true)
	return {
		new = function(...)
			return make({ ... })
		end,
	}
end

Datatypes.Vector3int16 = int16Vector("Vector3int16", { "X", "Y", "Z" })
Datatypes.Vector2int16 = int16Vector("Vector2int16", { "X", "Y" })

Datatypes.Region3int16 = {
	new = function(min, max)
		return object("Region3int16", {
			Min = optional(min, "Vector3int16", 1, "new", Datatypes.Vector3int16.new()),
			Max = optional(max, "Vector3int16", 2, "new", Datatypes.Vector3int16.new()),
		})
	end,
}

local newRegion3
local regionMethods = {
	ExpandToGrid = function(self, resolution)
		expect(resolution, "number", 1, "ExpandToGrid")
		local half = self.Size / 2
		local min, max = self.CFrame.Position - half, self.CFrame.Position + half
		return newRegion3((min / resolution):Floor() * resolution, (max / resolution):Ceil() * resolution)
	end,
}

function newRegion3(min, max)
	return object(
		"Region3",
		{ CFrame = CFrame.new((min + max) / 2), Size = max - min },
		regionMethods,
		function(self)
			return `{self.CFrame}; {self.Size}`
		end,
		fieldsEqual({ "CFrame", "Size" })
	)
end

Datatypes.Region3 = {
	new = function(min, max)
		min = optional(min, "Vector3", 1, "new", Vector3.zero)
		max = optional(max, "Vector3", 2, "new", Vector3.zero)
		return newRegion3(min, max)
	end,
}

-- ------------------------------------------------------------ RaycastParams, OverlapParams

-- `types` gives every writable field its type; lists are copied so later changes to the caller's table do not matter.
local function parameterObject(typeName, defaults, types)
	local function addToFilter(self, instances)
		local list = table.clone(self.FilterDescendantsInstances)
		if typeof(instances) == "Instance" then
			table.insert(list, instances)
		elseif type(instances) == "table" then
			table.move(instances, 1, #instances, #list + 1, list)
		else
			error(`Unable to cast {typeof(instances)} to Array`, 2)
		end
		self.FilterDescendantsInstances = list
	end
	return {
		new = function(...)
			if select("#", ...) > 0 then
				error(`{typeName}.new() takes no arguments`, 2)
			end
			local fields = table.clone(defaults)
			fields.AddToFilter = addToFilter
			return host.userdata({
				__index = setmetatable(fields, {
					__index = function(_, key)
						if types[key] == nil then
							error(`{tostring(key)} is not a valid member of {typeName}`, 2)
						end
						return nil
					end,
				}),
				__newindex = function(_, key, value)
					local wanted = types[key]
					if not wanted then
						error(`{tostring(key)} is not a valid member of {typeName}`, 2)
					end
					if wanted == "list" or (wanted == "list?" and value ~= nil) then
						if type(value) ~= "table" then
							error(`Unable to assign property {key}. Array expected, got {typeof(value)}`, 2)
						end
						for index, item in value do
							if typeof(item) ~= "Instance" then
								error(
									`Unable to assign property {key}. Instance expected at index {index}, got {typeof(
										item
									)}`,
									2
								)
							end
						end
						value = table.freeze(table.clone(value))
					elseif wanted == "RaycastFilterType" then
						value = Datatypes.toEnumItem(wanted, value)
							or error(`Unable to assign property {key}. EnumItem expected`, 2)
					elseif typeof(value) ~= wanted and wanted ~= "list?" then
						error(`Unable to assign property {key}. {wanted} expected, got {typeof(value)}`, 2)
					end
					fields[key] = value
				end,
				__type = typeName,
				__tostring = function()
					return typeName
				end,
				__metatable = LOCKED,
			})
		end,
	}
end

-- ------------------------------------------------------------ Content, DateTime

local sameContent = fieldsEqual({ "SourceType", "Uri", "Object" })

local function newContent(source, uri, target)
	local fields = { SourceType = Datatypes.Enum.ContentSourceType[source], Uri = uri, Object = target }
	-- nil fields must read as nil, not as unknown members
	setmetatable(fields, {
		__index = function(_, key)
			if key ~= "Uri" and key ~= "Object" then
				error(`{tostring(key)} is not a valid member of Content`, 2)
			end
			return nil
		end,
	})
	return host.userdata({
		__index = fields,
		__type = "Content",
		__tostring = function()
			return uri or (if source == "Object" then tostring(target) else "")
		end,
		__eq = sameContent,
		__metatable = LOCKED,
	})
end

Datatypes.Content = {
	fromUri = function(uri)
		expect(uri, "string", 1, "fromUri")
		return if uri == "" then Datatypes.Content.none else newContent("Uri", uri)
	end,
	fromAssetId = function(id)
		return newContent("Uri", `rbxassetid://{expect(id, "number", 1, "fromAssetId")}`)
	end,
	fromObject = function(target)
		return newContent("Object", nil, expect(target, "Instance", 1, "fromObject"))
	end,
}

local MONTHS =
	string.split("January February March April May June July August September October November December", " ")
local DAYS = string.split("Sunday Monday Tuesday Wednesday Thursday Friday Saturday", " ")
local LONG_FORMATS = {
	LLLL = "dddd, MMMM D, YYYY h:mm A",
	LLL = "MMMM D, YYYY h:mm A",
	LL = "MMMM D, YYYY",
	LTS = "h:mm:ss A",
	LT = "h:mm A",
	L = "MM/DD/YYYY",
}
local TOKENS = {
	"YYYY",
	"MMMM",
	"dddd",
	"SSS",
	"MMM",
	"ddd",
	"YY",
	"MM",
	"DD",
	"HH",
	"hh",
	"mm",
	"ss",
	"M",
	"D",
	"H",
	"h",
	"m",
	"s",
	"A",
	"a",
}

local function formatDate(millis, format)
	for short, long in LONG_FORMATS do
		if format == short then
			format = long
		end
	end
	local date = os.date("!*t", math.floor(millis / 1000)) :: any
	local hour12 = (date.hour + 11) % 12 + 1
	local values = {
		YYYY = string.format("%04d", date.year),
		YY = string.format("%02d", date.year % 100),
		MMMM = MONTHS[date.month],
		MMM = string.sub(MONTHS[date.month], 1, 3),
		MM = string.format("%02d", date.month),
		M = date.month,
		DD = string.format("%02d", date.day),
		D = date.day,
		dddd = DAYS[date.wday],
		ddd = string.sub(DAYS[date.wday], 1, 3),
		HH = string.format("%02d", date.hour),
		H = date.hour,
		hh = string.format("%02d", hour12),
		h = hour12,
		mm = string.format("%02d", date.min),
		m = date.min,
		ss = string.format("%02d", date.sec),
		s = date.sec,
		SSS = string.format("%03d", millis % 1000),
		A = if date.hour < 12 then "AM" else "PM",
		a = if date.hour < 12 then "am" else "pm",
	}
	local out, position = {}, 1
	while position <= #format do
		local bracket = string.match(format, "^%[([^%]]*)%]", position)
		if bracket then
			table.insert(out, bracket)
			position += #bracket + 2
			continue
		end
		local matched = nil
		for _, token in TOKENS do
			if string.sub(format, position, position + #token - 1) == token then
				matched = token
				break
			end
		end
		table.insert(out, if matched then values[matched] else string.sub(format, position, position))
		position += if matched then #matched else 1
	end
	return table.concat(out)
end

local newDateTime

local function dateTable(self)
	local date = os.date("!*t", self.UnixTimestamp) :: any
	return {
		Year = date.year,
		Month = date.month,
		Day = date.day,
		Hour = date.hour,
		Minute = date.min,
		Second = date.sec,
		Millisecond = self.UnixTimestampMillis % 1000,
	}
end

local dateMethods = {
	ToUniversalTime = dateTable,
	ToLocalTime = dateTable, -- every simulated machine lives in UTC
	ToIsoDate = function(self)
		return formatDate(self.UnixTimestampMillis, "YYYY-MM-DD[T]HH:mm:ss[Z]")
	end,
	FormatUniversalTime = function(self, format, locale)
		expect(format, "string", 1, "FormatUniversalTime")
		expect(locale, "string", 2, "FormatUniversalTime")
		return formatDate(self.UnixTimestampMillis, format)
	end,
	FormatLocalTime = function(self, format, locale)
		expect(format, "string", 1, "FormatLocalTime")
		expect(locale, "string", 2, "FormatLocalTime")
		return formatDate(self.UnixTimestampMillis, format)
	end,
}

function newDateTime(millis)
	local fields = { UnixTimestamp = math.floor(millis / 1000), UnixTimestampMillis = math.floor(millis) }
	return object("DateTime", fields, dateMethods, function(self)
		return tostring(self.UnixTimestampMillis)
	end, fieldsEqual({ "UnixTimestampMillis" }))
end
Datatypes.newDateTime = newDateTime

local function fromParts(year, month, day, hour, minute, second, millisecond)
	local seconds = os.time({
		year = year or 1970,
		month = month or 1,
		day = day or 1,
		hour = hour or 0,
		min = minute or 0,
		sec = second or 0,
	})
	return newDateTime(seconds * 1000 + (millisecond or 0))
end

-- `now` is added per peer, because every machine has its own clock.
Datatypes.DateTime = {
	fromUnixTimestamp = function(seconds)
		return newDateTime(optional(seconds, "number", 1, "fromUnixTimestamp", 0) * 1000)
	end,
	fromUnixTimestampMillis = function(millis)
		return newDateTime(optional(millis, "number", 1, "fromUnixTimestampMillis", 0))
	end,
	fromUniversalTime = fromParts,
	fromLocalTime = fromParts,
	fromIsoDate = function(text)
		expect(text, "string", 1, "fromIsoDate")
		local year, month, day, hour, minute, second =
			string.match(text, "^(%d+)-(%d+)-(%d+)T?(%d*):?(%d*):?(%d*)")
		if not year then
			return nil
		end
		local function number(part)
			return tonumber(part) or 0
		end
		return fromParts(
			number(year),
			number(month),
			number(day),
			number(hour),
			number(minute),
			number(second)
		)
	end,
}

-- ------------------------------------------------------------ JSON decoding

local decoders
decoders = {
	Enum = function() -- needs the property's type, see Datatypes.decode
		error("untyped enum value")
	end,
	EnumItem = function(value)
		return Datatypes.toEnumItem(value[2], value[3])
	end,
	number = function(value)
		return tonumber(value[2])
	end,
	Vector3 = function(value)
		return vector.create(value[2], value[3], value[4])
	end,
	Color3 = function(value)
		return Color3.new(value[2], value[3], value[4])
	end,
	NumberSequence = function(value)
		local keypoints = {}
		for index = 2, #value, 3 do
			table.insert(keypoints, numberKeypoint(value[index], value[index + 1], value[index + 2]))
		end
		return Datatypes.NumberSequence.new(keypoints)
	end,
	ColorSequence = function(value)
		local keypoints = {}
		for index = 2, #value, 4 do
			local color = Color3.new(value[index + 1], value[index + 2], value[index + 3])
			table.insert(keypoints, colorKeypoint(value[index], color))
		end
		return Datatypes.ColorSequence.new(keypoints)
	end,
	BrickColor = function(value)
		return brickByNumber[value[2]]
	end,
	Rect = function(value)
		return Datatypes.Rect.new(value[2], value[3], value[4], value[5])
	end,
	Ray = function(value)
		return Datatypes.Ray.new(
			vector.create(value[2], value[3], value[4]),
			vector.create(value[5], value[6], value[7])
		)
	end,
	Region3 = function(value)
		return newRegion3(
			vector.create(value[2], value[3], value[4]),
			vector.create(value[5], value[6], value[7])
		)
	end,
	Content = function(value)
		return if value[2] then newContent("Uri", value[2]) else Datatypes.Content.none
	end,
	Faces = function(value)
		local items = {}
		for bit, name in { "Right", "Top", "Back", "Left", "Bottom", "Front" } do
			if bit32.btest(value[2], bit32.lshift(1, bit - 1)) then
				table.insert(items, Datatypes.Enum.NormalId[name])
			end
		end
		return Datatypes.Faces.new(table.unpack(items))
	end,
	Axes = function(value)
		local items = {}
		for bit, name in { "X", "Y", "Z" } do
			if bit32.btest(value[2], bit32.lshift(1, bit - 1)) then
				table.insert(items, Datatypes.Enum.Axis[name])
			end
		end
		return Datatypes.Axes.new(table.unpack(items))
	end,
}
for _, name in
	{
		"Vector2",
		"CFrame",
		"UDim",
		"UDim2",
		"NumberRange",
		"Vector3int16",
		"Vector2int16",
		"Font",
		"PhysicalProperties",
	}
do
	decoders[name] = function(value)
		local parts = {}
		for i = 2, #value do
			parts[i - 1] = Datatypes.decode(value[i]) -- infinite numbers are written as a table
		end
		return Datatypes[name].new(table.unpack(parts, 1, #value - 1))
	end
end

-- typeCode is only needed for enum values without a type name, as in api.json ("#Material" -> "Material").
function Datatypes.decode(value, typeCode)
	if type(value) ~= "table" then
		return value
	end
	local kind = value[1]
	if kind == "Enum" and typeCode then
		return Datatypes.toEnumItem(string.sub(typeCode, 2), value[2])
	end
	local decoder = decoders[kind]
	if not decoder then
		error(`cannot decode a value of type {tostring(kind)}`)
	end
	return decoder(value)
end

-- ------------------------------------------------------------ setup

function Datatypes.setup(api)
	enumData = api.enums
	setupBrickColors(api.brickColors)
	Datatypes.Content.none = newContent("None")
	local filterType = Datatypes.Enum.RaycastFilterType.Exclude
	local none = table.freeze({})
	Datatypes.RaycastParams = parameterObject("RaycastParams", {
		FilterDescendantsInstances = none,
		FilterType = filterType,
		IgnoreWater = false,
		CollisionGroup = "Default",
		RespectCanCollide = false,
		BruteForceAllSlow = false,
		Margin = 0,
		SizeGradient = 0,
	}, {
		FilterDescendantsInstances = "list",
		ExcludeInstances = "list?",
		IncludeInstances = "list?",
		FilterType = "RaycastFilterType",
		IgnoreWater = "boolean",
		CollisionGroup = "string",
		RespectCanCollide = "boolean",
		BruteForceAllSlow = "boolean",
		Margin = "number",
		SizeGradient = "number",
	})
	Datatypes.OverlapParams = parameterObject("OverlapParams", {
		FilterDescendantsInstances = none,
		FilterType = filterType,
		MaxParts = 0,
		CollisionGroup = "Default",
		RespectCanCollide = false,
		BruteForceAllSlow = false,
		Tolerance = 0,
	}, {
		FilterDescendantsInstances = "list",
		ExcludeInstances = "list?",
		IncludeInstances = "list?",
		FilterType = "RaycastFilterType",
		MaxParts = "number",
		CollisionGroup = "string",
		RespectCanCollide = "boolean",
		BruteForceAllSlow = "boolean",
		Tolerance = "number",
	})
end

return Datatypes
