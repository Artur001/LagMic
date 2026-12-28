--!strict
--[[
	Everything that lives in the Roblox cloud rather than on one server: data stores, memory stores,
	message topics, badges, teleport settings. Included once per process, so a second session finds
	what the first one saved. Each service keeps its part under its own name and creates it on demand;
	session:clearCloud() empties the table.
]]
return {} :: { [string]: any }
