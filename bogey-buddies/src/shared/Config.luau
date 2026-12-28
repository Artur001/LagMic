--!strict
--[[
	The settings an owner may want to change. Everything here is safe to edit; how the ball feels
	is in Physics/PhysicsConfig, and how the modes differ is in Modes.
]]

local Config = {
	-- The name in the messages of Output. Players see the one in src/first/Loading.client.luau: change both.
	GAME_NAME = "Bogey Buddies",

	-- People per server. Also set "Maximum Visitor Count" to this number in the Creator Dashboard.
	MAX_PLAYERS = 12,
	HOLES_PER_MATCH = 9,

	-- Practice opponents for somebody who is alone in a public server.
	BOTS = true,
	BOTS_FOR_ONE_PLAYER = 2,

	-- The course that a fresh server starts with (an easy one).
	FIRST_COURSE = "clover",
	FIRST_MODE = "Classic",

	-- The cup of a player who asked for a lot of help (setting "help") pulls slow balls from this many studs away.
	BIG_HELP_PULL = 4,

	-- Coins (in-game only, never sold).
	START_COINS = 100,
	FRIEND_BONUS = 0.2, -- extra share of coins per friend in the match ...
	FRIEND_BONUS_LIMIT = 0.6, -- ... up to this

	-- Ids of the badges on Roblox profiles, one for every cloth patch; 0: there is none (docs/SETUP.md says how to make them).
	BADGES = {
		clover = 0,
		frost = 0,
		cove = 0,
		manor = 0,
		nebula = 0,
		friends = 0,
	} :: { [string]: number },

	-- Saved data. Raise the version only to wipe everybody's progress.
	DATA_STORE = "Players_v1",
	LEADERBOARD_STORE = "Board_v1",

	-- Our own sounds and music. Insert the uploaded files into the place (docs/SETUP.md, step 5) and the game finds
	-- them by their names. Or write their ids here. Without them it plays sounds from Roblox's free library.
	OWN_SOUNDS = {
		main = "",
		loops = "",
		ambience = "",
	},
	OWN_MUSIC = {
		clubhouse = "",
		clover = "",
		frost = "",
		cove = "",
		manor = "",
		nebula = "",
		podium = "",
	},

	-- All times in seconds.
	Time = {
		-- A hole's clock starts when everybody has had time to look at it.
		INTRO = 4,
		-- Once two thirds have finished, or when only sleepers are left, the others get this long.
		HURRY = 35,
		-- After the last ball dropped.
		LAST_LOOK = 3,
		HOLE_RESULT = 5.5,
		-- The same for somebody who plays alone and does not have to read about anybody else.
		LAST_LOOK_ALONE = 2,
		HOLE_RESULT_ALONE = 3.8,
		GO_ON = 0.4, -- the score card goes away so soon after everybody has had enough of it
		PODIUM = 22,
		-- A ball that still rolls when the time is up may finish, and a shot made in time may arrive this much later.
		OVERTIME = 5,
		LATE_SHOT = 0.6,
		-- Without a clock (alone in a server, or in a room that wants it so) a hole ends only when nobody has touched
		-- anything for this long.
		QUIET_LIMIT = 300,
		-- In Rush, the own clock of somebody who joins in the middle of a hole starts after this, or with the first hit.
		ARRIVE = 10,
		-- Joining with less time than this left means watching until the next hole.
		LATE_LIMIT = 30,
		IDLE = 45,
	},
}

return Config
