--!strict
--[[
	The same props stand around on many holes, so each one is built once, out of sight, and copied after that.

	A template is a Model that stands at the origin. Whatever moves sits in a Folder of its own inside it.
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

-- Name of the Folder that holds what moves with a certain entry of the prop's movers.
function PropCache.groupName(number: number): string
	return `Mover{number}`
end

-- A library in which something changed since then needs new templates.
type Cache = { edition: number, templates: { [string]: Template } }
local caches: { [ArtLibrary.ArtLibrary]: Cache } = setmetatable({}, { __mode = "k" }) :: any

local function build(library: ArtLibrary.ArtLibrary, name: string, tint: string?): Template
	local art: ArtTypes.Art = Content.prop(name)
	local paints = PieceBuilder.paints(art.paints)
	local model = Instance.new("Model")
	model.Name = name

	local movers = {}
	local groups = {}
	for number, mover in art.movers or {} do
		movers[number] = Values.mover(mover)
		local group = Instance.new("Folder")
		group.Name = PropCache.groupName(number)
		group.Parent = model
		groups[number] = group
	end
	local color = if tint then Values.color(tint) else nil
	local pieces = art.pieces or {}
	local sculpted = PieceBuilder.sculpted(pieces, library)
	for _, piece in pieces do
		PieceBuilder.build(piece, sculpted[piece], paints, CFrame.identity, color, library, function(part)
			part.Parent = if piece.decor then groups[piece.decor] else model
		end)
	end
	return { model = model, movers = movers, art = art }
end

-- The template of a prop in a certain tint ("RRGGBB"). Never change it, copy its model.
function PropCache.get(library: ArtLibrary.ArtLibrary, name: string, tint: string?): Template
	local cache = caches[library]
	if not cache or cache.edition ~= library.edition then
		cache = { edition = library.edition, templates = {} }
		caches[library] = cache
	end
	local key = `{name} {tint or ""}`
	local template = cache.templates[key]
	if not template then
		template = build(library, name, tint)
		cache.templates[key] = template
	end
	return template
end

return PropCache
