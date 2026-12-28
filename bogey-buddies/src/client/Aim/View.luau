--!strict
--[[
	Camera geometry without a camera: where to stand to look at something, and where a point ends up on the screen.
	The game needs both before the engine has drawn a frame, for example when a tap ends the flight over a hole and
	has to know at once whether it hit the ball.
]]

local View = {}

-- yaw 0 looks along -Z and grows to the left; pitch is how steeply it looks down. Radians.
function View.behind(focus: Vector3, yaw: number, pitch: number, distance: number): CFrame
	local rotation = CFrame.fromOrientation(-pitch, yaw, 0)
	return rotation + (focus - rotation.LookVector * distance)
end

-- The level direction of a yaw.
function View.level(yaw: number): Vector3
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

function View.yawOf(direction: Vector3): number
	return math.atan2(-direction.X, -direction.Z)
end

-- The shortest way from one angle to another, -pi to pi.
function View.turn(from: number, to: number): number
	return (to - from + math.pi) % (2 * math.pi) - math.pi
end

-- A point in pixels from the top left corner of the picture, and how far in front of the camera it is (negative: behind).
function View.project(frame: CFrame, fov: number, size: Vector2, point: Vector3): (number, number, number)
	local inside = frame:PointToObjectSpace(point)
	local depth = -inside.Z
	local scale = size.Y / 2 / math.tan(math.rad(fov) / 2) / math.max(math.abs(depth), 0.01)
	return size.X / 2 + inside.X * scale, size.Y / 2 - inside.Y * scale, depth
end

-- How many pixels one stud is at a distance.
function View.pixels(fov: number, size: Vector2, depth: number): number
	return size.Y / 2 / math.tan(math.rad(fov) / 2) / math.max(depth, 0.01)
end

return View
