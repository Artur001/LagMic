--!strict
--[[
	What the host of a private room may change. The settings are attributes of ReplicatedStorage.Match (House...), so
	that everybody sees them, and go into Match.house. "mode" means: as the mode of the match says.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Match = require(script.Parent.Parent.Match)

export type Rules = { [string]: any }

local HouseRules = {}

-- By name: what is allowed, and the value of a new room.
local CHOICES: { [string]: { any } } = {
	holes = { 9, 3, 18 },
	clock = { 1, 2, 0 }, -- times the usual time, 0 = no clock
	strokes = { "mode", 6, 8, 10, 12, 15, 20 },
	bumps = { "mode", true, false },
	bots = { false, true },
	voting = { false, true }, -- false: the host picks the next course
	friends = { true, false }, -- friends of the players may come in without the code
}

local current: Rules = {}

local function own(value: any): any
	return if value == "mode" then nil else value
end

local function use()
	local house = Match.house
	house.holes = current.holes
	house.clock = current.clock
	house.strokeLimit = own(current.strokes)
	house.collisions = own(current.bumps)
	house.bots = current.bots
	house.voting = current.voting
	for name, value in current do
		local title = string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2)
		ReplicatedStorage.Match:SetAttribute(`House{title}`, value)
	end
end

-- Takes over every setting that is allowed and ignores the rest. Returns whether there was any.
function HouseRules.change(wishes: unknown): boolean
	local any = false
	if type(wishes) == "table" then
		for name, choices in CHOICES do
			local wish = (wishes :: any)[name]
			if wish ~= nil and table.find(choices, wish) then
				current[name] = wish
				any = true
			end
		end
	end
	if any then
		use()
	end
	return any
end

function HouseRules.reset()
	for name, choices in CHOICES do
		current[name] = choices[1]
	end
	use()
end

function HouseRules.all(): Rules
	return table.clone(current)
end

return HouseRules
