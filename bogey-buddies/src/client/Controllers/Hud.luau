--!strict
--[[
	What is on the screen while a hole is played. The parts are in UI/Hud; this file decides what they
	show. Nothing here ever covers the ball: big things stay at the top, buttons in the lower corners,
	and everything fades while the player aims. The flight over a new hole belongs to the scenery: there is
	only the title at the lower edge, and the rest arrives with the ball.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local UI = script.Parent.Parent.UI
local Actions = require(UI.Hud.Actions)
local Announcer = require(UI.Hud.Announcer)
local BallSim = require(ReplicatedStorage.Shared.Physics.BallSim)
local Camera = require(script.Parent.Camera)
local Device = require(script.Parent.Parent.Device)
local Feed = require(UI.Hud.Feed)
local Frame = require(script.Parent.Parent.Frame)
local HoleSim = require(ReplicatedStorage.Shared.Netcode.HoleSim)
local Holes = require(script.Parent.Holes)
local Kit = require(UI.Kit)
local Mastery = require(ReplicatedStorage.Shared.Mastery)
local Practice = require(script.Parent.Practice)
local PreviewLevel = require(script.Parent.Parent.Aim.PreviewLevel)
local Racer = require(UI.Racer)
local Ranking = require(UI.Hud.Ranking)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Settings = require(script.Parent.Settings)
local State = require(script.Parent.State)
local Store = require(UI.Pages.Store)
local Strip = require(UI.Hud.Strip)
local Toasts = require(script.Parent.Toasts)
local Watching = require(UI.Hud.Watching)
local others = require(UI.Others)

local Hud = {}

local ORDER = 10
local AIMING = 0.35 -- how much of the screen's furniture is left while the player aims
local INTRO_WINDOW = 8 -- seconds after the start of a hole in which it is still introduced
local CHEERS, CHEER_SECONDS = 4, 4.2 -- reactions in a row, then one every so many seconds; a little slower than the server counts
local LONG_HOLE = 3 -- strokes over par from which on the result is not named any more

local screen: Kit.Screen
local strip: Strip.Strip
local ranking: Ranking.Ranking
local actions: Actions.Actions
local feed: Feed.Feed
local watching: Watching.Watching
local announcer: Announcer.Announcer

local stale = true -- something changed that the screen shows
local flying = false -- the camera flies over the hole
local crowded = false -- a question of the helper or a result is in the middle of the screen
local carded = false -- the score card is there
local lastStatus: string? = nil
local cheers, cheeredAt = CHEERS, 0 -- how many reactions were left when

-- What the player does ---------------------------------------------------------

local function openMenu()
	local menu = others("Menu")
	if menu then
		menu.toggle()
	end
end

local function openScores()
	local scores = others("Scores")
	if scores then
		scores.toggle()
	end
end

local function react(kind: string)
	local time = os.clock()
	local left = math.min(cheers + (time - cheeredAt) / CHEER_SECONDS, CHEERS)
	if left < 1 then
		Kit.sound("item_denied")
		return
	end
	cheers, cheeredAt = left - 1, time
	State.act("React", kind)
	if cheers < 1 then
		actions.restReactions((1 - cheers) * CHEER_SECONDS)
	end
end

local function useItem()
	local holding = (State.mine("Item") or "") ~= ""
	if State.mine("Status") ~= "Playing" then
		if holding and State.get("Phase") == "Play" then
			Kit.sound("item_denied")
			if State.get("NextHoleId") ~= "" then
				Toasts.show("You can use it on the next hole", "info")
			end
		end
	elseif holding then
		actions.itemUsed()
		State.act("UseItem", HoleSim.packYaw(Camera.direction()))
	elseif Racer.mode().items then
		Kit.sound("item_denied")
	end
end

local function putBack()
	if Practice.active then
		Practice.putBack()
	else
		State.act("Reset")
	end
end

local function alone(): boolean
	return State.get("Phase") == "Play" and State.mine("Status") == "Playing" and State.alone()
end

local function restart()
	if alone() then
		State.act("Restart")
	end
end

local function skip()
	if alone() then
		State.act("Skip")
	end
end

-- The keys that do the same as a button that wants to be held.
local function buttonOf(key: Enum.KeyCode): Kit.Button?
	if key == Enum.KeyCode.R or key == Enum.KeyCode.ButtonX then
		return actions.putBack
	elseif key == Enum.KeyCode.T or key == Enum.KeyCode.DPadLeft then
		return actions.restart
	elseif key == Enum.KeyCode.N or key == Enum.KeyCode.DPadRight then
		return actions.skip
	end
	return nil
end

local function tooShort()
	Toasts.show("Hold it a little longer", "hand", "info")
end

local function letGo(key: Enum.KeyCode)
	local button = buttonOf(key)
	if button then
		button.release()
	end
end

-- While the helper asks something, these keys are its answers.
local ANSWERS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.One] = true,
	[Enum.KeyCode.Two] = true,
	[Enum.KeyCode.DPadLeft] = true,
	[Enum.KeyCode.DPadRight] = true,
}

