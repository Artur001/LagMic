--!strict
--[[
	The little solid things of the celebrations: paper stars, felt hearts, planes, balloons, coins, butterflies' wings and
	rockets. Built from ordinary parts, so they look the same with and without our own art.

	Figures are kept and used again. Everything placed in a frame is moved by Figures.flush with one engine call.
]]

type Entry = { part: BasePart, frame: CFrame, size: Vector3, paint: number }

export type Figure = {
	kind: string,
	entries: { Entry },
	model: Model,
	scale: number,
	colours: { Color3 },
}

local Figures = {
	-- Out of sight. Roblox takes parts away that are lower than Workspace.FallenPartsDestroyHeight.
	AWAY = CFrame.new(3000, -400, 3000),
}

local folder = Instance.new("Folder")
folder.Name = "Fx"

local LIGHT = Color3.new(1, 1, 1) -- small things in the air are mostly seen from their shady side

local spare: { [string]: { Figure } } = {}
local parts: { BasePart } = {}
local frames: { CFrame } = {}
local count, filled = 0, 0

local function part(
	shape: string,
	size: Vector3,
	frame: CFrame,
	paint: number,
	material: Enum.Material?
): Entry
	local new = Instance.new("Part")
	new.Shape = (Enum.PartType :: any)[shape]
	new.Size = size
	new.Material = material or Enum.Material.SmoothPlastic
	new.Anchored = true
	new.CanCollide = false
	new.CanTouch = false
	new.CanQuery = false
	new.CastShadow = false
	return { part = new, frame = frame, size = size, paint = paint }
end

local function ellipsoid(size: Vector3, frame: CFrame, paint: number): Entry
	local entry = part("Block", size, frame, paint)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = entry.part
	return entry
end

local function turned(x: number, y: number, z: number): CFrame
	return CFrame.fromOrientation(math.rad(x), math.rad(y), math.rad(z))
end

local AXIS_Y = turned(0, 0, 90) -- stands a cylinder up
local AXIS_Z = turned(0, 90, 0) -- lets it look forward

