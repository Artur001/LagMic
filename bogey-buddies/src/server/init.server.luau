--!strict
-- Starts the server: every module in Services is one part of it (see Shared/Boot).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Avatars appear when Gallery decides where.
Players.CharacterAutoLoads = false

-- The hole that one sees in Studio while nobody plays (tools/showcase.sh).
local showcase = workspace:FindFirstChild("Showcase")
if showcase then
	showcase:Destroy()
end

require(ReplicatedStorage.Shared.Boot).run("server", script.Services)
