--!strict
--[[
	The view in a headset. The player sits at a place and the course lies in front like a big toy on a table. The place
	never glides: it stands still while the ball rolls, and changes with a short blink only when the ball rests somewhere
	else, the player turns, or the ball would leave the picture. Looking around is done with the head.
]]

local VRService = game:GetService("VRService")

local View = require(script.Parent.View)

type Data = {
	place: CFrame?, -- where the head rests; always level, the horizon must not tilt
	blink: number, -- 0 clear, 1 dark
	closing: boolean,
	stayed: number, -- seconds at this place
	curtain: ColorCorrectionEffect,
}

export type Wish = {
	at: Vector3, -- what to look at
	yaw: number,
	size: number, -- 1 is the usual distance
	resting: boolean, -- it does not move: sit properly behind it
	way: Vector3?, -- where it moves to, to sit behind it when it gets out of sight
	clear: ((eye: Vector3) -> boolean)?, -- whether it can be seen from there
}

local Seat = {
	-- One stud looks 0.3 m / 8 wide: the ball is as large as a real golf ball and a hole as long as a dining table.
	SCALE = 8,
}
Seat.__index = Seat

export type Seat = typeof(setmetatable({} :: Data, Seat))

local BACK, UP = 22, 13
local HEIGHTS = { 1, 1.4, 1.9, 2.5 } -- tried one after the other until the ball can be seen
local CLOSE_TIME, OPEN_TIME = 0.1, 0.18
local NEAR_ENOUGH, SAME_WAY = 4, math.rad(25)
local TOO_CLOSE, TOO_FAR = 6, 80
local ASIDE, IN_FRONT = math.cos(math.rad(52)), math.cos(math.rad(28))
local REST = 1.5 -- seconds between two changes while the ball rolls

function Seat.new(): Seat
	local curtain = Instance.new("ColorCorrectionEffect")
	curtain.Name = "Blink"
	curtain.Enabled = false
	return setmetatable(
		{ place = nil, blink = 0, closing = false, stayed = 0, curtain = curtain } :: Data,
		Seat
	)
end

-- The head decides how large everything looks: as a toy while putting, as large as the avatar in the clubhouse.
function Seat.toy(camera: Camera, toy: boolean)
	VRService.AutomaticScaling = if toy then Enum.VRScaling.Off else Enum.VRScaling.World
	-- Leaning into a tree of a toy landscape should not turn everything dark.
	VRService.FadeOutViewOnCollision = not toy
	if toy then
		camera.HeadScale = Seat.SCALE
	end
end

local function proper(wish: Wish): CFrame
	local rotation = CFrame.fromOrientation(0, wish.yaw, 0)
	local back = wish.at - rotation.LookVector * (BACK * wish.size)
	local place = back + Vector3.new(0, UP * wish.size, 0)
	for _, height in HEIGHTS do
		place = back + Vector3.new(0, UP * wish.size * height, 0)
		if not wish.clear or wish.clear(place) then
			break
		end
	end
	return rotation + place
end

local function lost(self: Seat, place: CFrame, at: Vector3): boolean
	if self.stayed < REST then
		return false
	end
	local way = (at - place.Position) * Vector3.new(1, 0, 1)
	local distance = vector.magnitude(way)
	return distance < TOO_CLOSE or distance > TOO_FAR or way:Dot(place.LookVector) < distance * ASIDE
end

-- Sits down somewhere else, whatever is in sight: another hole, another ball.
function Seat.move(self: Seat)
	self.closing = true
end

-- Where the camera is this frame.
function Seat.update(self: Seat, dt: number, wish: Wish, camera: Camera): CFrame
	local place = self.place
	self.stayed += dt
	if place and not self.closing then
		local yaw = View.yawOf(place.LookVector)
		if wish.resting then
			local turned = math.abs(View.turn(wish.yaw, yaw)) > SAME_WAY
			local there = wish.at - CFrame.fromOrientation(0, wish.yaw, 0).LookVector * (BACK * wish.size)
			local moved = vector.magnitude((there - place.Position) * Vector3.new(1, 0, 1)) > NEAR_ENOUGH
			-- A small turn while aiming moves only the line, the player sits still.
			local way = (wish.at - place.Position) * Vector3.new(1, 0, 1)
			local near = vector.magnitude(way)
			local kept = math.abs(near - BACK * wish.size) < NEAR_ENOUGH
				and way:Dot(place.LookVector) > near * IN_FRONT
			self.closing = turned or (moved and not kept)
		else
			self.closing = lost(self, place, wish.at)
		end
	end
	if self.closing then
		self.blink = math.min(self.blink + dt / CLOSE_TIME, 1)
		if self.blink >= 1 or not place then
			local way = wish.way
			if not wish.resting and way and way.X * way.X + way.Z * way.Z > 1 then
				wish.yaw = View.yawOf(way)
			end
			place = proper(wish)
			self.place, self.closing, self.stayed = place, false, 0
		end
	elseif self.blink > 0 then
		self.blink = math.max(self.blink - dt / OPEN_TIME, 0)
	end

	local curtain = self.curtain
	if curtain.Parent ~= camera then
		curtain.Parent = camera
	end
	curtain.Enabled = self.blink > 0
	curtain.Brightness = -self.blink
	return place :: CFrame
end

return Seat
