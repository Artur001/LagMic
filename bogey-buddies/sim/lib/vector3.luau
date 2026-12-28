--!strict
--[[
	Gives Luau's native `vector` the Vector3 behaviour it has inside Roblox:
	.Magnitude, .Unit, :Dot(), typeof() == "Vector3" and so on.
	Returns the Vector3 constructor table.
]]

local create = vector.create

local methods = {
	Dot = function(a, b)
		return vector.dot(a, b)
	end,
	Cross = function(a, b)
		return vector.cross(a, b)
	end,
	Lerp = function(a, b, t)
		return a + (b - a) * t
	end,
	FuzzyEq = function(a, b, epsilon)
		local e = epsilon or 1e-5
		local d = vector.dot(a - b, a - b)
		return d <= e * e * (1 + vector.dot(a, a))
	end,
	Angle = function(a, b, axis)
		return vector.angle(a, b, axis)
	end,
	Abs = function(a)
		return vector.abs(a)
	end,
	Ceil = function(a)
		return vector.ceil(a)
	end,
	Floor = function(a)
		return vector.floor(a)
	end,
	Sign = function(a)
		return vector.sign(a)
	end,
	Max = function(a, ...)
		return vector.max(a, ...)
	end,
	Min = function(a, ...)
		return vector.min(a, ...)
	end,
}

local zero = create(0, 0, 0)

host.setVectorMetatable({
	__type = "Vector3",
	__index = function(v, key)
		if key == "Magnitude" then
			return vector.magnitude(v)
		elseif key == "Unit" then
			return vector.normalize(v)
		elseif key == "X" or key == "x" then
			return v.x
		elseif key == "Y" or key == "y" then
			return v.y
		elseif key == "Z" or key == "z" then
			return v.z
		end
		local method = methods[key]
		if method then
			return method
		end
		error(`{tostring(key)} is not a valid member of Vector3`, 2)
	end,
	__tostring = function(v)
		return `{v.x}, {v.y}, {v.z}`
	end,
})

local axes = {
	Top = create(0, 1, 0),
	Bottom = create(0, -1, 0),
	Left = create(-1, 0, 0),
	Right = create(1, 0, 0),
	Front = create(0, 0, -1),
	Back = create(0, 0, 1),
}

return {
	new = function(x, y, z)
		return create(x or 0, y or 0, z or 0)
	end,
	zero = zero,
	one = create(1, 1, 1),
	xAxis = create(1, 0, 0),
	yAxis = create(0, 1, 0),
	zAxis = create(0, 0, 1),
	fromNormalId = function(id)
		return axes[id.Name]
	end,
}
