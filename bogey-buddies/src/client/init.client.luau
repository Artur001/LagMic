--!strict
-- Starts the client: every module in Controllers is one part of it (see Shared/Boot).

-- Everything that belongs to the place has arrived after this, so no module needs to wait for another one.
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")

require(ReplicatedStorage.Shared.Boot).run("client", script.Controllers)
