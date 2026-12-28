--!strict
--[[
	Things in the clubhouse answer when somebody touches them: they wobble and squeak, and a trampoline throws the player's
	avatar into the air. The scenery has no collisions, so this compares the avatar's place with the boxes of the props.
]]

local HoleBuilder = require(script.Parent.Parent.Parent.World.HoleBuilder)
local Kit = require(script.Parent.Parent.Parent.UI.Kit)

type Toy = {
	model: Model,
	pivot: CFrame,
	box: CFrame,
	half: Vector3,
	springy: boolean,
	inside: boolean,
	wobble: number, -- seconds since the touch
	axis: Vector3, -- of the tilt, in the world
}

type Data = { built: HoleBuilder.BuiltHole, toys: { Toy }, known: number, rested: number }

local Toys = {}
Toys.__index = Toys

export type Toys = typeof(setmetatable({} :: Data, Toys))

local BIGGEST = 13 -- studs: a house does not wobble
local REACH = 1.1 -- an avatar is this wide around its middle
local WOBBLE, TILT, SWINGS = 0.8, math.rad(8), 3.2
local THROW = 78 -- studs per second: about three avatars high
local PAUSE = 0.35

function Toys.new(built: HoleBuilder.BuiltHole): Toys
	return setmetatable({ built = built, toys = {}, known = 0, rested = 0 } :: Data, Toys)
end

-- The scenery grows bit by bit; new props are added at the end of the list.
function Toys._search(self: Toys)
	local props = self.built.props
	for index = self.known + 1, #props do
		local marker = props[index]
		local box, size = marker.model:GetBoundingBox()
		if not marker.moving and math.max(size.X, size.Y, size.Z) <= BIGGEST then
			table.insert(self.toys, {
				model = marker.model,
				pivot = marker.model:GetPivot(),
				box = box,
				half = size / 2,
				springy = string.find(marker.prop, "trampoline") ~= nil,
				inside = false,
				wobble = WOBBLE,
				axis = Vector3.xAxis,
			})
		end
	end
	self.known = #props
end

local function throw(root: BasePart)
	local speed = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(speed.X, THROW, speed.Z)
	local humanoid = (root.Parent :: Instance):FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
end

local function touch(toy: Toy, root: BasePart, calm: boolean)
	local away: Vector3 = (toy.pivot.Position - root.Position) * Vector3.new(1, 0, 1)
	toy.axis = if away.Magnitude > 0.1 then away.Unit:Cross(-Vector3.yAxis) else Vector3.xAxis
	toy.wobble = if calm or toy.springy then WOBBLE else 0
	Kit.sound(if toy.springy then "trampoline" else "boing")
end

-- Every frame, with the root part of the player's own avatar.
function Toys.step(self: Toys, root: BasePart?, dt: number, calm: boolean)
	if #self.built.props > self.known then
		self:_search()
	end
	self.rested += dt
	local at = if root then root.Position else nil
	for _, toy in self.toys do
		if at and root then
			local offset = toy.box:PointToObjectSpace(at)
			local half = toy.half
			local flat = math.abs(offset.X) < half.X + REACH and math.abs(offset.Z) < half.Z + REACH
			-- The soles are about three studs below the middle of an avatar.
			local inside = flat and offset.Y > -half.Y and offset.Y < half.Y + 3.4
			if inside and toy.springy then
				local onTop = math.abs(offset.X) < half.X and math.abs(offset.Z) < half.Z
				if onTop and self.rested > PAUSE and root.AssemblyLinearVelocity.Y < 5 then
					self.rested = 0
					touch(toy, root, calm)
					throw(root)
				end
			elseif inside and not toy.inside then
				touch(toy, root, calm)
			end
			toy.inside = inside
		end
		if toy.wobble < WOBBLE then
			toy.wobble = math.min(toy.wobble + dt, WOBBLE)
			local left = 1 - toy.wobble / WOBBLE
			local angle = TILT * left * left * math.sin(toy.wobble * SWINGS * 2 * math.pi)
			local place = toy.pivot.Position
			toy.model:PivotTo(CFrame.new(place) * CFrame.fromAxisAngle(toy.axis, angle) * toy.pivot.Rotation)
		end
	end
end

return Toys
