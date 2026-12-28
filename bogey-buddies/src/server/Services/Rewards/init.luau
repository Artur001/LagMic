--!strict
--[[
	Coins, experience, medals, missions and the daily gift. Only people earn, bots do not. Everything is paid the moment
	it happens, so leaving early or a server that shuts down never takes away what somebody has.

	Coins are free and can only be earned by playing. Whoever plays for hours still gets some for every hole, just fewer.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Boards = require(script.Parent.Boards)
local Catalog = require(Shared.Catalog)
local Channel = require(script.Parent.Channel)
local Content = require(Shared.Content)
local Data = require(script.Parent.Data)
local Deeds = require(script.Deeds)
local Feats = require(script.Feats)
local Mastery = require(Shared.Mastery)
local Match = require(script.Parent.Match)
local Missions = require(Shared.Missions)
local Patches = require(script.Patches)
local Profile = require(Shared.Profile)
local Purse = require(script.Purse)
local Racers = require(script.Parent.Racers)
local Rules = require(Shared.Rules)
local Tonight = require(script.Tonight)

type Profile = Profile.Profile
type Racer = Racers.Racer
type Reason = Purse.Reason

local Rewards = {}

-- Gifts for the 1st, 2nd ... 7th day somebody plays, then from the start. Days without playing do not matter.
local GIFTS = { 30, 40, 50, 60, 70, 80, 150 }
local GIFT_DELAY = 5 -- seconds after joining: first things first
local FIRST_MATCH = 50 -- of a day
local BEST_ROUND = 30
local NO_HELP = 0.1 -- extra share of the coins of a hole for those who play without any help
local STAMP = 25 -- for the bold line of a hole, once
local PATCH = 50 -- for a new cloth patch
local MEDAL_COINS: { [string]: number } = { [""] = 0, bronze = 40, silver = 80, gold = 160 }
local KIND_WORDS = { Skin = "ball", Hat = "hat", Trail = "trail", Celebration = "celebration" }
local KIND_ICONS = { Skin = "ball", Hat = "hat", Trail = "trail", Celebration = "celebrate" }

--[[
	Coins per hour that are paid in full. Above that every hole pays a little less, down to a quarter at three times as
	much. Playing alone tires faster, because one easy hole can be repeated forever.
]]
local FULL_PAY, LEAST_PAY, ALONE = 2000, 0.25, 2
local earnedLately: { [number]: { coins: number, time: number } } = {}

local function lately(userId: number): number
	local entry = earnedLately[userId]
	return if entry then math.max(entry.coins - FULL_PAY * (os.clock() - entry.time) / 3600, 0) else 0
end

local function noteEarned(userId: number, coins: number)
	local weight = if Racers.people() == 1 then ALONE else 1
	-- Not above the limit, so that every break helps at once.
	local sum = math.min(lately(userId) + coins * weight, 3 * FULL_PAY)
	earnedLately[userId] = { coins = sum, time = os.clock() }
end

local function payRate(userId: number): number
	return math.clamp(1 - (lately(userId) - FULL_PAY) / (2 * FULL_PAY) * (1 - LEAST_PAY), LEAST_PAY, 1)
end

-- What counts for the leaderboards, kept until the match is over: only then we know whether the racer had help.
type Tally = { coins: number, aces: number }
local tallies: { [Racer]: Tally } = {}
-- Who had a lot of help and left during this match, by UserId: coming back does not wipe it out.
local helped: { [number]: boolean } = {}
-- Hits before "Restart" in this match, by UserId and hole.
local thrown: { [number]: { [number]: number } } = {}

local function tallyOf(racer: Racer): Tally
	local tally = tallies[racer]
	if not tally then
		tally = { coins = 0, aces = 0 }
		tallies[racer] = tally
	end
	return tally
end

local function countsForBoards(racer: Racer): boolean
	return not racer.helped and not helped[racer.userId]
end

local function commit(racer: Racer, won: boolean)
	local tally = tallies[racer]
	tallies[racer] = nil
	if tally and countsForBoards(racer) then
		Boards.add(racer.userId, "Coins", tally.coins)
		Boards.add(racer.userId, "Aces", tally.aces)
		Boards.add(racer.userId, "Wins", if won then 1 else 0)
	end
end

local function toast(player: Player, text: string, icon: string)
	Channel.tell(player, "Toast", { text = text, icon = icon, tone = "good" })
end

-- Paying -----------------------------------------------------------------------------------------------------------

local function announceUnlocked(player: Player, keys: { string }?)
	for index, key in keys or {} do
		local entry = Catalog.byKey(key)
		if entry and index <= 2 then
			toast(player, `You earned a new {KIND_WORDS[entry.kind]}: {entry.name}!`, KIND_ICONS[entry.kind])
		end
	end
end

-- `work` changes the profile and says what to pay for; it may run again on another profile (Services/Data).
local function pay(player: Player, work: (Profile) -> { Reason }): Purse.Reward?
	local reward: Purse.Reward?
	Data.change(player, function(profile)
		reward = Purse.pay(profile, work)
	end)
	return reward
end

local function send(player: Player, reward: Purse.Reward?, medal: string?)
	if reward and reward.coins > 0 then
		reward.medal = medal
		Channel.tell(player, "Reward", reward)
	end
	if reward then
		announceUnlocked(player, reward.unlocked)
	end
end

local function withFriends(racer: Racer, reasons: { Reason })
	local friends = racer.record:GetAttribute("FriendsHere")
	local bonus = Rules.friendBonus(if type(friends) == "number" then friends else 0)
	local coins = 0
	for _, reason in reasons do
		coins += reason.coins
	end
	local extra = math.floor(coins * bonus + 0.5)
	if extra > 0 then
		table.insert(reasons, { text = "Playing with friends", coins = extra })
	end
end

-- Days and missions ------------------------------------------------------------------------------------------------

local function report(player: Player, what: string, amount: number)
	local profile = Data.get(player)
	if not profile or not Missions.wants(profile, what) then
		return
	end
	local finished: { Missions.Template } = {}
	Data.change(player, function(mine)
		finished = Missions.count(mine, what, amount)
	end)
	for _, mission in finished do
		toast(player, `Mission done! {mission.text}.`, mission.icon)
	end
end

-- New missions, when a new day has begun since the last time.
local function newMissions(player: Player)
	local profile, today = Data.get(player), Missions.today()
	if not profile or (profile.missions.day >= today and #profile.missions.list == 3) then
		return
	end
	local reward = pay(player, function(mine)
		local owed = Missions.refresh(mine, today)
		return if owed > 0 then { { text = "Missions of last time", coins = owed } } else {}
	end)
	if reward and reward.coins > 0 then
		toast(player, "You finished missions last time. Here are your coins!", "check")
		send(player, reward)
	end
end

local function dailyGift(player: Player)
	local profile, today = Data.get(player), Missions.today()
	if not profile or not Data.isLoaded(player) or profile.lastDay >= today then
		return
	end
	-- The coins of a new player are their first gift.
	local new = profile.lastDay == 0
	local reward = pay(player, function(mine)
		mine.lastDay = today
		mine.streak += 1
		return if new
			then {}
			else {
				{ text = `Gift for day {mine.streak}`, coins = GIFTS[(mine.streak - 1) % #GIFTS + 1] },
			}
	end)
	if not new then
		toast(player, `Nice to see you again! Here is your gift for day {profile.streak}.`, "coin")
		send(player, reward)
	end
end

local function claim(player: Player, index: unknown): (boolean, any)
	if type(index) ~= "number" or not (index == 1 or index == 2 or index == 3) then
		return false, "There is no such mission"
	elseif not Data.isLoaded(player) then
		return false, "Your progress is still loading. Try again in a moment."
	end
	local coins: number?
	local reward = pay(player, function(profile)
		coins = Missions.claim(profile, index)
		return if coins then { { text = "Mission", coins = coins } } else {}
	end)
	if not coins then
		return false, "This mission is not finished yet"
	end
	if reward and reward.level then
		-- No "Reward" message: the menu is open and shows the coins itself.
		toast(player, `You are level {reward.level} now! You get {reward.coins - coins} extra coins.`, "star")
	end
	announceUnlocked(player, reward and reward.unlocked)
	return true, coins
end

-- Holes and matches ------------------------------------------------------------------------------------------------

local function holeText(score: Rules.HoleScore, par: number): string
	if score.outcome ~= "Holed" then
		return "Good try"
	end
	return if score.strokes <= par + 1 then Rules.strokeName(score.strokes, par) else "Sunk it"
end

local function finished(racer: Racer, number: number, score: Rules.HoleScore)
	local player = racer.player
	if not player or score.strokes == 0 then
		return -- somebody who is away does not earn anything
	end
	local id = Match.setup().holes[number]
	local par = Content.hole(id).par
	local hits = score.strokes + racer.practised
	if hits > score.strokes then
		thrown[racer.userId] = thrown[racer.userId] or {}
		thrown[racer.userId][number] = hits - score.strokes
	end
	Feats.finished(racer, score, par, report)

	local rate = payRate(racer.userId)
	local holed = score.outcome == "Holed"
	local reasons = {
		{
			text = holeText(score, par),
			coins = math.max(math.floor(Rules.holeCoins(score.outcome, score.strokes, par) * rate + 0.5), 1),
		},
	}
	if racer.record:GetAttribute("Help") == "none" and racer.pull == 0 then
		local extra = math.floor(reasons[1].coins * NO_HELP + 0.5)
		if extra > 0 then
			table.insert(reasons, { text = "Without help", coins = extra })
		end
	end
	withFriends(racer, reasons)
	-- Items do not make a bold line. "Restart" does: it is there to practise, and the stamp is paid only once.
	local bold = holed and not Match.mode().items and score.strokes <= Mastery.target(Content.hole(id) :: any)
	local coins = 0
	for _, reason in reasons do
		coins += reason.coins
	end
	send(
		player,
		pay(player, function(profile)
			local stats = profile.stats
			stats.strokes += hits
			if holed then
				Mastery.learn(profile, id)
				stats.holes += 1
				stats.aces += if hits == 1 then 1 else 0
			end
			local paid = table.clone(reasons)
			if bold and Mastery.stamp(profile, id) then
				table.insert(paid, { text = "Bold line", coins = STAMP })
				local course = Content.hole(id).course
				if Mastery.count(profile, course) == Mastery.HOLES then
					stats.boldCourses += 1
				end
			end
			return paid
		end)
	)
	noteEarned(racer.userId, coins)
	local tally = tallyOf(racer)
	tally.coins += coins
	tally.aces += if holed and hits == 1 then 1 else 0
end

type Round = { course: string, strokes: number, medal: string? }

-- The courses somebody played completely in this match, with every hit they made.
local function rounds(racer: Racer, setup: Match.Setup): { Round }
	local list: { Round } = {}
	if Match.mode().scoring ~= "Strokes" then
		return list
	end
	local extra: { [number]: number } = thrown[racer.userId] or {}
	for _, course in Content.courses() do
		local strokes, par, complete = 0, 0, true
		for _, id in course.holes do
			local number = table.find(setup.holes, id) or 0
			local score = racer.holes[number]
			if not score or score.outcome == "Late" or score.outcome == "Cut" or score.strokes == 0 then
				complete = false
				break
			end
			local weight = if Rules.golden(Match.mode(), number, #setup.holes) then 2 else 1
			strokes += score.score // weight + (extra[number] or 0)
			par += Content.hole(id).par
		end
		if complete then
			table.insert(list, { course = course.id, strokes = strokes, medal = Rules.medal(strokes, par) })
		end
	end
	return list
end

local ENDINGS = { "st", "nd", "rd" }
local function ordinal(place: number): string
	return `{place}{if place // 10 % 10 == 1 then "th" else ENDINGS[place % 10] or "th"}`
end

-- Holes of this match that somebody really played.
local function played(racer: Racer): number
	local count = 0
	for _, score in racer.holes do
		if score.outcome ~= "Late" and score.strokes > 0 then
			count += 1
		end
	end
	return count
end

-- Coins and wins go by the places among people. With practice opponents in between, the podium shows other ones, and the
-- line about the coins must not contradict it.
local function matchText(place: number, people: number, onPodium: number): string
	if people < 2 then
		return "Match finished"
	elseif place == 1 and onPodium > 1 then
		return "Best of the people"
	end
	return `{ordinal(onPodium)} place`
end

-- `place` is the one among people. Returns whether that was a win.
local function rewardMatch(
	racer: Racer,
	player: Player,
	place: number,
	people: number,
	onPodium: number,
	setup: Match.Setup
): boolean
	local holes = played(racer)
	local whole = holes * 2 >= #setup.holes
	local won = whole and people >= 2 and place == 1
	local friends = racer.record:GetAttribute("FriendsHere")
	local withFriend = type(friends) == "number" and friends > 0
	local mine = rounds(racer, setup)
	local earned = Patches.of(racer, setup, whole and withFriend)
	local new: { string } = {}
	local medal: string?
	for _, round in mine do
		medal = medal or round.medal
	end

	-- A match of three holes is a third of a match.
	local size = math.min(#setup.holes / 9, 2) * payRate(racer.userId)
	local base = { coins = Rules.matchCoins(place, people, holes, #setup.holes) * size }
	local reward = pay(player, function(profile)
		local reasons = {
			{
				text = matchText(place, people, onPodium),
				coins = math.max(math.floor(base.coins + 0.5), 1),
			},
		}
		withFriends(racer, reasons)
		for _, round in mine do
			local best = profile.best[round.course]
			local better = round.medal ~= nil
				and MEDAL_COINS[round.medal] > MEDAL_COINS[if best then best.medal else ""]
			if better then
				table.insert(reasons, {
					text = `{string.upper(string.sub(round.medal :: string, 1, 1))}{string.sub(
						round.medal :: string,
						2
					)} medal in {Content.course(round.course).name}`,
					coins = MEDAL_COINS[round.medal :: string] - MEDAL_COINS[if best then best.medal else ""],
				})
			elseif best and round.strokes < best.strokes then
				table.insert(reasons, { text = "Your best round so far", coins = BEST_ROUND })
			end
			profile.best[round.course] = {
				strokes = if best then math.min(best.strokes, round.strokes) else round.strokes,
				medal = if better then round.medal :: string elseif best then best.medal else "",
			}
		end
		new = Patches.add(profile, earned)
		for _, id in new do
			table.insert(reasons, { text = `New patch: {Patches.nameOf(id)}`, coins = PATCH })
		end
		if whole then
			local stats = profile.stats
			stats.matches += 1
			stats.wins += if won then 1 else 0
			stats.friendMatches += if withFriend then 1 else 0
			local day = profile.missions
			if not day.played then
				day.played = true
				table.insert(reasons, { text = "First match today", coins = FIRST_MATCH })
			end
		end
		return reasons
	end)
	if reward then
		reward.match = true
	end
	if reward and #new > 0 then
		reward.patches = new
		task.spawn(Patches.badges, player, new)
	end
	send(player, reward, medal)

	if reward then
		noteEarned(racer.userId, base.coins)
		tallyOf(racer).coins += reward.coins
	end
	commit(racer, won)
	if countsForBoards(racer) then
		for _, round in mine do
			Boards.best(racer.userId, round.course, round.strokes)
		end
	end

	if whole then
		report(player, "Match", 1)
		if withFriend then
			report(player, "FriendMatch", 1)
		end
		if people >= 2 and place <= 3 then
			report(player, "TopThree", 1)
		end
	end
	if medal then
		report(player, "Medal", 1)
	end
	return won
end

local function matchEnded(results: { Match.Result }, setup: Match.Setup)
	-- Bots are no opponents: places among people.
	local people: { Racer } = {}
	local places = {}
	for _, result in results do
		if result.racer.player and played(result.racer) > 0 then
			table.insert(people, result.racer)
			table.insert(places, result.place)
		end
	end
	local winners: { Racer } = {}
	for index, place in Rules.places(places) do
		local racer = people[index]
		if rewardMatch(racer, racer.player :: Player, place, #people, places[index], setup) then
			table.insert(winners, racer)
		end
	end
	Tonight.won(winners)
end

function Rewards.init()
	Feats.start(function(player: Player, what: string, amount: number)
		Deeds.note(player, what, amount)
		report(player, what, amount)
	end)
	Deeds.start()
	Data.loaded:connect(function(player: Player)
		local profile = Data.get(player)
		if profile then
			task.spawn(Patches.catchUp, player, profile)
		end
		newMissions(player)
		task.wait(GIFT_DELAY)
		dailyGift(player)
	end)
	Match.matchStarted:connect(function()
		table.clear(thrown)
		table.clear(tallies)
		table.clear(helped)
	end)
	Match.holeStarted:connect(function()
		for _, racer in Racers.list do
			if racer.player then
				newMissions(racer.player)
				dailyGift(racer.player)
			end
		end
	end)
	Match.finished:connect(finished)
	Match.matchEnded:connect(matchEnded)
	Racers.removed:connect(function(racer: Racer)
		commit(racer, false)
		if racer.helped then
			helped[racer.userId] = true
		end
	end)
	Boards.closing:connect(function()
		for racer in table.clone(tallies) do
			commit(racer, false)
		end
	end)
	Channel.onRequest("ClaimMission", claim)
end

return Rewards
