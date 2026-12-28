--!strict
--[[
	Labels. `kind` is one of "title" (round toy letters, also for numbers), "body", "strong" and "clock"
	(digits that do not jump). Without a size a label is as large as its text.
]]

local Theme = require(script.Parent.Theme)
local make = require(script.Parent.Make)

export type Kind = "title" | "body" | "strong" | "clock"

local function text(kind: Kind, words: string, props: make.Props?): TextLabel
	local all: make.Props = { FontFace = (Theme.fonts :: any)[kind], Text = words }
	for name, value in props or {} do
		all[name] = value
	end
	if not all.Size and not all.AutomaticSize then
		all.AutomaticSize = Enum.AutomaticSize.XY
	end
	return make("TextLabel", all)
end

return text
