--!strict
--[[
	The same props stand around on many holes, so each one is built once, out of sight, and copied after that.

	A template is a Model whose pivot is the prop's origin. Whatever moves sits in a Model of its own inside it, called
	"Mover1", "Mover2" and so on, after the number of its motion.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArtLibrary = require(script.Parent.ArtLibrary)
local ArtTypes = require(script.Parent.ArtTypes)
local Content = require(ReplicatedStorage.Shared.Content)
local HoleData = require(ReplicatedStorage.Shared.Physics.HoleData)
local PieceBuilder = require(script.Parent.PieceBuilder)
local Values = require(script.Parent.Values)

export type Template = {
	model: Model,
	movers: { HoleData.MoverData },
	art: ArtTypes.Art, -- lights, effects and sounds, straight from the file
}

local PropCache = {}

local caches: { [ArtLibrary.ArtLibrary]: { [string]: Template } } = setmetatable({}, { __mode = "k" }) :: any

local function build(library: ArtLibrary.ArtLibrary, name: string, tint: string?): Template
	local art: ArtTypes.Art = Content.prop(name)
	local paints = PieceBuilder.paints(art.paints)
	local model = Instance.new("Model")
	model.Name = name

	local movers = {}
	local groups = {}
	for number, mover in art.movers or {} do
		movers[number] = Values.mover(mover)
		local group = Instance.new("Model")
		group.Name = `Mover{number}`
		group.Parent = model
		groups[number] = group
	end
	local color = if tint then Values.color(tint) else nil
	for _, piece in art.pieces or {} do
		PieceBuilder.build(piece, paints, CFrame.identity, color, library, function(part)
			part.Parent = if piece.decor then groups[piece.decor] else model
		end)
	end
	model.WorldPivot = CFrame.identity
	return { model = model, movers = movers, art = art }
end

-- The template of a prop in a certain tint ("RRGGBB"). Never change it, copy its model.
function PropCache.get(library: ArtLibrary.ArtLibrary, name: string, tint: string?): Template
	local cache = caches[library]
	if not cache then
		cache = {}
		caches[library] = cache
	end
	local key = `{name} {tint or ""}`
	local template = cache[key]
	if not template then
		template = build(library, name, tint)
		cache[key] = template
	end
	return template
end

return PropCache
