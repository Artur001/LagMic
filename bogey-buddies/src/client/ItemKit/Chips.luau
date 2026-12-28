--!strict
-- A handful of little felt chips that burst out of something: an opened box, broken ice, a ball that changes its shape.

local Quality = require(script.Parent.Parent.Quality)
local Toy = require(script.Parent.Toy)

type Chip = {
	toy: Toy.Toy,
	pos: Vector3,
	speed: Vector3,
	turn: CFrame,
	spin: Vector3,
	age: number,
	life: number,
	size: number,
}

local GRAVITY = 42
local NUMBER = { 5, 8, 12 } -- by quality level
local MOST = 60

local Chips = {}

local chips: { Chip } = {}
local random = Random.new()

-- `colours` take turns. `force` 1 is an opened box.
function Chips.burst(pos: Vector3, colours: { Color3 }, force: number)
	for i = 1, NUMBER[Quality.level] do
		if #chips >= MOST then
			return
		end
		local angle = (i + random:NextNumber()) * 2.4
		local out = random:NextNumber(3, 7)
		table.insert(chips, {
			toy = Toy.take("chip", colours[i % #colours + 1]),
			pos = pos,
			speed = Vector3.new(math.cos(angle) * out, random:NextNumber(8, 15), math.sin(angle) * out)
				* force,
			turn = CFrame.Angles(angle, angle * 2, 0),
			spin = Vector3.new(random:NextNumber(-9, 9), random:NextNumber(-9, 9), random:NextNumber(-9, 9)),
			age = 0,
			life = random:NextNumber(0.45, 0.75),
			size = random:NextNumber(0.7, 1.2),
		})
	end
end

function Chips.update(dt: number)
	for index = #chips, 1, -1 do
		local chip = chips[index]
		chip.age += dt
		if chip.age >= chip.life then
			Toy.give(chip.toy)
			chips[index] = chips[#chips]
			chips[#chips] = nil
		else
			chip.speed -= Vector3.new(0, GRAVITY * dt, 0)
			chip.pos += chip.speed * dt
			chip.turn *= CFrame.Angles(chip.spin.X * dt, chip.spin.Y * dt, chip.spin.Z * dt)
			local left = 1 - chip.age / chip.life
			local size = chip.size * math.min(left * 2.5, 1)
			Toy.place(chip.toy, CFrame.new(chip.pos) * chip.turn, size, size)
		end
	end
end

function Chips.clear()
	for _, chip in chips do
		Toy.give(chip.toy)
	end
	table.clear(chips)
end

return Chips