local function onKey(key: Enum.KeyCode)
	local phase = State.get("Phase")
	local helper = others("Helper")
	if ANSWERS[key] and helper and helper.isAsking() then
		return
	elseif key == Enum.KeyCode.M or key == Enum.KeyCode.DPadDown then
		openMenu()
	elseif phase == "Play" or phase == "HoleResult" then
		if key == Enum.KeyCode.G or key == Enum.KeyCode.DPadUp then
			actions.toggleReactions()
		elseif key == Enum.KeyCode.ButtonR2 or (key == Enum.KeyCode.E and Camera.mode ~= "Free") then
			useItem() -- in the free view E flies up
		elseif buttonOf(key) == actions.putBack then
			-- The ball itself is put back by Controls.
			if Practice.active or State.mine("Status") == "Playing" and (State.mine("Strokes") or 0) > 0 then
				actions.putBack.press(true)
			end
		elseif buttonOf(key) then
			if alone() then
				(buttonOf(key) :: Kit.Button).press()
			end
		elseif key.Value >= Enum.KeyCode.One.Value then
			local kind = actions.reactions[key.Value - Enum.KeyCode.One.Value + 1]
			if kind then
				react(kind)
			end
		end
	end
end

-- What the screen shows ----------------------------------------------------------

-- In Party the last hole counts double.
local function isGolden(): boolean
	return Rules.golden(Racer.mode(), State.get("HoleNumber") or 1, State.get("HoleCount") or 9)
end

local function refresh()
	local phase = State.get("Phase")
	local me = State.me()
	local status = me and me:GetAttribute("Status")
	local onHole = Holes.current ~= nil and (phase == "Play" or phase == "HoleResult")
	screen.gui.Enabled = onHole and not flying
	strip.pill.Visible = onHole and not flying
	if not onHole then
		return
	end
	local playing = phase == "Play" and status == "Playing"
	local strokes: number = if me then (me:GetAttribute("Strokes") :: number?) or 0 else 0
	strip.setStrokes(if status == "Waiting" then nil else strokes)

	local several = #State.records() > 1
	-- A phone has no room for the ranking beside a result or a question of the helper.
	ranking.gui.Visible = several and phase == "Play" and not (crowded and Kit.display.isCompact())
	if several then
		ranking.update()
	end

	local solo = alone()
	-- On a phone the score card needs the place of the buttons.
	local scores = others("Scores")
	local hasCard = scores ~= nil and scores.isShown()
	if hasCard and not carded then
		actions.toggleReactions(false) -- on a gamepad, A means the arrow of the card from now on
	end
	carded = hasCard
	actions.show({
		putBack = playing or Practice.active,
		canPutBack = strokes > 0 or Practice.active,
		look = phase == "Play",
		looking = Camera.mode == "Free",
		react = not (Kit.display.isCompact() and hasCard),
		alone = solo,
	})
	local seen = if not playing
			and phase == "Play"
			and Camera.mode == "Watch"
			and Camera.watching
		then State.record(Camera.watching)
		else nil
	local active = 0
	for _, record in State.records() do
		active += if record:GetAttribute("Status") == "Playing" then 1 else 0
	end
	local waitFor, last = Practice.waitingFor()
	watching.show({
		seen = seen,
		arrows = active > 1,
		waiting = phase == "Play" and status == "Waiting",
		offered = Practice.offered,
		practising = Practice.active,
		waitFor = waitFor,
		last = last,
	})
	-- The feed shares its corner with "restart" and "skip".
	feed.lift(if solo then 56 else 0)
end

local function introduce(hole: Holes.Hole)
	local number = State.get("HoleNumber") or 1
	strip.setHole(number, hole.doc.name, hole.doc.par, isGolden())
	Kit.setAccent(Color3.fromHex(hole.course.accent))
	if State.get("Phase") == "Play" and State.now() - hole.epoch < INTRO_WINDOW then
		-- Something to aim for, unless somebody is still busy with the basics.
		local bold = PreviewLevel.current ~= "big" and not Racer.mode().items
		announcer.intro({
			number = number,
			name = hole.doc.name,
			par = hole.doc.par,
			hint = hole.doc.hint,
			bold = if bold then Mastery.target(hole.doc) else nil,
			golden = isGolden(),
			low = Camera.mode == "Fly",
		})
	end
end

local function onCamera(mode: Camera.Mode)
	stale = true
	if flying and mode ~= "Fly" then
		announcer.hideIntro()
		for _, part in { screen.root, strip.pill } do
			Kit.fade(part, 0, 0)
			Kit.fade(part, 1, 0.3)
		end
	end
	flying = mode == "Fly"
