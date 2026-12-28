--!strict
--[[
	Balls, hats and what wraps a ball, built from their props and moved without garbage.

	A figure is a flat list of anchored parts with their places around the figure's origin. Whoever owns it calls
	Figures.shape when its size changes and Figures.place in every frame in which it moves; place only collects the parts
	and their new frames, so that all balls together need one single BulkMoveTo.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(script.Parent.Parent.Art)
local ArtTypes = require(script.Parent.Parent.World.ArtTypes)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Content = require(ReplicatedStorage.Shared.Content)
local HoleData = require(ReplicatedStorage.Shared.Physics.HoleData)
local Motion = require(ReplicatedStorage.Shared.Physics.Motion)
local PieceBuilder = require(script.Parent.Parent.World.PieceBuilder)
local StandIns = require(script.Parent.StandIns)
local Values = require(script.Parent.Parent.World.Values)

type Entry = {
	part: BasePart,
	frame: CFrame, -- around the origin of the figure, at scale 1
	turn: CFrame, -- the rotation of `frame`
	offset: Vector3, -- the position of `frame`
	size: Vector3,
	mover: number,
}

export type Figure = {
	name: string, -- of the prop
	made: string, -- see recipeOf
	entries: { Entry },
	movers: { HoleData.MoverData }, -- a propeller, a merry-go-round
	core: BasePart?, -- the biggest part; a plain ball, if there is one
	soft: SpecialMesh?, -- lends a plain ball part another shape while it is squashed
	scale: number,
	squash: Vector3, -- stretched along the figure's own axes, 1 = normal
	fade: number,
}

type Template = { art: ArtTypes.Art, made: string, parts: { { part: BasePart, mover: number } } }

local ONE = Vector3.one

local Figures = {}

local templates: { [string]: Template } = {}
local edition = 0 -- of the art library they were made with

local function artOf(name: string): ArtTypes.Art
	if Content.hasProp(name) then
		return Content.prop(name)
	end
	local kind, id = string.match(name, "^(%a+)_(.+)$")
	local entry = if kind == "ball"
		then Catalog.get("Skin", id :: string)
		elseif kind == "hat" then Catalog.get("Hat", id :: string)
		else nil
	if not entry then
		return StandIns.wrap(name)
	end
	return if kind == "ball" then StandIns.skin(entry) else StandIns.hat(entry)
end

-- What the library lets us make of a prop right now: for every piece a mesh with its picture, one without, or plain parts.
local function recipeOf(art: ArtTypes.Art): string
	local library, pieces = Art.get(), art.pieces or {}
	local sculpted = PieceBuilder.sculpted(pieces, library)
	local signs = {}
	for index, piece in pieces do
		signs[index] = if not sculpted[piece] then "." elseif library:hasLook(piece.look) then "+" else "-"
	end
	return table.concat(signs)
end

local function template(name: string, tint: Color3?): Template
	local library = Art.get()
	if edition ~= library.edition then
		edition = library.edition
		table.clear(templates)
	end
	local key = `{name} {if tint then tint:ToHex() else ""}`
	local found = templates[key]
	if found then
		return found
	end
	local art = artOf(name)
	local paints = PieceBuilder.paints(art.paints)
	local new: Template = { art = art, made = recipeOf(art), parts = {} }
	local pieces = art.pieces or {}
	local sculpted = PieceBuilder.sculpted(pieces, library)
	for _, piece in pieces do
		PieceBuilder.build(piece, sculpted[piece], paints, CFrame.identity, tint, library, function(part)
			table.insert(new.parts, { part = part, mover = piece.decor or 0 })
		end)
	end
	templates[key] = new
	return new
end

-- Builds a prop such as "ball_marble" into `parent`. Waits only when it is the very first thing the game shows.
function Figures.new(name: string, tint: Color3?, parent: Instance): Figure
	local source = template(name, tint)
	local entries: { Entry } = {}
	local figure: Figure = {
		name = name,
		made = source.made,
		entries = entries,
		movers = {},
		core = nil,
		soft = nil,
		scale = 1,
		squash = ONE,
		fade = 0,
	}
	for index, mover in source.art.movers or {} do
		figure.movers[index] = Values.mover(mover)
	end
	local largest = 0
	for _, item in source.parts do
		local part = item.part:Clone()
		local frame = part.CFrame
		table.insert(entries, {
			part = part,
			frame = frame,
			turn = frame.Rotation,
			offset = frame.Position,
			size = part.Size,
			mover = item.mover,
		})
		if part.Size.Magnitude > largest then
			largest = part.Size.Magnitude
			figure.core = part
		end
		part.CastShadow = false
		part.Parent = parent
	end
	local core = figure.core
	if core then
		core.CastShadow = true
		if core:IsA("Part") and core.Shape == Enum.PartType.Ball then
			local soft = Instance.new("SpecialMesh")
			soft.MeshType = Enum.MeshType.Sphere
			figure.soft = soft
		end
	end
	return figure
end

-- False when it would look different if it were built now, because the art library has changed.
function Figures.isCurrent(figure: Figure): boolean
	return figure.made == recipeOf(artOf(figure.name))
end

function Figures.destroy(figure: Figure)
	for _, entry in figure.entries do
		entry.part:Destroy()
	end
	if figure.soft then
		figure.soft:Destroy()
	end
	table.clear(figure.entries)
end

-- How far a figure reaches above its origin, at scale 1.
function Figures.top(figure: Figure): number
	local top = 0
	for _, entry in figure.entries do
		local turn, half = entry.turn, entry.size / 2
		local reach = math.abs(turn.RightVector.Y) * half.X
			+ math.abs(turn.UpVector.Y) * half.Y
			+ math.abs(turn.LookVector.Y) * half.Z
		top = math.max(top, entry.offset.Y + reach)
	end
	return top
end

-- How much a stretch changes the sides of a part that is turned by `turn`.
local function turned(squash: Vector3, turn: CFrame): Vector3
	return Vector3.new(
		(turn.RightVector * squash).Magnitude,
		(turn.UpVector * squash).Magnitude,
		(turn.LookVector * squash).Magnitude
	)
end

-- Sets size and stretch. Costs a few property writes, but only when something changes.
function Figures.shape(figure: Figure, scale: number, squash: Vector3)
	if figure.scale == scale and figure.squash == squash then
		return
	end
	local resized, stretched = figure.scale ~= scale, figure.squash ~= squash
	figure.scale, figure.squash = scale, squash
	local soft = figure.soft
	if soft and stretched then
		soft.Scale = squash
		soft.Parent = if squash == ONE then nil else figure.core
	end
	for _, entry in figure.entries do
		local part = entry.part
		if part == figure.core and soft == nil then
			part.Size = entry.size * scale * turned(squash, entry.turn)
		elseif resized then
			part.Size = entry.size * scale
		end
	end
end

-- 0 = as it is, 1 = invisible. Only changes on this device.
function Figures.fade(figure: Figure, fade: number)
	if figure.fade ~= fade then
		figure.fade = fade
		for _, entry in figure.entries do
			entry.part.LocalTransparencyModifier = fade
		end
	end
end

--[[
	Adds all parts of a figure that stands at `base` to the lists for BulkMoveTo and returns the new number of entries.
	`time` drives propellers and the like, in seconds.
]]
function Figures.place(
	figure: Figure,
	base: CFrame,
	time: number,
	parts: { BasePart },
	frames: { CFrame },
	count: number
): number
	local scale, squash = figure.scale, figure.squash
	local plain = scale == 1 and squash == ONE
	local origin = base.Position
	for _, entry in figure.entries do
		count += 1
		parts[count] = entry.part
		local moverIndex = entry.mover
		if moverIndex > 0 then
			local mover = figure.movers[moverIndex]
			local shift, angle = Motion.sample(mover, time)
			local pivot = mover.pivot
			local turn = CFrame.fromAxisAngle(mover.axis, angle)
			local offset = pivot + shift + turn * (entry.offset - pivot)
			frames[count] = base * (turn * entry.turn + offset * scale)
		elseif plain then
			frames[count] = base * entry.frame
		elseif entry.offset == Vector3.zero then
			frames[count] = base.Rotation * entry.turn + origin
		else
			frames[count] = base * (entry.turn + entry.offset * squash * scale)
		end
	end
	return count
end

return Figures
