--!strict
-- Reading the records of the racers the way the screen needs them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colours = require(ReplicatedStorage.Shared.Colours)
local Kit = require(script.Parent.Kit)
local Modes = require(ReplicatedStorage.Shared.Modes)
local Rules = require(ReplicatedStorage.Shared.Rules)
local State = require(script.Parent.Parent.Controllers.State)

type Record = State.Record

local Racer = {}

function Racer.name(record: Record): string
	return record:GetAttribute("DisplayName") :: string? or "Somebody"
end

function Racer.colour(record: Record): Color3
	return Colours.of(record:GetAttribute("Colour") :: number? or 1)
end

function Racer.who(record: Record): Kit.Who
	return {
		userId = record:GetAttribute("UserId") :: number? or 0,
		name = Racer.name(record),
		colour = Racer.colour(record),
	}
end

function Racer.isMe(record: Record): boolean
	return record:GetAttribute("UserId") == Players.LocalPlayer.UserId
end

-- The player behind a record, nil for bots.
function Racer.player(record: Record): Player?
	local userId = record:GetAttribute("UserId") :: number? or 0
	return if userId ~= 0 then Players:GetPlayerByUserId(userId) else nil
end

function Racer.mode(): Modes.Mode
	return Modes[State.get("Mode") or "Classic"] or Modes.Classic
end

-- 1, 2 ... for the leader and those behind. People without a score come last.
local function rank(record: Record): number
	local place = record:GetAttribute("Place") :: number? or 0
	return if place > 0 then place else 1000
end

function Racer.sorted(): { Record }
	local list = State.records()
	table.sort(list, function(a, b)
		local first, second = rank(a), rank(b)
		return if first ~= second then first < second else State.idOf(a) < State.idOf(b)
	end)
	return list
end

function Racer.strokes(count: number): string
	return if count == 1 then "1 stroke" else `{count} strokes`
end

-- The whole match so far: "-2", "E", or a time in modes that are scored by time. "–" before the first hole.
function Racer.standing(record: Record, mode: Modes.Mode): string
	if rank(record) == 1000 then
		return "–"
	elseif mode.scoring == "Time" then
		return Rules.format(mode, record:GetAttribute("Total") :: number? or 0)
	end
	return Rules.toPar(record:GetAttribute("ToPar") :: number? or 0)
end

return Racer
