--!strict
--[[
	In a headset the pull can also be made with the arm: hold the button, draw the hand back like a bowstring, let go.
	Whoever touches the stick during a pull aims with the stick only, so that a trembling hand spoils nothing.
]]

local VRService = game:GetService("VRService")

local HandPull = {}

-- In studs of the real room, about 0.3 m each.
local DEAD, FULL = 0.25, 1.3

local start: Vector3? = nil
local stick = false
local hand = Enum.UserCFrame.RightHand

local function place(): Vector3
	return VRService:GetUserCFrame(hand).Position
end

-- `left`: the button that is held belongs to the left hand.
function HandPull.begin(left: boolean)
	hand = if left then Enum.UserCFrame.LeftHand else Enum.UserCFrame.RightHand
	start, stick = place(), false
end

function HandPull.stop()
	start = nil
end

-- The stick was moved: it aims for the rest of this pull.
function HandPull.useStick()
	stick = true
end

-- How far the hand was drawn to the right and back, and the power 0 to 1.
function HandPull.read(): (number, number, number)
	local from = start
	if not from or stick then
		return 0, 0, 0
	end
	local way = place() - from
	local length = math.sqrt(way.X * way.X + way.Z * way.Z)
	if length <= DEAD then
		return 0, 0, 0
	end
	return way.X, way.Z, math.clamp((length - DEAD) / (FULL - DEAD), 0.001, 1)
end

return HandPull
