--[[
	Second half of tools/showcase.sh: makes a model file from the parts of a hole, so that the place is not empty while it
	is open in Studio. The land is Roblox terrain in the game; here it is a pile of blocks.

		lune run tools/showcase/to_model.luau build/showcase.json assets/showcase.rbxm
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox: any = require("@lune/roblox")
local serde = require("@lune/serde")

local Instance, CFrame, Vector3, Color3, Enum, UDim2 =
	roblox.Instance, roblox.CFrame, roblox.Vector3, roblox.Color3, roblox.Enum, roblox.UDim2

local CELL = 4
local NOTHING = -9999
local INK, PAPER = "3B2E40", "FFF6E6"

local function read(path: string): any
	return serde.decode("json", fs.readFile(path))
end

local function colour(hex: string): any
	local value = tonumber(hex, 16) :: number
	return Color3.fromRGB(value // 65536, value // 256 % 256, value % 256)
end

local function newPart(
	class: string,
	name: string,
	frame: any,
	size: { number },
	hex: string,
	material: string
): any
	local part = Instance.new(class)
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = Vector3.new(table.unpack(size))
	part.CFrame = frame
	part.Color = colour(hex)
	part.Material = Enum.Material[material]
	return part
end

local function addParts(model: any, rows: { any })
	for _, row in rows do
		local part = newPart(
			row.class,
			row.name,
			CFrame.new(table.unpack(row.frame)),
			row.size,
			row.color,
			row.material
		)
		if row.shape then
			part.Shape = Enum.PartType[row.shape]
		end
		part.Transparency = row.transparency
		part.Reflectance = row.reflectance
		part.CastShadow = row.shadow
		if row.stretched then
			local sphere = Instance.new("SpecialMesh")
			sphere.MeshType = Enum.MeshType.Sphere
			sphere.Parent = part
		end
		part.Parent = model
	end
end

-- Columns of the same height and ground next to each other become one block.
local function addLand(model: any, land: any, colours: { [string]: string })
	local nx, nz = land.nx, land.nz
	local used: { [number]: boolean } = {}
	local function kind(x: number, z: number): (number?, number?)
		local index = z * nx + x + 1
		if x >= nx or z >= nz or used[index] or land.top[index] == NOTHING then
			return nil, nil
		end
		return math.round(land.top[index] / 10), land.mat[index]
	end
	for z = 0, nz - 1 do
		for x = 0, nx - 1 do
			local height, ground = kind(x, z)
			if height then
				local wide, deep = 1, 1
				local function fits(fromX: number, toX: number, row: number): boolean
					for column = fromX, toX do
						local h, g = kind(column, row)
						if h ~= height or g ~= ground then
							return false
						end
					end
					return true
				end
				while fits(x + wide, x + wide, z) do
					wide += 1
				end
				while fits(x, x + wide - 1, z + deep) do
					deep += 1
				end
				local bottom = height - 3
				for row = z, z + deep - 1 do
					for column = x, x + wide - 1 do
						local index = row * nx + column + 1
						used[index] = true
						if land.under then
							bottom = math.min(bottom, land.under[index] / 10)
						end
					end
				end
				local name = land.mats[ground :: number]
				newPart(
					"Part",
					"Land",
					CFrame.new(
						land.x0 + (x + (wide - 1) / 2) * CELL,
						(height + bottom) / 2,
						land.z0 + (z + (deep - 1) / 2) * CELL
					),
					{ wide * CELL, height - bottom, deep * CELL },
					colours[name] or "808080",
					name
				).Parent =
					model
			end
		end
	end
end

local function addSign(model: any, place: any)
	for _, side in { -1, 1 } do
		newPart("Part", "Sign", place * CFrame.new(side * 6, -3, 0.4), { 0.7, 12, 0.7 }, "B27C48", "Wood").Parent =
			model
	end
	newPart("Part", "Sign", place * CFrame.new(0, 0, 0.2), { 15, 7.6, 0.4 }, INK, "SmoothPlastic").Parent =
		model
	local board = newPart("Part", "Sign", place, { 14.4, 7, 0.4 }, PAPER, "SmoothPlastic")
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = roblox.Vector2.new(720, 350)
	gui.LightInfluence = 0
	for index, line in
		{
			{ text = "Press Play (F5)", size = 96, y = 40, font = "FredokaOne" },
			{
				text = "This hole only shows what is inside. All courses are built while the game runs.",
				size = 38,
				y = 170,
				font = "GothamMedium",
			},
		}
	do
		local label = Instance.new("TextLabel")
		label.Name = `Line{index}`
		label.BackgroundTransparency = 1
		label.Position = UDim2.new(0, 30, 0, line.y)
		label.Size = UDim2.new(1, -60, 0, if index == 1 then 110 else 140)
		label.Text = line.text
		label.TextSize = line.size
		label.TextWrapped = true
		label.FontFace = roblox.Font.fromEnum(Enum.Font[line.font])
		label.TextColor3 = colour(INK)
		label.Parent = gui
	end
	gui.Parent = board
	board.Parent = model
end

local input = read(process.args[1])
local hole = read(`assets/holes/{input.hole}.json`)
local course = read(`assets/courses/{hole.course}.json`)

local model = Instance.new("Model")
model.Name = "Showcase"
addParts(model, input.parts)
if hole.terrain then
	addLand(model, hole.terrain, course.terrainColors or {})
end
-- Beside the tee, turned to the place where Studio's camera starts.
local tee = hole.physics.tee
addSign(model, CFrame.new(tee[1] - 17, 7, tee[3] - 6) * CFrame.Angles(0, math.rad(180 - 32), 0))

fs.writeFile(process.args[2], roblox.serializeModel({ model }))
print(`{process.args[2]}: {#model:GetDescendants()} instances`)
