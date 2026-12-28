--!strict
--[[
	Builds one piece of a hole or prop: its sculpted mesh when that was imported, otherwise the ordinary parts that
	stand in for it. Everything is scenery: anchored, and invisible to physics and raycasts.
]]

local ArtLibrary = require(script.Parent.ArtLibrary)
local ArtTypes = require(script.Parent.ArtTypes)
local Values = require(script.Parent.Values)

export type Paint = { color: Color3, material: Enum.Material, transparency: number, reflectance: number }

local SHAPES: { [string]: Enum.PartType } = {
	B = Enum.PartType.Block,
	W = Enum.PartType.Wedge,
	K = Enum.PartType.CornerWedge,
	C = Enum.PartType.Cylinder,
	S = Enum.PartType.Ball,
}

local PieceBuilder = {}

local function newPart(shape: Enum.PartType): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

-- Copying a finished part is faster than setting eight properties every time.
local prototypes: { [string]: Part } = {}
for letter, shape in SHAPES do
	prototypes[letter] = newPart(shape)
end
-- Roblox balls are always round; a sphere mesh on a block may have any size.
local ellipsoid = newPart(Enum.PartType.Block)
local sphere = Instance.new("SpecialMesh")
sphere.MeshType = Enum.MeshType.Sphere
sphere.Parent = ellipsoid

-- A name that this version of Roblox does not know must not cost a whole hole.
local function materialCalled(name: string?): Enum.Material
	local material = Enum.Material:FromName(name or "SmoothPlastic")
	if not material then
		warn(`there is no material called {name}`)
	end
	return material or Enum.Material.SmoothPlastic
end

function PieceBuilder.paints(rows: { { any } }?): { Paint }
	local paints = {}
	for index, row in rows or {} do
		paints[index] = {
			color = Values.color(row[1]),
			material = materialCalled(row[2]),
			transparency = row[3] or 0,
			reflectance = row[4] or 0,
		}
	end
	return paints
end

local function brightness(color: Color3): number
	return 0.3 * color.R + 0.6 * color.G + 0.1 * color.B
end

-- A tint takes the place of the piece's usual colour. Parts that are a little lighter or darker than usual stay so.
local function repainted(color: Color3, usual: Color3, tint: Color3?): Color3
	if not tint then
		return color
	end
	local shade = math.min(brightness(color) / math.max(brightness(usual), 0.05), 1.3)
	return Color3.new(math.min(tint.R * shade, 1), math.min(tint.G * shade, 1), math.min(tint.B * shade, 1))
end

-- Painted shadows must not throw any themselves. They exist as meshes only, see through at the edges.
local PAINTED_SHADOWS = { shade = true, blob = true }

-- Shadows of small, thin and see-through things cost as much as big ones, and nobody misses them.
local function castsShadow(part: BasePart, look: string): boolean
	if PAINTED_SHADOWS[look] or part.Transparency > 0.3 or part.Material == Enum.Material.Neon then
		return false
	end
	local size = part.Size
	local largest = math.max(size.X, size.Y, size.Z)
	local middle = size.X + size.Y + size.Z - largest - math.min(size.X, size.Y, size.Z)
	return largest >= 1.5 and middle >= 0.4
end

local function buildPart(row: { any }, paint: Paint, base: CFrame): Part
	local letter, x, y, z, rx, ry, rz, sx, sy, sz = table.unpack(row, 1, 10)
	local round = letter == "S" and math.max(sx, sy, sz) - math.min(sx, sy, sz) < 0.01
	local prototype = if letter == "S" and not round then ellipsoid else prototypes[letter]
	local part = prototype:Clone()
	part.Size = Vector3.new(sx, sy, sz)
	part.CFrame = base * Values.cframe(x, y, z, rx, ry, rz)
	part.Color = paint.color
	part.Material = paint.material
	part.Transparency = paint.transparency
	part.Reflectance = paint.reflectance
	return part
end

local function hasParts(piece: ArtTypes.Piece): boolean
	local parts = piece.parts
	return parts ~= nil and #parts > 0
end

-- Sculpted ground. It has no parts, because Roblox terrain stands in for it.
function PieceBuilder.isLand(piece: ArtTypes.Piece): boolean
	return string.find(piece.name, "^land") ~= nil and not hasParts(piece) and not PAINTED_SHADOWS[piece.look]
end

-- Without its picture a soft shadow would be a black plate, and terrain is better than land in a single colour.
local function usesMesh(piece: ArtTypes.Piece, library: ArtLibrary.ArtLibrary): boolean
	local mesh = piece.mesh
	local needsPicture = PAINTED_SHADOWS[piece.look] or PieceBuilder.isLand(piece)
	return mesh ~= nil and library:has(mesh) and (not needsPicture or library:hasLook(piece.look))
end

-- The course kit cuts big things into several meshes, "rail", "rail_2" and so on, and gives the parts that stand in for
-- all of them to one. The pieces of a deck belong together in the same way: the parts of "deck1_felt" show its sand too.
-- For land the terrain stands in, for shadows nothing.
local function familyOf(piece: ArtTypes.Piece): string
	local name = if PieceBuilder.isLand(piece)
		then "land"
		elseif PAINTED_SHADOWS[piece.look] then piece.name
		else string.match(piece.name, "^deck%d+") or string.gsub(piece.name, "_%d+$", "")
	return `{name} {piece.mover or 0} {piece.decor or 0}`
end

-- Which pieces can be shown as meshes. Things that belong together are shown one way or the other, never mixed.
function PieceBuilder.sculpted(
	pieces: { ArtTypes.Piece },
	library: ArtLibrary.ArtLibrary
): { [ArtTypes.Piece]: boolean }
	local spoiled = {}
	local standIn = {}
	for _, piece in pieces do
		local family = familyOf(piece)
		standIn[family] = standIn[family] or hasParts(piece) or PieceBuilder.isLand(piece)
		spoiled[family] = spoiled[family] or not usesMesh(piece, library)
	end
	local sculpted = {}
	for _, piece in pieces do
		local family = familyOf(piece)
		sculpted[piece] = usesMesh(piece, library) and not (spoiled[family] and standIn[family])
	end
	return sculpted
end

-- Makes the parts of a piece and hands each one to place(), which puts it somewhere and may take its time.
-- asMesh comes from sculpted(), base is the frame of the hole or prop, tint the colour given by whoever placed the prop.
function PieceBuilder.build(
	piece: ArtTypes.Piece,
	asMesh: boolean,
	paints: { Paint },
	base: CFrame,
	tint: Color3?,
	library: ArtLibrary.ArtLibrary,
	place: (part: BasePart) -> ()
)
	local at = if piece.at then base * Values.frame(piece.at) else base
	local usual = Values.color(piece.color)
	local recolor = if piece.tint then tint else nil
	local rows: { { any } } = piece.parts or {}

	-- A sculpted mesh is called what it is called in the art files, parts are called after their piece.
	local function finish(part: BasePart, name: string)
		part.Name = name
		part.CastShadow = castsShadow(part, piece.look)
		place(part)
	end
	if asMesh then
		local first = rows[1]
		local plain = if first then repainted(paints[first[11]].color, usual, recolor) else nil
		local mesh = piece.mesh :: string
		local color = recolor or if piece.color then usual else nil
		finish(library:clone(mesh, at, 1, piece.look, color, plain), mesh)
		return
	end
	for _, row in rows do
		local part = buildPart(row, paints[row[11]], at)
		part.Color = repainted(part.Color, usual, recolor)
		finish(part, piece.name)
	end
end

return PieceBuilder
