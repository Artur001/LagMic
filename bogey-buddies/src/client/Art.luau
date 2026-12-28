--!strict
--[[
	The one art library of this client: our own meshes, textures and pictures, as far as they were
	imported. The first call waits until the game has arrived.
]]

local ArtLibrary = require(script.Parent.World.ArtLibrary)

local Art = {}

local library: ArtLibrary.ArtLibrary? = nil
local loading = false
local waiting: { thread } = {}

function Art.get(): ArtLibrary.ArtLibrary
	if library then
		return library
	elseif loading then
		table.insert(waiting, coroutine.running())
		coroutine.yield()
	else
		loading = true
		library = ArtLibrary.load()
		for _, thread in waiting do
			task.spawn(thread)
		end
	end
	return (library :: any) :: ArtLibrary.ArtLibrary
end

return Art
