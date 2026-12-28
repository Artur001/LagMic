--!strict
--[[
	Turns fingers and mouse buttons into a pull on the ball and into camera movement. Pure maths, no Instances.

	What a pointer does is decided once, when it lands, and never changes until it is lifted: "shot" pulls the ball,
	"orbit" turns the camera, two orbiting fingers zoom. That is what keeps aiming and looking apart.
	Angles are radians and grow to the left, like the camera's yaw.
]]

export type Role = "shot" | "orbit" | "none"

export type Pointer = {
	role: Role,
	x: number,
	y: number,
	startX: number,
	startY: number,
}

export type Setup = {
	dead: number, -- px of pull that still mean "no shot"
	full: number, -- px of pull for 100 % power
	invert: boolean, -- push towards the target instead of pulling back
}

type Data = {
	pointers: { [any]: Pointer },
	shot: Pointer?,
	setup: Setup,
	-- Camera movement collected since the last take():
	turnX: number, -- px
	turnY: number,
	zoom: number, -- multiply the distance by this
	panX: number, -- px that two fingers moved together
	panY: number,
	-- The last aims, newest at `head`:
	times: { number },
	turns: { number },
	powers: { number },
	head: number,
}

local Gesture = {}
Gesture.__index = Gesture

export type Gesture = typeof(setmetatable({} :: Data, Gesture))

local HISTORY = 48
-- Near straight back the aim follows the pull only gently, that makes long putts exact. Further out it follows fully,
-- so every direction can be reached without turning the camera.
local GENTLE = 0.35
local NEAR, FAR = math.rad(20), math.rad(70)

function Gesture.new(): Gesture
	return setmetatable(
		{
			pointers = {},
			shot = nil,
			setup = { dead = 8, full = 160, invert = false },
			turnX = 0,
			turnY = 0,
			zoom = 1,
			panX = 0,
			panY = 0,
			times = table.create(HISTORY, -math.huge),
			turns = table.create(HISTORY, 0),
			powers = table.create(HISTORY, 0),
			head = 1,
		} :: Data,
		Gesture
	)
end

-- How far to turn from the camera's direction for a pull of (dx, dy) px, dy grows downwards.
function Gesture.bend(dx: number, dy: number): number
	local angle = math.atan2(dx, dy)
	local t = math.clamp((math.abs(angle) - NEAR) / (FAR - NEAR), 0, 1)
	return angle * (GENTLE + (1 - GENTLE) * t * t * (3 - 2 * t))
end

-- The two orbiting fingers, when there are exactly two.
local function pair(self: Gesture): (Pointer?, Pointer?)
	local first, second, count = nil, nil, 0
	for _, pointer in self.pointers do
		if pointer.role == "orbit" then
			count += 1
			if count == 1 then
				first = pointer
			else
				second = pointer
			end
		end
	end
	if count == 2 then
		return first, second
	end
	return nil, nil
end

function Gesture.began(self: Gesture, id: any, x: number, y: number, role: Role)
	local pointer: Pointer = { role = role, x = x, y = y, startX = x, startY = y }
	self.pointers[id] = pointer
	if role == "shot" then
		self.shot = pointer
		self:forget()
	end
end

function Gesture.moved(self: Gesture, id: any, x: number, y: number)
	local pointer = self.pointers[id]
	if not pointer then
		return
	end
	local dx, dy = x - pointer.x, y - pointer.y
	if pointer.role == "orbit" then
		local first, second = pair(self)
		if first and second then
			local other = if pointer == first then second else first
			local before = math.max(math.sqrt((pointer.x - other.x) ^ 2 + (pointer.y - other.y) ^ 2), 20)
			local after = math.max(math.sqrt((x - other.x) ^ 2 + (y - other.y) ^ 2), 20)
			self.zoom *= before / after
			self.panX += dx / 2
			self.panY += dy / 2
		else
			self.turnX += dx
			self.turnY += dy
		end
	end
	pointer.x, pointer.y = x, y
end

-- Lifts a pointer. Returns the role it had.
function Gesture.ended(self: Gesture, id: any): Role
	local pointer = self.pointers[id]
	if not pointer then
		return "none"
	end
	self.pointers[id] = nil
	if pointer == self.shot then
		self.shot = nil
	end
	return pointer.role
end

-- The pull right now: how far to turn from the camera's direction, and power 0 to 1. Power 0 inside the dead zone.
function Gesture.pull(self: Gesture): (number, number)
	local pointer = self.shot
	if not pointer then
		return 0, 0
	end
	local setup = self.setup
	local dx, dy = pointer.x - pointer.startX, pointer.y - pointer.startY
	if setup.invert then
		dx, dy = -dx, -dy
	end
	local length = math.sqrt(dx * dx + dy * dy)
	if length <= setup.dead then
		return 0, 0
	end
	return Gesture.bend(dx, dy), math.clamp((length - setup.dead) / (setup.full - setup.dead), 0.001, 1)
end

-- The pull will not become a shot any more; its finger does nothing until it is lifted.
function Gesture.drop(self: Gesture)
	local pointer = self.shot
	if pointer then
		pointer.role = "none"
		self.shot = nil
	end
	self:forget()
end

-- Remembers an aim, so that recall() can look back.
function Gesture.note(self: Gesture, time: number, turn: number, power: number)
	self.head = self.head % HISTORY + 1
	self.times[self.head], self.turns[self.head], self.powers[self.head] = time, turn, power
end

function Gesture.forget(self: Gesture)
	for i = 1, HISTORY do
		self.times[i] = -math.huge
	end
end

--[[
	The aim a moment ago. A finger that is lifted jerks a little, so a shot takes the aim from just before. A pull that
	did not exist yet at that moment (a quick flick) uses its newest aim. Power 0 means there was none at all.
]]
function Gesture.recall(self: Gesture, time: number): (number, number)
	local index = self.head
	local newest: number? = nil
	for _ = 1, HISTORY do
		if self.times[index] == -math.huge then
			break
		end
		if self.powers[index] > 0 then
			if self.times[index] <= time then
				return self.turns[index], self.powers[index]
			end
			newest = newest or index
		elseif self.times[index] <= time then
			break
		end
		index = if index == 1 then HISTORY else index - 1
	end
	if newest then
		return self.turns[newest], self.powers[newest]
	end
	return 0, 0
end

-- Is anything on the screen or held down?
function Gesture.busy(self: Gesture): boolean
	return next(self.pointers) ~= nil
end

-- Forgets the camera movement after it was used.
function Gesture.settle(self: Gesture)
	self.turnX, self.turnY, self.zoom, self.panX, self.panY = 0, 0, 1, 0, 0
end

function Gesture.clear(self: Gesture)
	table.clear(self.pointers)
	self.shot = nil
	self:settle()
	self:forget()
end

return Gesture
