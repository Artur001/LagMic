--!strict
--[[
	The colour of power, the same for the aim line and the ring: calm green, yellow, red. Bright on purpose; both get a
	dark edge, so they stay readable on grass, snow and in the dark.
]]

local STOPS = {
	Color3.fromHex("8DF7A8"),
	Color3.fromHex("C9F56B"),
	Color3.fromHex("FFE14D"),
	Color3.fromHex("FFA03C"),
	Color3.fromHex("FF5548"),
}

local Tint = {
	EDGE = Color3.fromHex("172238"),
	PAPER = Color3.fromHex("FFF8EA"),
	GOLD = Color3.fromHex("FFC021"), -- the bold line of a hole
}

function Tint.of(power: number): Color3
	local at = math.clamp(power, 0, 1) * (#STOPS - 1)
	local index = math.min(math.floor(at) + 1, #STOPS - 1)
	return STOPS[index]:Lerp(STOPS[index + 1], at - (index - 1))
end

return Tint
