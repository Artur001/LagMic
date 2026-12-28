--!strict
--[[
	Three small goals per day, the same for everybody: an easy one, one that takes some skill, and an adventure.
	A day begins at midnight UTC. Nothing is lost when a day is missed.

	A mission counts one thing that happens during play (`counts`). Which things there are and when they happen is
	decided by Services/Rewards. Every easy and skill mission can be done alone, on any course and in any mode, so
	nobody is ever stuck with three goals that are out of reach.
]]

local Profile = require(script.Parent.Profile)

export type Kind = "easy" | "skill" | "adventure"

export type Template = {
	id: string,
	kind: Kind,
	counts: string,
	goal: number,
	text: string,
	icon: string,
	coins: number,
}

type Saved = {
	day: number,
	list: { Profile.Mission },
	played: boolean, -- finished a match on this day
}

local COINS: { [Kind]: number } = { easy = 40, skill = 70, adventure = 100 }

local lists: { [Kind]: { Template } } = { easy = {}, skill = {}, adventure = {} }
local byId: { [string]: Template } = {}

local function add(kind: Kind)
	return function(id: string, goal: number, icon: string, text: string, counts: string)
		local template = {
			id = id,
			kind = kind,
			counts = counts,
			goal = goal,
			text = text,
			icon = icon,
			coins = COINS[kind],
		}
		assert(not byId[id], `two missions are called {id}`)
		table.insert(lists[kind], template)
		byId[id] = template
	end
end

local easy = add("easy")
easy("holes6", 6, "flag", "Sink the ball on 6 holes", "Hole")
easy("putts25", 25, "ball", "Hit the ball 25 times", "Putt")
easy("cheer5", 5, "clap", "Cheer or wave 5 times", "Cheer")
easy("par2", 2, "star", "Finish 2 holes in par or better", "Par")
easy("dry5", 5, "flag", "Finish 5 holes without a splash", "Dry")
easy("bounce20", 20, "ball", "Bounce off 20 walls", "Bounce")
easy("match1", 1, "trophy", "Play a match to the end", "Match")
easy("vote2", 2, "trophy", "Play 2 matches to the end", "Match") -- once for votes, which private rooms do not have
easy("roll3", 3, "ball", "Make 3 very long putts", "Roll")
easy("few4", 4, "strokes", "Finish 4 holes with 4 hits or less", "Few")

local skill = add("skill")
skill("birdie3", 3, "star", "Finish 3 holes under par", "Birdie")
skill("double", 1, "star", "Finish 2 holes in a row under par", "DoubleBirdie")
skill("far2", 2, "crosshair", "Sink 2 balls from far away", "Far")
skill("bank3", 3, "crosshair", "Sink 3 balls after they bounce off a wall", "Bank")
skill("par6", 6, "star", "Finish 6 holes in par or better", "Par")
skill("parrow3", 1, "star", "Finish 3 holes in a row in par or better", "TripleParRow")
skill("dry9", 9, "flag", "Finish 9 holes without a splash", "Dry")
skill("two2", 2, "strokes", "Sink the ball with 2 hits on 2 holes", "Two")
skill("clean3", 3, "crosshair", "Finish 3 holes without touching a wall", "Clean")
skill("holes12", 12, "flag", "Sink the ball on 12 holes", "Hole")
skill("ace1", 1, "trophy", "Sink a hole in one", "Ace")

local adventure = add("adventure")
adventure("friend1", 1, "friends", "Play a match with a friend", "FriendMatch")
adventure("bumper10", 10, "spring", "Get kicked by 10 bumpers", "Kick")
adventure("boost8", 8, "rush", "Roll over 8 boost pads", "Boost")
adventure("fly2", 2, "ball", "Fly through a portal or out of a cannon 2 times", "Fly")
adventure("party6", 6, "party", "Sink the ball on 6 holes in Party mode", "PartyHole")
adventure("rush6", 6, "rush", "Sink the ball on 6 holes in Rush mode", "RushHole")
adventure("classic9", 9, "classic", "Sink the ball on 9 holes in Classic mode", "ClassicHole")
adventure("courses3", 3, "flag", "Play on 3 different courses", "NewCourse")
adventure("medal1", 1, "medal_gold", "Win a medal", "Medal")
adventure("top3", 1, "crown", "Finish a match against others in the top three", "TopThree")
adventure("splash3", 3, "ball", "Splash into the water 3 times, just for fun", "Splash")
adventure("two_matches", 2, "trophy", "Play 2 matches to the end", "Match")
adventure("item5", 5, "party", "Use 5 party items", "Item")

