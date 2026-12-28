--!strict
--[[
	Who won how often since this server started, for the board in the clubhouse. Only in memory: it is the story of one
	evening. Everybody counts here, also in private rooms and with a lot of help, where the world boards look away.

	The attribute `Tonight` of ReplicatedStorage.Match is a list as JSON, the best first: { { userId, name, wins } }.
]]

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Racers = require(script.Parent.Parent.Racers)

type Entry = { userId: number, name: string, wins: number, turn: number }

local Tonight = {}

local LONGEST = 6 -- names on the board
local entries: { Entry } = {}
local turn = 0

-- Several people can win together.
function Tonight.won(winners: { Racers.Racer })
	if #winners == 0 then
		return
	end
	turn += 1
	for _, racer in winners do
		local mine: Entry? = nil
		for _, entry in entries do
			if entry.userId == racer.userId then
				mine = entry
				break
			end
		end
		if mine then
			mine.wins += 1
			mine.turn = turn
		else
			table.insert(entries, { userId = racer.userId, name = racer.name, wins = 1, turn = turn })
		end
	end
	-- With equal wins, whoever had them first.
	table.sort(entries, function(a: Entry, b: Entry): boolean
		if a.wins ~= b.wins then
			return a.wins > b.wins
		end
		return if a.turn ~= b.turn then a.turn < b.turn else a.userId < b.userId
	end)
	local rows = {}
	for index = 1, math.min(#entries, LONGEST) do
		local entry = entries[index]
		rows[index] = { userId = entry.userId, name = entry.name, wins = entry.wins }
	end
	ReplicatedStorage.Match:SetAttribute("Tonight", HttpService:JSONEncode(rows))
end

return Tonight
