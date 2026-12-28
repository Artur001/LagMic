--!strict
--[[
	What the balls look like.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BallSim = require(ReplicatedStorage.Shared.Physics.BallSim)
local Frame = require(script.Parent.Parent.Frame)
local Holes = require(script.Parent.Holes)

local Balls = {}

local parts: { [number]: Part } = {}

local function makePart(): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = workspace
	return part
end

function Balls.start()
	Frame.on("Balls", function()
		local hole = Holes.current
		local tracks = if hole then hole.sim.tracks else {}
		for id, part in parts do
			if not tracks[id] then
				part:Destroy()
				parts[id] = nil
			end
		end
		if hole then
			for id, track in tracks do
				local part = parts[id] or makePart()
				parts[id] = part
				part.Position = hole.origin + track.pos
				part.Transparency = if track.ball and track.ball.state == BallSim.SUNK then 1 else 0
			end
		end
	end)
end

return Balls
