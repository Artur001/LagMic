--!strict
--[[
	The one art library of this client: our own meshes, textures and pictures, as far as they were imported and Roblox hands
	them out. The first call waits until the game has arrived, and until it is known whether the balls and the pictures of
	the interface can be had. Whoever checks that for itself later on, as Controllers/Holes does, gets it sooner.
]]

local ArtLibrary = require(script.Parent.World.ArtLibrary)
local Preload = require(script.Parent.Preload)

local Art = {}

local PATIENCE = 4 -- seconds; the loading screen has more to wait for

local library: ArtLibrary.ArtLibrary? = nil
local loading, checked = false, false

local function load()
	local new = ArtLibrary.load()
	library = new
	local deadline = os.clock() + PATIENCE
	task.spawn(function()
		Preload.basics(new)
		checked = true
	end)
	while not checked and os.clock() < deadline do
		task.wait()
	end
	checked = true
end

function Art.get(isEarly: boolean?): ArtLibrary.ArtLibrary
	if not loading then
		loading = true
		task.spawn(load)
	end
	while not library or not (checked or isEarly) do
		task.wait()
	end
	return library :: ArtLibrary.ArtLibrary
end

return Art
