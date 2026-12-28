--!strict
--[[
	Everybody who takes part: players and bots. Each racer has a record in ReplicatedStorage.Match.Racers
	whose attributes all clients can see (docs/ARCHITECTURE.md lists them). Other services change a
	racer only through Racers.set, so the record always tells the truth.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Signal = require(ReplicatedStorage.Shared.Signal)

export type Status =
	"Waiting" -- joined too late for this hole, plays the next one
	| "Playing"
	| "Holed"
	| "Limit"
	| "TimeUp"
	| "Skipped"
	| "Cut" -- the host of the room went on

export type Racer = {
	id: number, -- also the number of their ball
	player: Player?,
	userId: number, -- 0 for bots
	name: string,
	record: Configuration,
	status: Status,
	strokes: number, -- on this hole
	practised: number, -- hits on this hole before it was started again
	holes: { [number]: Rules.HoleScore }, -- by hole number
	vote: number,
	goesOn: boolean, -- has seen the score card and wants the next hole
	lastInput: number, -- os.clock()
	idle: boolean,
	pull: number, -- of the cup, as decided on the tee: more than 0 with a lot of help
	helped: boolean, -- had a lot of help on some hole of this match: does not count for world records
}

local Racers = {
	added = Signal.new(),
	removed = Signal.new(),
	list = {} :: { Racer },
}

local byPlayer: { [Player]: Racer } = {}
local COLOURS = 12

local function freeNumber(taken: (Racer) -> number, limit: number): number?
	for number = 1, limit do
		local free = true
		for _, racer in Racers.list do
			if taken(racer) == number then
				free = false
				break
			end
		end
		if free then
			return number
		end
	end
	return nil
end

-- A colour nobody has. In a full server a person gets one that only a bot has, because the bots leave soon.
local function freeColour(): number
	local function colourOf(racer: Racer): number
		return racer.record:GetAttribute("Colour") :: number
	end
	return freeNumber(colourOf, COLOURS)
		or freeNumber(function(racer)
			return if racer.player then colourOf(racer) else 0
		end, COLOURS)
		or COLOURS
end

function Racers.set(racer: Racer, name: string, value: any)
	racer.record:SetAttribute(name, value)
end

function Racers.setStatus(racer: Racer, status: Status)
	racer.status = status
	Racers.set(racer, "Status", status)
end

function Racers.setStrokes(racer: Racer, strokes: number)
	racer.strokes = strokes
	Racers.set(racer, "Strokes", strokes)
end

function Racers.add(player: Player?, name: string): Racer
	local id = freeNumber(function(racer)
		return racer.id
	end, 255) or 255
	local colour = freeColour()

	local record = Instance.new("Configuration")
	record.Name = tostring(id)
	local racer: Racer = {
		id = id,
		player = player,
		userId = if player then player.UserId else 0,
		name = name,
		record = record,
		status = "Waiting",
		strokes = 0,
		practised = 0,
		holes = {},
		vote = 0,
		goesOn = false,
		lastInput = os.clock(),
		idle = false,
		pull = 0,
		helped = false,
	}
	for key, value in
		{
			UserId = racer.userId,
			DisplayName = name,
			Bot = player == nil,
			Colour = colour,
			Status = "Waiting",
			Strokes = 0,
			Since = 0,
			Card = "",
			Total = 0,
			ToPar = 0,
			Place = 0,
			Vote = 0,
			Idle = false,
			Level = 1,
			Skin = "classic",
			Trail = "",
			Hat = "",
			Celebration = "confetti",
			Item = "",
			Help = "some",
			Title = "",
		} :: { [string]: any }
	do
		record:SetAttribute(key, value)
	end
	table.insert(Racers.list, racer)
	if player then
		byPlayer[player] = racer
	end
	record.Parent = ReplicatedStorage.Match.Racers
	Racers.added:fire(racer)
	return racer
end

function Racers.remove(racer: Racer)
	local index = table.find(Racers.list, racer)
	if index then
		table.remove(Racers.list, index)
		if racer.player then
			byPlayer[racer.player] = nil
		end
		Racers.removed:fire(racer)
		racer.record:Destroy()
	end
end

function Racers.of(player: Player): Racer?
	return byPlayer[player]
end

function Racers.byId(id: number): Racer?
	for _, racer in Racers.list do
		if racer.id == id then
			return racer
		end
	end
	return nil
end

function Racers.people(): number
	local count = 0
	for _, racer in Racers.list do
		if racer.player then
			count += 1
		end
	end
	return count
end

-- Any sign of life from the player.
function Racers.touch(racer: Racer)
	racer.lastInput = os.clock()
	if racer.idle then
		racer.idle = false
		Racers.set(racer, "Idle", false)
	end
end

function Racers.start()
	local function join(player: Player)
		if not byPlayer[player] then
			Racers.add(player, player.DisplayName)
		end
	end
	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		join(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local racer = byPlayer[player]
		if racer then
			Racers.remove(racer)
		end
	end)

	while true do
		task.wait(1)
		local now = os.clock()
		for _, racer in Racers.list do
			if racer.player and not racer.idle and now - racer.lastInput > Config.Time.IDLE then
				racer.idle = true
				Racers.set(racer, "Idle", true)
			end
		end
	end
end

return Racers
