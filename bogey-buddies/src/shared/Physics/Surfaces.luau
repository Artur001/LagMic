--!strict
--[[
	What each kind of surface does to the ball.

	A part picks its surface from its "Surface" attribute; without one, its Material decides
	(see fromMaterial), so a part made of Sand is a bunker without any setup.

	roll     constant deceleration while rolling, studs/s^2 (also holds the ball on slopes)
	drag     extra deceleration per stud/s of speed
	bounce   share of the impact speed kept when the surface is hit like a wall
	hop      share kept when the ball lands on it like a floor
	kick     minimum speed the ball leaves with (bumpers, trampolines), 0 = none
	drive    acceleration along the part's front while rolling on it (boost pads); scaled by "Power"
	carry    1 = the surface moves along the part's front like a conveyor; speed is "Power"
	hazard   touching it sends the ball back to where it was hit from
]]

export type Surface = {
	id: number,
	name: string,
	roll: number,
	drag: number,
	bounce: number,
	hop: number,
	kick: number,
	drive: number,
	carry: number,
	hazard: boolean,
}

local list: { Surface } = {}
local byName: { [string]: Surface } = {}

local function add(name: string, props: { [string]: any })
	local surface: Surface = {
		id = #list + 1,
		name = name,
		roll = props.roll or 7,
		drag = props.drag or 0.55,
		bounce = props.bounce or 0.72,
		hop = props.hop or 0.32,
		kick = props.kick or 0,
		drive = props.drive or 0,
		carry = props.carry or 0,
		hazard = props.hazard or false,
	}
	table.insert(list, surface)
	byName[name] = surface
end

-- The order is part of the network format: only ever append.
add("Turf", {})
add("Wall", { roll = 6, drag = 0.4, bounce = 0.78, hop = 0.45 })
add("Wood", { roll = 5.5, drag = 0.42, bounce = 0.7, hop = 0.42 })
add("Stone", { roll = 5, drag = 0.38, bounce = 0.72, hop = 0.42 })
add("Metal", { roll = 3.5, drag = 0.28, bounce = 0.82, hop = 0.5 })
add("Sand", { roll = 42, drag = 2.4, bounce = 0.12, hop = 0.02 })
add("Rough", { roll = 17, drag = 1.3, bounce = 0.4, hop = 0.15 })
add("Mud", { roll = 60, drag = 5, bounce = 0.05, hop = 0 })
add("Ice", { roll = 0.9, drag = 0.07, bounce = 0.7, hop = 0.3 })
add("Bumper", { roll = 6, drag = 0.4, bounce = 0.9, hop = 0.5, kick = 34 })
add("Trampoline", { roll = 6, drag = 0.4, bounce = 0.8, hop = 0.85, kick = 42 })
add("Boost", { roll = 0, drag = 0, bounce = 0.6, hop = 0.1, drive = 190 })
add("Conveyor", { roll = 40, drag = 2, bounce = 0.6, hop = 0.1, carry = 1 })
add("Water", { hazard = true })
add("Lava", { hazard = true })
add("OutOfBounds", { roll = 17, drag = 1.3, bounce = 0.3, hop = 0.1, hazard = true })

local materialToSurface: { [string]: string } = {
	Grass = "Turf",
	LeafyGrass = "Rough",
	Ground = "Rough",
	Sand = "Sand",
	Mud = "Mud",
	Ice = "Ice",
	Glacier = "Ice",
	Wood = "Wood",
	WoodPlanks = "Wood",
	Metal = "Metal",
	DiamondPlate = "Metal",
	CorrodedMetal = "Metal",
	Foil = "Metal",
	Slate = "Stone",
	Concrete = "Stone",
	Cobblestone = "Stone",
	Brick = "Stone",
	Rock = "Stone",
	Granite = "Stone",
	Marble = "Stone",
	Pebble = "Stone",
	Basalt = "Stone",
	Limestone = "Stone",
	Sandstone = "Stone",
	Pavement = "Stone",
	CrackedLava = "Lava",
}

local Surfaces = {
	list = list,
	byName = byName,
}

function Surfaces.get(id: number): Surface
	return list[id] or list[1]
end

function Surfaces.idOf(name: string): number
	local surface = byName[name]
	return if surface then surface.id else 1
end

-- materialName is Enum.Material.X.Name
function Surfaces.fromMaterial(materialName: string): number
	return Surfaces.idOf(materialToSurface[materialName] or "Turf")
end

return Surfaces
