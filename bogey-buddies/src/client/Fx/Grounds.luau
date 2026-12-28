--!strict
--[[
	What flies up from which ground, and in which colours: the lane of each course and the surfaces that are the same
	everywhere (Shared/Physics/Surfaces).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Surfaces = require(ReplicatedStorage.Shared.Physics.Surfaces)

-- Rolling faster than `from` gives off `effect` every `every` studs.
export type Roll = { effect: string, from: number, every: number }

local LANE = { clover = "8ED873", frost = "8FD0DA", cove = "7CC9AC", manor = "8DC79F", nebula = "7C86D8" }
local WALL = { clover = "F4EBD9", frost = "C98F5A", cove = "B5793E", manor = "E9E2CF", nebula = "C9D2F0" }

local COLOURS: { [string]: string } = {
	Wood = "C98F5A",
	Stone = "BFB9AE",
	Metal = "DDE3EE",
	Sand = "F2D49B",
	Rough = "5DAA4A",
	Mud = "8A5F42",
	Ice = "C4ECFF",
	Lava = "FF8A2F",
}
-- The longer grass of the other worlds is not green.
local ROUGH = { frost = "F4F8FF", manor = "4F7D5C", nebula = "8C7BD6" }

local ROLLS: { [string]: Roll } = {
	Turf = { effect = "roll_turf", from = 34, every = 2.4 },
	Wood = { effect = "roll_turf", from = 42, every = 2.6 },
	Stone = { effect = "roll_turf", from = 42, every = 2.6 },
	Metal = { effect = "roll_metal", from = 40, every = 2.4 },
	Sand = { effect = "roll_sand", from = 2.5, every = 1 },
	Rough = { effect = "roll_rough", from = 7, every = 1.3 },
	Mud = { effect = "roll_mud", from = 2.5, every = 0.9 },
	Ice = { effect = "roll_ice", from = 11, every = 1.8 },
}

local Grounds = {}

local cache: { [string]: Color3 } = {}

function Grounds.colour(surface: number, course: string): Color3
	local name = Surfaces.get(surface).name
	local key = `{name} {course}`
	local known = cache[key]
	if not known then
		local hex = COLOURS[name]
		if name == "Turf" then
			hex = LANE[course] or LANE.clover
		elseif name == "Rough" then
			hex = ROUGH[course] or COLOURS.Rough
		end
		known = Color3.fromHex(hex or WALL[course] or WALL.clover)
		cache[key] = known
	end
	return known
end

function Grounds.roll(surface: number): Roll?
	return ROLLS[Surfaces.get(surface).name]
end

return Grounds
