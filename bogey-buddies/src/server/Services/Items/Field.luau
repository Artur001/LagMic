--!strict
--[[
	What party items leave on the lane: item boxes and goo puddles.

	Clients see them as Configurations in ReplicatedStorage.Match.Field, whose attribute `Serial` tells which hole they
	belong to (the same number as HoleSerial). Positions are in hole space.

		Kind   "Box" or "Goo"
		Pos    the point on the floor
		Open   box: false while it is gone
		Up, By goo: direction of the floor, id of the racer who left it
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PhysicsConfig = require(ReplicatedStorage.Shared.Physics.PhysicsConfig)

export type Box = { pos: Vector3, record: Configuration, back: number } -- `back`: clock at which it returns, 0 = it is there
export type Goo = { pos: Vector3, record: Configuration, ends: number, by: number }

local BOX_REACH, BOX_HEIGHT = 1.75, 2.4
local GOO_REACH, GOO_HEIGHT = 1.6, 1.1
local BOX_PAUSE = 6 * PhysicsConfig.TICK_RATE

local Field = {
	boxes = {} :: { Box },
	puddles = {} :: { Goo },
}

local folder = Instance.new("Configuration")
folder.Name = "Field"

local function thing(kind: string, pos: Vector3): Configuration
	local record = Instance.new("Configuration")
	record.Name = kind
	record:SetAttribute("Kind", kind)
	record:SetAttribute("Pos", pos)
	return record
end

-- Whether the way a ball took since the last look comes near a point on the floor.
local function passes(from: Vector3, to: Vector3, point: Vector3, reach: number, height: number): boolean
	local way, start = to - from, from - point
	local length = way:Dot(way)
	local nearest = start + way * (if length > 0 then math.clamp(-start:Dot(way) / length, 0, 1) else 0)
	return math.abs(nearest.Y) <= height and nearest.X * nearest.X + nearest.Z * nearest.Z <= reach * reach
end

function Field.init()
	folder:SetAttribute("Serial", 0)
	folder.Parent = ReplicatedStorage.Match
end

function Field.clear(serial: number)
	table.clear(Field.boxes)
	table.clear(Field.puddles)
	folder:ClearAllChildren()
	folder:SetAttribute("Serial", serial)
end

function Field.addBox(pos: Vector3)
	local record = thing("Box", pos)
	record:SetAttribute("Open", true)
	record.Parent = folder
	table.insert(Field.boxes, { pos = pos, record = record, back = 0 })
end

function Field.addGoo(pos: Vector3, up: Vector3, by: number, ends: number)
	local record = thing("Goo", pos)
	record:SetAttribute("Up", up)
	record:SetAttribute("By", by)
	record.Parent = folder
	table.insert(Field.puddles, { pos = pos, record = record, ends = ends, by = by })
end

-- The box a ball touched on its way, if any.
function Field.boxTouched(from: Vector3, to: Vector3): Box?
	for _, box in Field.boxes do
		if box.back == 0 and passes(from, to, box.pos, BOX_REACH, BOX_HEIGHT) then
			return box
		end
	end
	return nil
end

function Field.take(box: Box, clock: number)
	box.back = clock + BOX_PAUSE
	box.record:SetAttribute("Open", false)
end

-- Whether a ball rolled through goo that somebody else left.
function Field.inGoo(from: Vector3, to: Vector3, id: number): Goo?
	for _, goo in Field.puddles do
		if goo.by ~= id and passes(from, to, goo.pos, GOO_REACH, GOO_HEIGHT) then
			return goo
		end
	end
	return nil
end

function Field.step(clock: number)
	for _, box in Field.boxes do
		if box.back > 0 and clock >= box.back then
			box.back = 0
			box.record:SetAttribute("Open", true)
		end
	end
	while Field.puddles[1] and clock >= Field.puddles[1].ends do
		local goo = table.remove(Field.puddles, 1) :: Goo
		goo.record:Destroy()
	end
end

return Field
