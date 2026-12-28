--!strict
-- Answers at once. A client asks every few seconds to find out whether its connection still works.

local Channel = require(script.Parent.Channel)

local Echo = {}

function Echo.init()
	Channel.onRequest("Echo", function()
		return true, nil
	end)
end

return Echo
