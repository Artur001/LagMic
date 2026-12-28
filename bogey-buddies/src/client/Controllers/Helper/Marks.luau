--!strict
--[[
	The small sign next to a name: a mitten for somebody who plays with a lot of help, a feather for somebody who plays
	without any. Both are something to be happy about; "a little help" is the usual thing and has no sign.
]]

local Client = script.Parent.Parent.Parent
local Pictures = require(Client.UI.Pages.Pictures)
local State = require(script.Parent.Parent.State)

local Marks = {}

-- Which sign a racer wears, nil for none. Practice opponents do not wear one.
function Marks.of(record: State.Record): string?
	local help = record:GetAttribute("Help")
	return if (help == "big" or help == "none") and not record:GetAttribute("Bot")
		then help :: string
		else nil
end

-- `size`: height in units.
function Marks.new(help: string, size: number): Frame
	local gui = Pictures.help(help, { Name = "HelpMark", Size = UDim2.fromOffset(size * 5 / 3, size) })
	return gui
end

return Marks
