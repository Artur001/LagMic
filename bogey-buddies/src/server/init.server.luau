--!strict
-- Starts the server: every module in Services is one part of it (see Shared/Boot).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Avatars appear when Gallery decides where.
Players.CharacterAutoLoads = false

require(ReplicatedStorage.Shared.Boot).run("server", script.Services)
