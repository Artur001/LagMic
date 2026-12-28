--!strict
--[[
	A small thing on the lane, made of a prop (or its stand-in): a box, a puddle, a chip that flies away. Toys are kept and
	used again, because in a wild round dozens of them come and go. All of them move together, once per frame, in Toy.flush.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(script.Parent.Parent.Art)
local ArtTypes = require(script.Parent.Parent.World.ArtTypes)
local Content = require(ReplicatedStorage.Shared.Content)
local PieceBuilder = require(script.Parent.Parent.World.PieceBuilder)
local StandIns = require(script.Parent.StandIns)

type Entry = {
	part: BasePart,
	turn: CFrame,
	offset: Vector3,
	size: Vector3,
	upright: Vector3, -- how much of each side of the part points up, 0 to 1
}

export type Toy = {
	key: string,
	edition: number, -- of the art library it was made with
	model: Model,
	entries: { Entry },
	width: number, -- the scale it has now
	height: number,
}

type Template = { { part: BasePart, frame: CFrame } }

local Toy = {}

local folder = Instance.new("Folder")
folder.Name = "Items"

local templates: { [string]: Template } = {}
local spare: { [string]: { Toy } } = {}
local edition = 0

-- What has to move in this frame. The same two tables all the time.
local parts: { BasePart } = {}
local frames: { CFrame } = {}
local count, filled = 0, 0

local function template(name: string, key: string, tint: Color3?): Template
	local known = templates[key]
	if known then
		return known
	end
	local new: Template = {}
	local art: ArtTypes.Art = if Content.hasProp(name) then Content.prop(name) else StandIns.get(name)
	local library = Art.get()
	local paints, pieces = PieceBuilder.paints(art.paints), art.pieces or {}
	local sculpted = PieceBuilder.sculpted(pieces, library)
	for _, piece in pieces do
		PieceBuilder.build(piece, sculpted[piece], paints, CFrame.identity, tint, library, function(part)
			table.insert(new, { part = part, frame = part.CFrame })
		end)
	end
	templates[key] = new
	return new
end

local function build(name: string, key: string, tint: Color3?): Toy
	local model = Instance.new("Model")
	model.Name = name
	local entries: { Entry } = {}
	for _, source in template(name, key, tint) do
		local part, turn = source.part:Clone(), source.frame.Rotation
		table.insert(entries, {
			part = part,
			turn = turn,
			offset = source.frame.Position,
			size = part.Size,
			upright = Vector3.new(
				math.abs(turn.RightVector.Y),
				math.abs(turn.UpVector.Y),
				math.abs(turn.LookVector.Y)
			),
		})
		part.Parent = model
	end
	return { key = key, edition = edition, model = model, entries = entries, width = 1, height = 1 }
end

-- A toy, somewhere out of sight until Toy.place is called.
function Toy.take(name: string, tint: Color3?): Toy
	local present = Art.get().edition
	if edition ~= present then
		edition = present
		table.clear(templates)
		for _, toys in spare do
			for _, toy in toys do
				toy.model:Destroy()
			end
		end
		table.clear(spare)
	end
	local key = `{name} {if tint then tint:ToHex() else ""}`
	local kept = spare[key]
	local toy = if kept then table.remove(kept) else nil
	local new: Toy = toy or build(name, key, tint)
	Toy.place(new, CFrame.new(0, -500, 0), 0.01, 0.01)
	new.model.Parent = folder
	return new
end

-- The toy is not needed any more.
function Toy.give(toy: Toy)
	if toy.edition ~= edition then
		toy.model:Destroy()
		return
	end
	toy.model.Parent = nil
	local kept = spare[toy.key]
	if not kept then
		kept = {}
		spare[toy.key] = kept
	end
	table.insert(kept, toy)
end

-- Moves a toy in this frame. `width` and `height` scale it; nothing is written when they stay the same.
function Toy.place(toy: Toy, frame: CFrame, width: number, height: number)
	width, height = math.max(width, 0.01), math.max(height, 0.01)
	local resize = math.abs(toy.width - width) > 0.002 or math.abs(toy.height - height) > 0.002
	if resize then
		toy.width, toy.height = width, height
	end
	local stretch = Vector3.new(toy.width, toy.height, toy.width)
	for _, entry in toy.entries do
		if resize then
			entry.part.Size = entry.size
				* (Vector3.one * toy.width + entry.upright * (toy.height - toy.width))
		end
		count += 1
		parts[count] = entry.part
		frames[count] = frame * CFrame.new(entry.offset * stretch) * entry.turn
	end
end

function Toy.start()
	folder.Parent = workspace
end

-- Moves everything that was placed since the last call.
function Toy.flush()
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

-- How a thing grows that pops up: a little too big, then right. `t` from 0 to 1.
function Toy.pop(t: number): number
	if t >= 1 then
		return 1
	end
	local back = t - 1
	return 1 + 2.7 * back * back * back + 1.7 * back * back
end

return Toy
