--!strict
--[[
	Practice opponents have no avatar, and now and then somebody's avatar does not arrive. So that no step of the podium is
	ever empty, their ball stands there instead: big, with its hat, and hopping for joy.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Avatars = require(script.Parent.Parent)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Colours = require(ReplicatedStorage.Shared.Colours)
local Figures = require(script.Parent.Parent.Parent.BallKit.Figures)
local Players = game:GetService("Players")
local State = require(script.Parent.Parent.Parent.Controllers.State)

type Figurine = { record: State.Record, ball: Figures.Figure, hat: Figures.Figure?, step: number }

type Data = {
	places: { CFrame },
	folder: Instance,
	shown: { [number]: Figurine },
	looked: number,
}

local Figurines = {}
Figurines.__index = Figurines

export type Figurines = typeof(setmetatable({} :: Data, Figurines))

local SCALE = 4.6 -- a ball is one stud wide
local HOP, HOPS = 1.5, 1.5 -- studs, per second
local LOOK_EVERY = 0.5
local TILT = CFrame.Angles(0.25, 0, -0.2)

local parts: { BasePart }, frames: { CFrame } = {}, {}

function Figurines.new(places: { CFrame }, folder: Instance): Figurines
	return setmetatable({ places = places, folder = folder, shown = {}, looked = -1 } :: Data, Figurines)
end

local function build(record: State.Record, step: number, folder: Instance): Figurine
	local skin = Catalog.get("Skin", record:GetAttribute("Skin") :: string) or Catalog.list("Skin")[1]
	local colour = Colours.of(record:GetAttribute("Colour") :: number? or 1)
	local ball = Figures.new(`ball_{skin.id}`, if skin.tint then colour else nil, folder)
	Figures.shape(ball, SCALE, Vector3.one)
	local hatId = record:GetAttribute("Hat") :: string?
	local hat: Figures.Figure? = nil
	if hatId and hatId ~= "" and Catalog.get("Hat", hatId) then
		local new = Figures.new(`hat_{hatId}`, nil, folder)
		Figures.shape(new, SCALE, Vector3.one)
		hat = new
	end
	return { record = record, ball = ball, hat = hat, step = step }
end

local function isCurrent(figurine: Figurine): boolean
	return Figures.isCurrent(figurine.ball) and (not figurine.hat or Figures.isCurrent(figurine.hat))
end

local function clear(figurine: Figurine)
	Figures.destroy(figurine.ball)
	if figurine.hat then
		Figures.destroy(figurine.hat)
	end
end

function Figurines._look(self: Figurines)
	for step in self.places do
		local wanted: State.Record? = nil
		for _, record in State.records() do
			if record:GetAttribute("Podium") == step then
				local player = Players:GetPlayerByUserId(record:GetAttribute("UserId") :: number)
				wanted = if Avatars.root(player) then nil else record
			end
		end
		local shown = self.shown[step]
		if shown and (shown.record ~= wanted or not isCurrent(shown)) then
			clear(shown)
			self.shown[step] = nil
		end
		if wanted and not self.shown[step] then
			self.shown[step] = build(wanted, step, self.folder)
		end
	end
end

function Figurines.step(self: Figurines, time: number, calm: boolean)
	if time - self.looked > LOOK_EVERY or self.looked < 0 then
		self.looked = time
		self:_look()
	end
	local count = 0
	for step, figurine in self.shown do
		local phase = time * HOPS + step * 0.31
		local up = if calm then 0 else math.abs(math.sin(phase * math.pi)) * HOP
		local base = self.places[step] * CFrame.new(0, SCALE / 2 + up, 0)
		count = Figures.place(figurine.ball, base * TILT, time, parts, frames, count)
		if figurine.hat then
			local top = base * CFrame.new(0, SCALE / 2, 0)
			count = Figures.place(figurine.hat, top, time, parts, frames, count)
		end
	end
	if count > 0 then
		for index = count + 1, #parts do
			parts[index], frames[index] = nil :: any, nil :: any
		end
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Figurines.destroy(self: Figurines)
	for _, figurine in self.shown do
		clear(figurine)
	end
	table.clear(self.shown)
end

return Figurines
