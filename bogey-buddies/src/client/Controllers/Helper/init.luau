--!strict
--[[
	Looks after players of every age: asks somebody who struggles whether they want help, and somebody who has become good
	whether they want less; shows sounds as pictures, stamps bold lines, and lets the best round of one's own roll along.

	One question per match at most, and none at all after somebody has said no twice.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PreviewLevel = require(script.Parent.Parent.Aim.PreviewLevel)
local Captions = require(script.Captions)
local Card = require(script.Card)
local Frame = require(script.Parent.Parent.Frame)
local Ghost = require(script.Ghost)
local Holes = require(script.Parent.Holes)
local Judge = require(script.Judge)
local Mastery = require(ReplicatedStorage.Shared.Mastery)
local Settings = require(script.Parent.Settings)
local Stamp = require(script.Stamp)
local State = require(script.Parent.State)
local Toasts = require(script.Parent.Toasts)
local others = require(script.Parent.Parent.UI.Others)

local Helper = {}

local SLOWLY = 0.2 -- seconds between two looks
local NOW: { [string]: string } = {
	big = "You get lots of help now.",
	some = "You get a little help now.",
	none = "You play without help now.",
}
local LATER: { [string]: string } = {
	big = "From the next hole on you get lots of help.",
	some = "From the next hole on you get a little help.",
	none = "From the next hole on you play without help.",
}
local ICONS: { [string]: string } = { big = "hand", some = "hand", none = "star" }
local ORDER = { "some", "big", "none" }

local judge = Judge.new()
local card: Card.Card? = nil
local firstHole: number? = nil -- serial of the first hole this player sees
local answered = -1 -- os.clock() of the last answer
local looked = 0 -- seconds on it without a shot

-- Changes the help level and says from when on it counts.
function Helper.setHelp(level: string)
	Settings.set("help", level)
	Toasts.show((if PreviewLevel.waits() then LATER else NOW)[level], ICONS[level], "good")
end

-- For a single button: a little, a lot, none, a little ...
function Helper.nextHelp()
	local index = table.find(ORDER, Settings.get("help")) or 1
	Helper.setHelp(ORDER[index % #ORDER + 1])
end

-- A question is on the screen, and some keys belong to its answers. The key that has just answered belongs to it, too.
function Helper.isAsking(): boolean
	return (card ~= nil and card.isShown()) or os.clock() - answered < 0.2
end

local function closeCard()
	if card then
		card.close()
		card = nil
	end
end

local function ask(advice: Judge.Advice)
	local refusals = Settings.get("refusals") or 0
	if card or not Judge.mayAsk(judge, refusals) then
		return
	end
	judge.asked = true
	local more = advice == "more"
	local level = if more then "big" else "some"
	card = Card.open({
		level = level,
		text = if more
			then "Would you like some help? You will see where your ball goes."
			else "You are getting good! Try a bit less help?",
		yes = if more then "Yes, help me" else "Yes, let me try",
		no = "No, thanks",
		onAnswer = function(yes)
			card, answered = nil, os.clock()
			if yes then
				Helper.setHelp(level)
			else
				Settings.set("refusals", refusals + 1)
			end
		end,
	})
end

local function finished(record: State.Record, status: string)
	local hole = Holes.current
	if not hole then
		return
	end
	local strokes = record:GetAttribute("Strokes") :: number? or 0
	local target = Mastery.target(hole.doc)
	local rolling = State.get("Mode") ~= "Party"
	if status == "Holed" and rolling and strokes <= target then
		task.delay(0.7, Stamp.show, strokes)
	end
	local advice = Judge.hole(judge, PreviewLevel.current, status, strokes, hole.doc.par)
	if advice then
		ask(advice)
	end
end

-- The question makes room for everything else, and somebody who aims has other things in mind.
local function placeCard()
	local open = card
	if not open then
		return
	end
	local controls = others("Controls")
	if State.get("Phase") == "Podium" or (controls and controls.aiming) then
		closeCard()
		return
	end
	local hud, scores, menu = others("Hud"), others("Scores"), others("Menu")
	local busy = (hud and hud.announcing()) or (scores and scores.isShown()) or (menu and menu.isOpen())
	open.show(not busy)
end

local function watchFirstHole(dt: number)
	local hole = Holes.current
	if not hole or hole.serial ~= firstHole or PreviewLevel.current == "big" then
		return
	elseif State.mine("Strokes") ~= 0 then
		firstHole = nil
	elseif Holes.canShoot() then
		looked += dt
		if looked >= Judge.LONG_LOOK then
			firstHole = nil
			ask("more")
		end
	end
end

function Helper.start()
	Captions.start()
	Ghost.start()
	local current = Holes.current
	firstHole = if current then current.serial else nil
	local started = current ~= nil
	Holes.opened:connect(function(hole: Holes.Hole)
		if not started then
			started, firstHole = true, hole.serial
		end
	end)
	State.racerChanged:connect(function(record: State.Record, attribute: string)
		if attribute == "Status" and record == State.me() then
			local status = record:GetAttribute("Status")
			if status ~= "Playing" and status ~= "Waiting" then
				finished(record, status :: string)
			end
		end
	end)
	State.watch("Phase", function(phase)
		if phase == "Podium" then
			Judge.newMatch(judge)
		end
	end)
	local wait = 0
	Frame.on("Overlay", function(dt)
		wait += dt
		if wait >= SLOWLY then
			watchFirstHole(wait)
			wait = 0
			placeCard()
			Captions.update()
		end
	end)
end

return Helper