end

local ENDINGS: { [string]: { string } } = {
	Limit = { "Good try!", "No strokes left. The next hole is yours!" },
	TimeUp = { "Good try!", "Time is up. The next hole is yours!" },
	Cut = { "On we go!", "The host starts the next hole." },
	Skipped = { "Skipped", "On to the next hole!" },
}

-- The own round on this hole is over: the server says so.
local function showResult(record: State.Record, status: string)
	local hole = Holes.current
	if not hole then
		return
	elseif status ~= "Holed" then
		local ending = ENDINGS[status] or ENDINGS.TimeUp
		announcer.result({ title = ending[1], text = ending[2], mood = "fine" })
		return
	end
	local par = hole.doc.par
	local strokes = record:GetAttribute("Strokes") :: number? or 1
	local mode = Racer.mode()
	local text = `{Racer.strokes(strokes)} · Par {par}`
	if mode.scoring == "Time" then
		local score = Rules.unpackCard(record:GetAttribute("Card") :: string? or "")[State.get("HoleNumber")]
		if score then
			text = `{Rules.format(mode, score.score)} seconds · {Racer.strokes(strokes)}`
		end
	elseif isGolden() then
		text = `{Racer.strokes(strokes)} · counts double`
	end
	announcer.result({
		-- "Six over" helps nobody. The ball is in, that is what counts.
		title = if strokes - par >= LONG_HOLE then "You made it!" else `{Rules.strokeName(strokes, par)}!`,
		text = text,
		mood = if strokes == 1
			then "ace"
			elseif strokes < par then "great"
			elseif strokes == par then "good"
			else "fine",
	})
end

local function tellOthers(record: State.Record, status: string)
	local hole = Holes.current
	if not hole or State.get("Phase") ~= "Play" then
		return
	elseif status == "Holed" then
		local strokes, par = record:GetAttribute("Strokes") :: number? or 1, hole.doc.par
		local words = if strokes - par >= LONG_HOLE then "Made it!" else Rules.strokeName(strokes, par)
		feed.add(record, words, if strokes == 1 then "star" else nil)
	elseif status == "Limit" then
		feed.add(record, "Good try!")
	end
end

local function onRacerChanged(record: State.Record, attribute: string)
	stale = true
	local mine = Racer.isMe(record)
	if attribute == "Status" then
		local status = record:GetAttribute("Status") :: string? or ""
		local over = status ~= "Playing" and status ~= "Waiting"
		if mine then
			if over and lastStatus == "Playing" then
				showResult(record, status)
			end
			lastStatus = status
		elseif over then
			tellOthers(record, status)
		end
	elseif attribute == "Item" and mine then
		local id = record:GetAttribute("Item") :: string? or ""
		local list = ReplicatedStorage.Shared:FindFirstChild("Items")
		local items: any = if list then (require :: any)(list) else {}
		local item = items[id]
		actions.setItem(item and { name = item.name, icon = item.icon, text = item.text })
	end
end

local function onReward(payload: any)
	local phase = State.get("Phase")
	if payload.match or (phase ~= "Play" and phase ~= "HoleResult") then
		return -- the podium shows these
	end
	local coins = payload.coins or 0
	if coins > 0 and not announcer.coins(coins) then
		-- The ribbon may come a moment after the coins.
		task.wait(0.3)
		if not announcer.coins(coins) then
			Toasts.show(`+{coins} coins`, "coin", "good")
		end
	end
	if payload.level then
		Toasts.show(`You are level {payload.level} now!`, "star", "good")
	end
end

local countsUp = false -- the clock shows how much the player has needed

-- What the clock says: how much time is left, or, where seconds are the score and nothing ends the hole, how much the
-- player has needed. It stops with the ball in the cup, a moment before the server has said so.
local function showClock()
	local left = if State.get("Phase") == "Play" then State.timeLeft() else nil
	if left then
		countsUp = false
		strip.setClock(math.ceil(left), if PreviewLevel.current == "big" then "quiet" else "normal")
		return
	end
	local hole, me = Holes.current, State.me()
	local since = if me then me:GetAttribute("Since") :: number? else nil
	if
		hole
		and me
		and since
		and me:GetAttribute("Status") == "Playing"
		and Racer.mode().scoring == "Time"
	then
		local track = hole.sim.tracks[State.idOf(me)]
		if not (track and track.ball and track.ball.state == BallSim.SUNK) then
			countsUp = true
			local needed = if since > 0 then math.max(State.now() - since, 0) else 0
			strip.setClock(math.floor(needed), "up")
		end
	elseif not countsUp then
		strip.setClock(nil)
	end
end

