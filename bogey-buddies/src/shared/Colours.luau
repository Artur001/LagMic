--!strict
--[[
	Colours of the racers, for name tags, aim lines and score cards. Chosen to stay apart for
	colour-blind players on grass, snow, sand and in the dark.
]]

local HEX = {
	"FFD629",
	"FF5D5D",
	"4C8DFF",
	"FF8AC4",
	"8CE05A",
	"C8A0FF",
	"FF9A3D",
	"4FE0D0",
	"F8F8F8",
	"B5793E",
	"A6B4FF",
	"D7F25C",
}

local Colours = {}

function Colours.of(number: number): Color3
	return Color3.fromHex(HEX[(number - 1) % #HEX + 1])
end

return Colours
