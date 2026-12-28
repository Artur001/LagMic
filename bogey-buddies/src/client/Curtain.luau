--!strict
--[[
	The loading screen (src/first/Loading.client.luau) as the game sees it. The first picture of a game should be a whole
	world and not one that grows piece by piece, so the first place waits behind the curtain until it stands and its meshes
	and pictures have arrived. On a slow connection the curtain goes up after PATIENCE, and the rest comes later.
]]

local Players = game:GetService("Players")

local Art = require(script.Parent.Art)
local HoleBuilder = require(script.Parent.World.HoleBuilder)
local Preload = require(script.Parent.Preload)

local Curtain = {}

local PATIENCE = 8 -- seconds
local STANDS = 0.4 -- how much of the way is done when everything is built
local PICTURES = { "icons", "icons_color" } -- what the interface needs at once

local function screen(): Instance?
	local gui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	return if gui then gui:FindFirstChild("Loading") else nil
end

-- True as long as nobody can see the game.
function Curtain.isDown(): boolean
	local loading = screen()
	return loading ~= nil and not loading:GetAttribute("Lifting")
end

local function tell(share: number)
	local loading = screen()
	if loading then
		loading:SetAttribute("Share", math.max(share, loading:GetAttribute("Share") :: number? or 0))
	end
end

-- Waits until this place can be shown.
function Curtain.wait(built: HoleBuilder.BuiltHole, course: string)
	local deadline = os.clock() + PATIENCE
	local ready = false
	task.spawn(function()
		if built:wait() then
			tell(STANDS)
			Preload.hole(built.model, course, Art.get(), PICTURES, function(share)
				tell(STANDS + (0.95 - STANDS) * share)
			end)
		end
		ready = true
	end)
	while not ready and Curtain.isDown() and os.clock() < deadline do
		task.wait()
	end
end

-- Up it goes. Returns when it begins to move, so that whatever starts now is seen from the beginning.
function Curtain.lift()
	tell(1)
	while Curtain.isDown() do
		task.wait()
	end
end

return Curtain