-- Most people have finished, and the server has shortened the clock for the others.
local function explainHurry(hurried: boolean?)
	if not hurried or State.mine("Status") ~= "Playing" then
		return
	end
	strip.popClock()
	Toasts.show(function(): string?
		local left = State.timeLeft()
		-- Somebody who was aiming reads it later, with the number that is right then.
		return if left
				and left > 5
				and State.mine("Status") == "Playing"
			then `The others are in: {math.ceil(left)} seconds!`
			else nil
	end, "clock", "info")
end

local calmFor = 0 -- seconds since the player aimed

local function everyFrame(dt: number)
	local controls = others("Controls")
	local aiming = controls ~= nil and controls.aiming == true
	if aiming ~= Hud.calm then
		Hud.calm = aiming
		if aiming then
			announcer.hideIntro()
			actions.toggleReactions(false)
		end
		-- Whoever asked Roblox for less transparency gets less of it here, too.
		local seen = if aiming then 1 - (1 - AIMING) * GuiService.PreferredTransparency else 1
		Kit.fade(screen.root, seen)
		Kit.fade(strip.pill, seen)
		Kit.fade(strip.menu.gui, seen)
	end
	-- The item is for the own round. Its button fades by itself, so not while the whole screen does.
	calmFor = if aiming then 0 else calmFor + dt
	if calmFor > 0.3 then
		actions.restItem(State.mine("Status") ~= "Playing")
	end
	showClock()
	local helper = others("Helper")
	if (announcer.busy() or (helper ~= nil and helper.isAsking())) ~= crowded then
		crowded = not crowded
		stale = true
	end
	if stale then
		stale = false
		refresh()
	end
end

-- Roblox's own player list would open together with the score card.
local function hideRobloxParts()
	-- On a TV nobody can type, and the window would only cover the course.
	if Device.screen == "TV" then
		local chat = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
		if chat then
			chat.Enabled = false
		end
	end
	for _, part in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Backpack, Enum.CoreGuiType.Health } do
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, part, false)
	end
end

Hud.calm = false -- the player aims, everything is faded

-- The card of a hole or the ribbon with a result is on the screen.
function Hud.announcing(): boolean
	return announcer ~= nil and announcer.busy()
end

function Hud.start()
	hideRobloxParts()
	-- The View button opens the score card instead of selecting something on the screen.
	GuiService.AutoSelectGuiEnabled = false

	screen = Kit.screen("Hud", ORDER)
	screen.gui.Enabled = false
	strip = Strip.new(openMenu)
	strip.pill.Visible = false
	ranking = Ranking.new(screen.root, openScores)
	feed = Feed.new(screen.root)
	watching = Watching.new(screen.root, {
		step = function(step: number)
			Camera.next(step)
		end,
		practise = Practice.begin,
		stop = Practice.stop,
	})
	announcer = Announcer.new(Kit.screen("HudNews", ORDER + 2).root)
	actions = Actions.new(screen.root, {
		putBack = putBack,
		look = function()
			Camera.free()
		end,
		react = react,
		restart = restart,
		skip = skip,
		useItem = useItem,
		tooShort = tooShort,
	})

	local function touch()
		stale = true
	end
	State.racerAdded:connect(touch)
	State.racerRemoved:connect(touch)
	State.racerChanged:connect(onRacerChanged)
	Camera.changed:connect(onCamera)
	Practice.changed:connect(touch)
	flying = Camera.mode == "Fly"
	local scores = others("Scores")
	if scores then
		scores.changed:connect(touch)
	end
	for _, name in { "Mode", "HoleNumber", "HoleCount" } do
		State.watch(name, touch)
	end
	local function showNews()
		strip.setNews(Store.claimable())
	end
	Store.changed:connect(showNews)
	showNews()
	State.watch("Hurried", explainHurry)
	State.watch("Phase", function(phase)
		stale = true
		if phase == "Podium" then
			announcer.clear()
			feed.clear()
		end
	end)
	State.told:connect(function(name: string, payload: any)
		if name == "Reward" and type(payload) == "table" then
			onReward(payload)
		end
	end)
	-- The camera has to decide first whether it flies over the hole.
	Holes.opened:connect(function(hole)
		stale, countsUp = true, false
		task.defer(introduce, hole)
	end)
	if Holes.current then
		task.defer(introduce, Holes.current)
	end
	local me = State.me()
	if me then
		lastStatus = me:GetAttribute("Status") :: string?
		onRacerChanged(me, "Item")
	end
	Settings.watch("leftHanded", function(left)
		actions.mirror(left == true)
		feed.mirror(left == true)
		watching.mirror(left == true)
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed then
			onKey(input.KeyCode)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		letGo(input.KeyCode)
	end)
	Frame.on("Overlay", everyFrame)
end

return Hud
