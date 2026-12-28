--[[
	Random numbers that are the same on every computer and in every run.
]]

local Dice = {}

-- Returns a function that gives numbers from 0 up to but not including 1.
function Dice.new(seed)
	local state = (seed * 7919 + 104729) % 2147483646 + 1
	return function()
		state = state * 48271 % 2147483647
		return (state - 1) / 2147483646
	end
end

return Dice
