--!strict
--[[
	Which music plays: every course has its own piece, which goes on from hole to hole; the podium has a lively one. While
	somebody pulls a shot it steps back a little.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.Content)
local Frame = require(script.Parent.Parent.Frame)
local Holes = require(script.Parent.Holes)
local Mixer = require(script.Parent.Parent.Audio.Mixer)
local MusicPlayer = require(script.Parent.Parent.Audio.MusicPlayer)
local News = require(script.Parent.Parent.Audio.News)
local State = require(script.Parent.State)

local Music = {}

local LOBBY, PODIUM = "music_clubhouse", "music_podium"
local PARTY = 45 -- seconds of podium music; when a host takes longer to choose, it gets calmer
local WHILE_AIMING = 0.6

local podiumSince = 0
local prepared = ""

local function choose(): string
	local hole = Holes.current
	if State.get("Phase") == "Podium" then
		return if os.clock() - podiumSince < PARTY then PODIUM else LOBBY
	end
	return if hole then hole.course.music else LOBBY
end

-- The next piece should be there when it is needed.
local function lookAhead()
	local phase, name = State.get("Phase"), ""
	if phase == "Podium" then
		local id = State.get("NextHoleId")
		if type(id) == "string" and id ~= "" then
			name = Content.course(Content.hole(id).course).music
		end
	elseif State.get("HoleNumber") == State.get("HoleCount") then
		name = PODIUM
	end
	if name ~= "" and name ~= prepared then
		prepared = name
		MusicPlayer.prepare(name)
	end
end

function Music.start()
	State.watch("Phase", function(phase)
		if phase == "Podium" then
			podiumSince = os.clock()
		end
	end)
	Frame.on("Overlay", function(dt)
		if News.aiming() then
			Mixer.duck("aiming", WHILE_AIMING, 0.2)
		end
		MusicPlayer.update(dt)
	end)
	while true do
		MusicPlayer.want(choose())
		lookAhead()
		task.wait(0.25)
	end
end

return Music
