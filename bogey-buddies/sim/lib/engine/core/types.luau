--!strict
--[[
	Type rules of the API database: what a property or parameter of a given type accepts, how the engine converts it,
	and the value a property has when nothing is known about its default.

	A converter returns the converted value and true, or anything and false when the value does not fit.
	Type codes are explained in tools/api_trim.py.
]]

return function(engine)
	local Datatypes = engine.datatypes
	local Types = {}

	local function anything(value)
		return value, true
	end

	local function boolean(value)
		return value, type(value) == "boolean"
	end

	local function number(value)
		if type(value) == "number" then
			return value, true
		elseif type(value) == "string" then
			local parsed = tonumber(value)
			return parsed, parsed ~= nil
		end
		return nil, false
	end

	-- 32-bit float: what is read back is the rounded value, as in the engine.
	local function float(value)
		if type(value) ~= "number" then
			local parsed, ok = number(value)
			if not ok then
				return nil, false
			end
			value = parsed
		end
		return vector.create(value, 0, 0).x, true
	end

	local function integer(value)
		local parsed, ok = number(value)
		if not ok or parsed ~= parsed then
			return nil, false
		end
		return math.round(parsed), true
	end

	local function text(value)
		if type(value) == "string" then
			return value, true
		elseif type(value) == "number" then
			return tostring(value), true
		end
		return nil, false
	end

	local function content(value)
		if typeof(value) == "Content" then
			return value, true
		elseif type(value) == "string" then
			return Datatypes.Content.fromUri(value), true
		end
		return nil, false
	end

	local function instances(value)
		if type(value) ~= "table" then
			return nil, false
		end
		for _, item in value do
			if typeof(item) ~= "Instance" then
				return nil, false
			end
		end
		return value, true
	end

	local function plainTable(value)
		return value, type(value) == "table"
	end

	local special = {
		b = boolean,
		i = integer,
		l = integer,
		f = float,
		d = number,
		s = text,
		ContentId = text,
		Content = content,
		User = number,
		Instances = instances,
		Array = plainTable,
		Dictionary = plainTable,
		Map = plainTable,
		Variant = anything,
		Tuple = anything,
		Objects = plainTable,
		Function = function(value)
			return value, type(value) == "function"
		end,
	}

	local converters = {}

	local function makeConverter(code)
		if string.sub(code, -1) == "?" then
			local inner = Types.converter(string.sub(code, 1, -2))
			return function(value)
				if value == nil then
					return nil, true
				end
				return inner(value)
			end
		end
		local kind = string.sub(code, 1, 1)
		if kind == "#" then
			local enumName = string.sub(code, 2)
			return function(value)
				local item = Datatypes.toEnumItem(enumName, value)
				return item, item ~= nil
			end
		elseif kind == "@" then
			local className = string.sub(code, 2)
			return function(value)
				return value, typeof(value) == "Instance" and engine.isA(value, className)
			end
		end
		return special[code] or function(value)
			return value, typeof(value) == code
		end
	end

	function Types.converter(code)
		local converter = converters[code]
		if not converter then
			converter = makeConverter(code)
			converters[code] = converter
		end
		return converter
	end

	local names = {
		b = "boolean",
		i = "number",
		l = "number",
		f = "number",
		d = "number",
		s = "string",
		User = "number",
		ContentId = "string",
		Instances = "Array of Instances",
		Function = "function",
	}

	-- The type as error messages call it.
	function Types.describe(code)
		code = string.gsub(code, "%?$", "")
		local kind = string.sub(code, 1, 1)
		if kind == "#" then
			return `Enum.{string.sub(code, 2)}`
		elseif kind == "@" then
			return string.sub(code, 2)
		end
		return names[code] or code
	end

	function Types.describeValue(value)
		if typeof(value) == "Instance" then
			return engine.raw(value).className
		elseif typeof(value) == "EnumItem" then
			return tostring(value)
		elseif type(value) == "string" then
			return `string "{if #value > 40 then `{string.sub(value, 1, 40)}...` else value}"`
		end
		return typeof(value)
	end

	local zeros = {
		b = false,
		i = 0,
		l = 0,
		f = 0,
		d = 0,
		s = "",
		ContentId = "",
		Vector3 = vector.zero,
		Vector2 = Datatypes.Vector2.zero,
		CFrame = Datatypes.CFrame.identity,
		Color3 = Datatypes.Color3.new(),
		UDim = Datatypes.UDim.new(),
		UDim2 = Datatypes.UDim2.new(),
		Rect = Datatypes.Rect.new(),
		Content = Datatypes.Content.none,
	}

	function Types.zero(code)
		if string.sub(code, 1, 1) == "#" then
			return Datatypes.firstEnumItem(string.sub(code, 2))
		end
		return zeros[code]
	end

	-- ------------------------------------------------------------ parameters of methods

	-- A default is text from the API dump, e.g. "true", "10", "Out", "{}" or "nil".
	local function parameterDefault(code, default)
		if default == "nil" or default == nil then
			return nil
		end
		local plain = string.gsub(code, "%?$", "")
		if plain == "b" then
			return default == "true"
		elseif plain == "Instances" or plain == "Array" then
			return {}
		elseif plain == "RaycastParams" or plain == "OverlapParams" then
			return Datatypes[plain].new()
		elseif plain == "CFrame" then
			return Datatypes.CFrame.identity
		elseif plain == "Vector3" then
			return vector.zero
		elseif plain == "Vector2" then
			return Datatypes.Vector2.zero
		end
		local value, ok = Types.converter(plain)(default)
		return if ok then value else nil
	end

	-- parameter: { name, type, default }. Returns function(value) -> converted value; raises an API error otherwise.
	function Types.parameter(position, parameter)
		local code, default = parameter[2], parameter[3]
		local converter = Types.converter(code)
		local required = default == nil
			and not string.find(code, "%?$")
			and code ~= "Variant"
			and code ~= "Tuple"
		return function(value)
			if value == nil then
				if required then
					engine.fail(`Argument {position} missing or nil`)
				end
				-- a new object each time, because callers may change it
				return parameterDefault(code, default)
			end
			local converted, ok = converter(value)
			if not ok then
				engine.fail(
					`Unable to cast {Types.describeValue(value)} to {Types.describe(code)} (argument {position}, {parameter[1]})`
				)
			end
			return converted
		end
	end

	return Types
end