-- All about 1 stud big, facing along Z. Paint 1, 2, 3 are the colours that Figures.take gets.
local BUILD: { [string]: () -> { Entry } } = {
	-- Five arms, each of two wedges back to back, around a round middle.
	star = function()
		local entries = { part("Cylinder", Vector3.new(0.24, 0.44, 0.44), AXIS_Z, 1) }
		local height, half = 0.34, 0.14
		for arm = 1, 5 do
			local out = turned(0, 0, arm * 72) * CFrame.new(0, 0.17 + height / 2, 0)
			for _, side in { 1, -1 } do
				-- The wedge's upright back lies on the middle line of the arm.
				local wedge = out * CFrame.new(side * half / 2, 0, 0) * turned(0, side * -90, 0)
				table.insert(entries, part("Wedge", Vector3.new(0.2, height, half), wedge, 1))
			end
		end
		return entries
	end,
	heart = function()
		local side = 0.52
		local reach = side / 2 * math.sqrt(0.5)
		return {
			part("Block", Vector3.new(side, side, 0.28), turned(0, 0, 45), 1),
			part("Cylinder", Vector3.new(0.28, side, side), CFrame.new(reach, reach, 0) * AXIS_Z, 1),
			part("Cylinder", Vector3.new(0.28, side, side), CFrame.new(-reach, reach, 0) * AXIS_Z, 1),
		}
	end,
	-- Flies along -Z.
	plane = function()
		local function wing(side: number): Entry
			local flat = turned(0, 0, side * 8) * CFrame.new(side * 0.27, 0.02, 0) * turned(0, 0, side * -90)
			return part("Wedge", Vector3.new(0.05, 0.5, 1.15), flat, 1)
		end
		return {
			wing(1),
			wing(-1),
			part("Wedge", Vector3.new(0.07, 0.24, 1.1), CFrame.new(0, -0.1, 0) * turned(0, 0, 180), 2),
		}
	end,
	balloon = function()
		return {
			ellipsoid(Vector3.new(0.86, 1, 0.86), CFrame.identity, 1),
			part("Ball", Vector3.one * 0.2, CFrame.new(-0.2, 0.24, 0.31), 2),
			part("Ball", Vector3.one * 0.15, CFrame.new(0, -0.53, 0), 1),
			part("Block", Vector3.new(0.04, 0.42, 0.04), CFrame.new(0.05, -0.76, 0) * turned(0, 0, 14), 3),
			part("Block", Vector3.new(0.04, 0.42, 0.04), CFrame.new(0.04, -1.14, 0) * turned(0, 0, -16), 3),
			part("Block", Vector3.new(0.04, 0.36, 0.04), CFrame.new(0.03, -1.5, 0) * turned(0, 0, 12), 3),
		}
	end,
	coin = function()
		return {
			part("Cylinder", Vector3.new(0.16, 0.9, 0.9), AXIS_Z, 1),
			part("Cylinder", Vector3.new(0.2, 0.66, 0.66), AXIS_Z, 2, Enum.Material.Neon),
			part("Block", Vector3.new(0.24, 0.24, 0.24), turned(0, 0, 45), 1),
		}
	end,
	-- One wing, hinged at the origin and reaching along +X; its body end is flat.
	wing = function()
		return {
			ellipsoid(Vector3.new(0.62, 0.05, 0.5), CFrame.new(0.33, 0, -0.16) * turned(0, 24, 0), 1),
			ellipsoid(Vector3.new(0.44, 0.05, 0.38), CFrame.new(0.24, 0, 0.2) * turned(0, -30, 0), 1),
			ellipsoid(Vector3.new(0.26, 0.07, 0.2), CFrame.new(0.4, 0, -0.2) * turned(0, 24, 0), 2),
		}
	end,
	body = function()
		return {
			ellipsoid(Vector3.new(0.12, 0.12, 0.7), CFrame.identity, 1),
			part("Ball", Vector3.one * 0.17, CFrame.new(0, 0.02, -0.33), 1),
		}
	end,
	-- Points up.
	rocket = function()
		local entries = {
			part("Cylinder", Vector3.new(0.7, 0.4, 0.4), AXIS_Y, 1),
			part("Cylinder", Vector3.new(0.14, 0.44, 0.44), CFrame.new(0, 0.1, 0) * AXIS_Y, 2),
			ellipsoid(Vector3.new(0.42, 0.56, 0.42), CFrame.new(0, 0.36, 0), 2),
		}
		for fin = 1, 3 do
			local frame = turned(0, fin * 120, 0) * CFrame.new(0, -0.26, 0.28) * turned(0, 180, 0)
			table.insert(entries, part("Wedge", Vector3.new(0.07, 0.34, 0.24), frame, 2))
		end
		return entries
	end,
}

local function build(kind: string): Figure
	local model = Instance.new("Model")
	model.Name = kind
	local entries = BUILD[kind]()
	for _, entry in entries do
		entry.part.CFrame = Figures.AWAY
		entry.part.Parent = model
	end
	return { kind = kind, entries = entries, model = model, scale = 1, colours = {} }
end

-- A figure in these colours, out of sight until it is placed.
function Figures.take(kind: string, colours: { Color3 }): Figure
	local kept = spare[kind]
	local figure = (if kept then table.remove(kept) else nil) or build(kind)
	for _, entry in figure.entries do
		local colour = (colours[entry.paint] or colours[1]):Lerp(LIGHT, 0.12)
		if entry.part.Color ~= colour then
			entry.part.Color = colour
		end
	end
	Figures.place(figure, Figures.AWAY, 0.05)
	figure.model.Parent = folder
	return figure
end

-- The figure is not needed any more.
function Figures.give(figure: Figure)
	figure.model.Parent = nil
	local kept = spare[figure.kind]
	if not kept then
		kept = {}
		spare[figure.kind] = kept
	end
	table.insert(kept, figure)
end

function Figures.place(figure: Figure, frame: CFrame, scale: number)
	scale = math.max(scale, 0.05)
	local resize = math.abs(figure.scale - scale) > 0.004
	if resize then
		figure.scale = scale
	end
	for _, entry in figure.entries do
		if resize then
			entry.part.Size = entry.size * scale
		end
		local inside = entry.frame
		count += 1
		parts[count] = entry.part
		frames[count] = frame * (inside.Rotation + inside.Position * scale)
	end
end

-- Moves everything that was placed since the last call.
function Figures.flush()
	for index = count + 1, filled do
		parts[index] = nil :: any
		frames[index] = nil :: any
	end
	filled = count
	if count > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	count = 0
end

function Figures.start()
	folder.Parent = workspace
end

-- How many figures are in the world right now.
function Figures.shown(): number
	return #folder:GetChildren()
end

return Figures
