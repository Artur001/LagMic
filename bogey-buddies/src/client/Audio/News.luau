--!strict
--[[
	Sounds for what happens in the match: how the own hole ended, the last seconds, who comes and goes, votes and
	reactions. Clicks, coins, the start of a hole and the podium are played by the screens that show them.
]]

local Players = game:GetService("Players")

local Holes = require(script.Parent.Parent.Controllers.Holes)
local Loops = require(script.Parent.Loops)
local Others = require(script.Parent.Parent.UI.Others)
local State = require(script.Parent.Parent.Controllers.State)
local Voices = require(script.Parent.Voices)

type Reaction = { sound: string, volume: number, pitch: number }

local News = {}

local SETTLED = 5 -- seconds after our own start during which nobody "joins"
local LAST_SECONDS = 10
local FINAL_SECONDS = 3
local REACTIONS: { [string]: Reaction } = {
	confetti = { sound = "confetti", volume = 1, pitch = 1 },
	horn = { sound = "horn", volume = 1, pitch = 1 },
	clap = { sound = "clap_small", volume = 1, pitch = 1 },
	aww = { sound = "aww", volume = 1, pitch = 1 },
	wave = { sound = "swoosh_heavy", volume = 0.7, pitch = 1.7 },
	dance = { sound = "boing", volume = 0.5, pitch = 1.25 },
}

local startedAt = math.huge
local lastSecond = 0
local tension: Loops.Loop? = nil -- the rubber band while pulling

local function isMe(record: State.Record): boolean
	return record:GetAttribute("UserId") == Players.LocalPlayer.UserId
end

local function later(seconds: number, name: string, volume: number)
	task.delay(seconds, function()
		Voices.play(name, { volume = volume })
	end)
end

-- The own ball is in. The better the score, the bigger the party; a long hole still sounds friendly.
local function celebrate(strokes: number, par: number)
	local over = strokes - par
	if strokes == 1 then
		Voices.play("hole_ace")
		later(0.45, "cheer", 0.9)
		later(0.9, "clap_big", 0.9)
	elseif over <= -2 then
		Voices.play("hole_eagle")
		later(0.4, "clap_big", 0.8)
	elseif over == -1 then
		Voices.play("hole_birdie")
		later(0.4, "clap_small", 0.8)
	elseif over == 0 then
		Voices.play("hole_par")
		later(0.4, "clap_small", 0.45)
	else
		Voices.play("hole_over")
	end
end

local function onStatus(record: State.Record)
	local hole = Holes.current
	local status = record:GetAttribute("Status")
	local strokes = record:GetAttribute("Strokes") :: number? or 0
	if not hole then
		return
	elseif isMe(record) then
		if status == "Holed" then
			celebrate(strokes, hole.doc.par)
		elseif status == "Limit" then
			Voices.play("hole_fail")
		elseif status == "TimeUp" then
			Voices.play("time_up")
		elseif status == "Cut" then
			Voices.play("hole_over") -- the host went on: nobody was too slow
		end
	elseif status == "Holed" and strokes == 1 then
		later(0.3, "cheer", 0.45)
	end
end

local function onRacerChanged(record: State.Record, attribute: string)
	if attribute == "Status" then
		onStatus(record)
	elseif attribute == "Vote" and not isMe(record) and record:GetAttribute("Vote") ~= 0 then
		Voices.play("vote", { volume = 0.35, pitch = 1.12 })
	end
end

local function onReaction(payload: any)
	local reaction = if type(payload) == "table" then REACTIONS[payload.kind] else nil
	if reaction then
		local own = payload.id == State.myId()
		Voices.play(
			reaction.sound,
			{ volume = reaction.volume * (if own then 0.8 else 0.45), pitch = reaction.pitch }
		)
	end
end

local function isGuest(record: State.Record): boolean
	return not isMe(record) and not record:GetAttribute("Bot") and os.clock() - startedAt > SETTLED
end

-- Ten soft ticks, and three clear ones at the very end. Only for somebody who still has a ball to play.
local function countDown()
	local left = if State.get("Phase") == "Play" and State.mine("Status") == "Playing"
		then State.timeLeft()
		else nil
	local second = if left and left <= LAST_SECONDS then math.ceil(left) else 0
	if second ~= lastSecond then
		lastSecond = second
		if second > FINAL_SECONDS then
			Voices.play("clock_tick", { volume = 0.22 })
		elseif second > 0 then
			Voices.play("countdown", { volume = 0.25 })
		end
	end
end

local function stretch(controls: any)
	local power = if controls.aiming then controls.power else 0
	if power > 0.1 then
		tension = tension or Loops.start("charge", { volume = 0, fade = 0.15 })
	end
	if tension then
		tension:set(if power > 0.1 then 0.35 * power else 0, 0.75 + 0.7 * power)
	end
end

local controls: any = nil

function News.update()
	if controls then
		stretch(controls)
	end
end

-- A few times per second.
function News.updateSlowly()
	countDown()
end

-- Whether the player is pulling a shot right now.
function News.aiming(): boolean
	return controls ~= nil and controls.aiming
end

function News.start()
	startedAt = os.clock()
	State.racerChanged:connect(onRacerChanged)
	State.racerAdded:connect(function(record: State.Record)
		if isGuest(record) then
			Voices.play("player_join")
		end
	end)
	State.racerRemoved:connect(function(record: State.Record)
		if isGuest(record) then
			Voices.play("player_leave")
		end
	end)
	State.told:connect(function(name: string, payload: any)
		if name == "React" then
			onReaction(payload)
		end
	end)

	local phase = State.get("Phase")
	State.watch("Phase", function(new)
		local before = phase
		phase = new
		if new == "Podium" and before ~= new and before ~= nil then
			later(0.5, "clap_big", 0.7)
			if State.mine("Place") == 1 then
				later(0.9, "cheer", 0.8)
			end
		end
	end)

	controls = Others("Controls")
	if controls then
		controls.notch:connect(function(step: number)
			Voices.play("power_tick", { volume = 0.55 + 0.045 * step, pitch = 0.85 + 0.04 * step })
		end)
		controls.cancelled:connect(function()
			Voices.play("ui_back", { volume = 0.6 })
		end)
	end
end

return News