-- Steps through a list that share no factor with its length, so that a mission comes back only after all others.
local STEP: { [Kind]: number } = { easy = 3, skill = 4, adventure = 5 }
local ORDER: { Kind } = { "easy", "skill", "adventure" }

local Missions = {
	-- Extra coins for the third mission of a day.
	ALL_DONE = 50,
	lists = lists,
}

function Missions.get(id: string): Template?
	return byId[id]
end

function Missions.today(): number
	return math.floor(os.time() / 86400)
end

-- Seconds until the next missions.
function Missions.secondsLeft(): number
	return 86400 - os.time() % 86400
end

function Missions.ofDay(day: number): { Template }
	local picks: { Template } = {}
	for _, kind in ORDER do
		local list = lists[kind]
		local first = day * STEP[kind] % #list
		-- Never two that count the same.
		for shift = 0, #list - 1 do
			local pick = list[(first + shift) % #list + 1]
			local twin = false
			for _, other in picks do
				twin = twin or other.counts == pick.counts
			end
			if not twin then
				table.insert(picks, pick)
				break
			end
		end
	end
	return picks
end

-- Saved missions without anything unknown or impossible.
function Missions.clean(saved: unknown): Saved
	local raw: any = if type(saved) == "table" then saved else {}
	local day = if type(raw.day) == "number" and raw.day == raw.day
		then math.max(math.floor(raw.day), 0)
		else 0
	local result: Saved = { day = day, list = {}, played = raw.played == true }
	for _, mission in if type(raw.list) == "table" then raw.list else {} do
		local template = type(mission) == "table" and type(mission.id) == "string" and byId[mission.id]
		if template and #result.list < 3 then
			local progress = if type(mission.progress) == "number"
					and mission.progress == mission.progress
				then mission.progress
				else 0
			table.insert(result.list, {
				id = template.id,
				goal = template.goal,
				progress = math.clamp(math.floor(progress), 0, template.goal),
				claimed = mission.claimed == true,
			})
		end
	end
	return result
end

local function allClaimed(list: { Profile.Mission }): boolean
	for _, mission in list do
		if not mission.claimed then
			return false
		end
	end
	return true
end

-- What the reward of a finished mission is, nil when there is nothing to collect. Marks it as collected.
function Missions.claim(profile: Profile.Profile, index: number): number?
	local list = profile.missions.list
	local mission = list[index]
	local template = mission and byId[mission.id]
	if not template or mission.claimed or mission.progress < mission.goal then
		return nil
	end
	mission.claimed = true
	return template.coins + if #list == 3 and allClaimed(list) then Missions.ALL_DONE else 0
end

--[[
	Gives the profile the missions of this day if it has older ones. Returns the coins of finished missions that
	nobody collected: they are paid now, not lost.
]]
function Missions.refresh(profile: Profile.Profile, day: number): number
	local missions = profile.missions
	-- A clock that is behind (another server) must not hand out the same missions twice.
	if missions.day >= day and #missions.list == 3 then
		return 0
	end
	local owed = 0
	for index in missions.list do
		owed += Missions.claim(profile, index) or 0
	end
	local list: { Profile.Mission } = {}
	for _, template in Missions.ofDay(day) do
		table.insert(list, { id = template.id, goal = template.goal, progress = 0, claimed = false })
	end
	profile.missions = { day = day, list = list, played = false }
	return owed
end

-- Whether something that just happened moves one of the missions.
function Missions.wants(profile: Profile.Profile, what: string): boolean
	for _, mission in profile.missions.list do
		local template = byId[mission.id]
		if template and template.counts == what and mission.progress < mission.goal then
			return true
		end
	end
	return false
end

-- Counts it. Returns the missions that this finished.
function Missions.count(profile: Profile.Profile, what: string, amount: number): { Template }
	local finished = {}
	for _, mission in profile.missions.list do
		local template = byId[mission.id]
		if template and template.counts == what and mission.progress < mission.goal then
			mission.progress = math.min(mission.progress + amount, mission.goal)
			if mission.progress == mission.goal then
				table.insert(finished, template)
			end
		end
	end
	return finished
end

return Missions
