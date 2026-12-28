--!strict
-- The toy spring that throws a ball up: it snaps open under the ball, wobbles and is gone.

local Toy = require(script.Parent.Toy)

type Spring = { toy: Toy.Toy, frame: CFrame, age: number }

local OPEN, STAY, LIFE = 0.1, 0.38, 0.55

local Springs = {}

local springs: { Spring } = {}

-- `floor`: the point below the ball, in the world.
function Springs.jump(floor: Vector3)
	table.insert(springs, { toy = Toy.take("item_spring"), frame = CFrame.new(floor), age = 0 })
end

function Springs.update(dt: number)
	for index = #springs, 1, -1 do
		local spring = springs[index]
		spring.age += dt
		local age = spring.age
		if age >= LIFE then
			Toy.give(spring.toy)
			table.remove(springs, index)
		else
			local height = if age < OPEN
				then 0.3 + 1.5 * age / OPEN
				else 1.2 + 0.6 * math.cos((age - OPEN) * 42) * math.exp(-(age - OPEN) * 9)
			local width = if age < STAY then 1.1 else 1.1 * (LIFE - age) / (LIFE - STAY)
			Toy.place(spring.toy, spring.frame, width, height * width)
		end
	end
end

function Springs.clear()
	for _, spring in springs do
		Toy.give(spring.toy)
	end
	table.clear(springs)
end

return Springs
