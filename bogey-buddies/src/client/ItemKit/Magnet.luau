--!strict
--[[
	A cup that pulls: painted dashes run into it from all sides, and from every pulled ball that is close enough to feel it.
]]

local Toy = require(script.Parent.Toy)

local RAYS, OUTER, INNER = 10, 4.8, 1.45
local LINE, GAP = 3, 1.5
local MOST = RAYS + 4 * LINE
local TURN = 2 * math.pi / RAYS

local Magnet = {}

local rays: { Toy.Toy } = {}
local used = 0
local strength = 0

local function draw(frame: CFrame, size: number)
	if used >= MOST then
		return
	end
	used += 1
	local ray = rays[used]
	if not ray then
		ray = Toy.take("magnet_ray")
		rays[used] = ray
	end
	Toy.place(ray, frame, size, size)
end

local function dropFrom(first: number)
	for index = #rays, first, -1 do
		Toy.give(rays[index])
		rays[index] = nil
	end
end

-- Thin at both ends of its way.
local function swell(share: number): number
	return math.min(math.sin(share * math.pi) * 1.5, 1)
end

--[[
	`balls`: pulled balls that roll, in the world. `on`: whether anybody's next shot is pulled. `cup` stands on the floor in
	the middle of the cup, its Y axis is the direction of the floor.
]]
function Magnet.update(
	dt: number,
	time: number,
	cup: CFrame,
	on: boolean,
	balls: { Vector3 },
	reach: number,
	calm: boolean
)
	used = 0
	strength = math.clamp(strength + (if on then dt else -dt) * 4, 0, 1)
	if strength > 0 then
		local pace = if calm then 0.35 else 0.9
		for i = 1, RAYS do
			local share = (time * pace + (i % 2) * 0.5) % 1
			local distance = OUTER + (INNER - OUTER) * share
			local frame = cup * CFrame.Angles(0, i * TURN, 0) * CFrame.new(0, 0.07, distance)
			draw(frame, swell(share) * strength)
		end
		for _, ball in balls do
			local away = ball - cup.Position
			local distance = away.Magnitude
			if distance > INNER + 1 and distance < reach then
				local toCup = CFrame.lookAt(cup.Position, ball) * CFrame.Angles(0, math.pi, 0)
				local step = (time * 3) % 1
				for i = 1, LINE do
					local place = distance - (i - 1 + step) * GAP - 0.8
					if place > INNER then
						draw(toCup * CFrame.new(0, 0.15, place), 0.9)
					end
				end
			end
		end
	end
	if #rays > used then
		dropFrom(used + 1)
	end
end

function Magnet.clear()
	strength = 0
	dropFrom(1)
end

return Magnet
