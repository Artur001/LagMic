--!strict
--[[
	The six channels between server and clients (created by the project file). What travels through
	them is described in docs/ARCHITECTURE.md.
]]

local folder = game:GetService("ReplicatedStorage"):WaitForChild("Remotes")

return {
	Shot = folder:WaitForChild("Shot") :: RemoteEvent,
	Ball = folder:WaitForChild("Ball") :: RemoteEvent,
	Snapshot = folder:WaitForChild("Snapshot") :: UnreliableRemoteEvent,
	Action = folder:WaitForChild("Action") :: RemoteEvent,
	Notify = folder:WaitForChild("Notify") :: RemoteEvent,
	Request = folder:WaitForChild("Request") :: RemoteFunction,
}
