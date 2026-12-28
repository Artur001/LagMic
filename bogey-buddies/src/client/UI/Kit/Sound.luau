--!strict
-- Clicks and other sounds of the interface. Silent as long as the sound controller is not there.

local others = require(script.Parent.Parent.Others)

local function play(name: string)
	local sounds: any = others("Sounds")
	if sounds then
		sounds.play(name)
	end
end

return play
