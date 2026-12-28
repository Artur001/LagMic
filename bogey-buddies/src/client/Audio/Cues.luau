--!strict
--[[
	Everything the game can play, by name, and how it sits in the mix. The names are those of our own sounds (audio/README.md).
	`free` is the stand-in from Roblox's library, `volume` is on top of both. To add a sound, add a line here.
]]

export type Group = "Sounds" | "Interface" | "Ambience" | "Music"

export type Cue = {
	group: Group,
	volume: number,
	free: string?, -- a name in FreeSounds.sounds
	freeSpeed: number, -- on top of the stand-in's own speed
	sway: number, -- random change of the pitch, 0.04 = 4 % up or down
	voices: number, -- so many at the same time
	gap: number, -- seconds before the same sound may start again (a louder one always may)
	rank: number, -- how much it matters when there are too many sounds; 1 is normal
	reach: number, -- heard up to this many studs away when it has a place in the world
	yields: number?, -- silent when the interface made another sound within so many seconds
	music: number?, -- while it plays the music goes down to this
}

local Cues: { [string]: Cue } = {}

local function add(group: Group, name: string, volume: number, free: string?, options: { [string]: any }?)
	local cue: Cue = {
		group = group,
		volume = volume,
		free = free,
		freeSpeed = 1,
		sway = 0,
		voices = if group == "Sounds" then 3 else 2,
		gap = 0.05,
		rank = if group == "Interface" then 2 else 1,
		reach = 130,
		yields = nil,
		music = nil,
	}
	for key, value in options or {} do
		(cue :: any)[key] = value
	end
	Cues[name] = cue
end

-- The ball ------------------------------------------------------------------

local HIT = { sway = 0.04, voices = 4, gap = 0.03 }
add("Sounds", "putt_soft", 0.9, "putt", HIT)
add("Sounds", "putt_mid", 1, "putt", HIT)
add("Sounds", "putt_hard", 1, "puttHard", HIT)
add("Sounds", "bounce_wood", 0.9, "wood", HIT)
add("Sounds", "bounce_stone", 0.9, "stone", HIT)
add("Sounds", "bounce_metal", 0.75, "metal", HIT)
add("Sounds", "bounce_soft", 0.9, "soft", HIT)
add("Sounds", "bounce_ice", 0.75, "stone", { freeSpeed = 1.5, sway = 0.04, voices = 4, gap = 0.03 })
add("Sounds", "ball_ball", 0.9, "ball", HIT)
add("Sounds", "land_turf", 0.8, "soft", { freeSpeed = 0.8, sway = 0.05, gap = 0.08 })
add("Sounds", "land_sand", 0.9, "sand", { sway = 0.05, gap = 0.15 })
add("Sounds", "cup_drop", 1, "cupRattle", { rank = 3, gap = 0.1 })
add("Sounds", "cup_ding", 0.8, "cupDing", { rank = 3, gap = 0.2 })
add("Sounds", "lip_out", 1, "cupRattle", { freeSpeed = 1.3, rank = 2, gap = 0.3 })
add("Sounds", "boing", 0.9, "boing", { sway = 0.06, gap = 0.08 })
add("Sounds", "trampoline", 0.9, "boing", { freeSpeed = 0.8, sway = 0.04, gap = 0.1 })
add("Sounds", "boost", 0.8, "boost", { sway = 0.03, gap = 0.2 })
add("Sounds", "portal_in", 0.8, "portalIn", { gap = 0.1 })
add("Sounds", "portal_out", 0.8, "portalOut", { gap = 0.1 })
add("Sounds", "cannon_load", 0.9, "cannonLoad", { gap = 0.1 })
add("Sounds", "cannon_fuse", 0.8, nil, { gap = 0.1 })
add("Sounds", "cannon_fire", 1, "cannonFire", { sway = 0.04, rank = 2, gap = 0.1, reach = 220 })
add("Sounds", "splash", 0.9, "splash", { sway = 0.05, gap = 0.1 })
add("Sounds", "bubbles", 0.5, "sink", { voices = 2, gap = 0.3 })
add("Sounds", "sizzle", 0.9, "zap", { voices = 2, gap = 0.2 })
add("Sounds", "fall_out", 0.6, nil, { voices = 2, gap = 0.3 })
add("Sounds", "respawn", 0.6, "portalOut", { voices = 2, gap = 0.2 })

-- Gadgets of the courses -----------------------------------------------------

add("Sounds", "gate", 0.6, "stone", { freeSpeed = 0.6, voices = 2, gap = 0.2, reach = 60 })
add(
	"Sounds",
	"swoosh_heavy",
	0.5,
	"swing",
	{ freeSpeed = 0.6, sway = 0.06, voices = 2, gap = 0.2, reach = 70 }
)
add("Sounds", "gravity_down", 0.8, "portalIn", { freeSpeed = 0.7, gap = 0.3 })
add("Sounds", "gravity_up", 0.8, "portalOut", { gap = 0.3 })
add("Sounds", "launch", 1, "boost", { rank = 2, gap = 0.1, reach = 220 })
add("Sounds", "tube", 0.8, "boost", { freeSpeed = 0.8, gap = 0.2 })
add("Sounds", "switch", 0.8, "toggle", { gap = 0.1 })
add("Sounds", "sand_slide", 0.7, "sand", { gap = 0.4 })

-- Party items ----------------------------------------------------------------

add("Sounds", "item_spawn", 0.6, "portalOut", { gap = 0.3 })
add("Sounds", "item_pick", 0.9, "coin", { freeSpeed = 0.9, gap = 0.08 })
add("Sounds", "item_denied", 0.7, "toggle", { freeSpeed = 0.7, voices = 1, gap = 0.3 })
add("Sounds", "goo", 0.8, "sand", { freeSpeed = 1.4, sway = 0.06, gap = 0.2 })
add("Sounds", "spring", 0.9, "boing", { freeSpeed = 1.3, sway = 0.05, gap = 0.1 })
add("Sounds", "freeze", 0.9, "metal", { freeSpeed = 1.5, gap = 0.1 })
add("Sounds", "unfreeze", 0.8, "stone", { freeSpeed = 1.6, gap = 0.1 })
add("Sounds", "shape_swap", 0.9, "confetti", { gap = 0.1 })
add("Sounds", "magnet", 0.9, "zap", { gap = 0.2 })
add("Sounds", "gust", 1, "swing", { freeSpeed = 0.5, voices = 2, gap = 0.5 })
add("Sounds", "bubble_on", 0.8, "portalOut", { gap = 0.1 })
add("Sounds", "bubble_pop", 1, "confetti", { freeSpeed = 1.3, rank = 2, gap = 0.1 })

-- The audience and the party -------------------------------------------------

local CROWD = { voices = 2, gap = 0.4, rank = 2, reach = 240 }
add("Sounds", "clap_small", 0.8, "clap", CROWD)
add("Sounds", "clap_big", 0.9, "clap", CROWD)
add("Sounds", "cheer", 0.9, "cheer", CROWD)
add("Sounds", "aww", 0.8, nil, CROWD)
add("Sounds", "horn", 0.7, "whistle", { sway = 0.05, gap = 0.3, reach = 240 })
add("Sounds", "confetti", 0.8, "confetti", { sway = 0.05, gap = 0.1, reach = 240 })
add("Sounds", "firework_up", 0.7, "fireworkUp", { sway = 0.05, gap = 0.1, reach = 400 })
add("Sounds", "firework_burst", 0.9, "fireworkBurst", { sway = 0.06, gap = 0.08, reach = 400 })
add("Sounds", "firework_crackle", 0.7, "zap", { voices = 2, gap = 0.2, reach = 400 })

-- The interface ---------------------------------------------------------------

add("Interface", "ui_hover", 0.6, "hover", { voices = 1, rank = 0.5, gap = 0.04 })
add("Interface", "ui_click", 1, "click")
add("Interface", "ui_back", 1, "click", { freeSpeed = 0.8 })
add("Interface", "ui_open", 0.9, "paper", { gap = 0.15 })
add("Interface", "ui_close", 0.8, "paper", { freeSpeed = 0.8, gap = 0.15 })
add("Interface", "ui_toggle_on", 1, "toggle", { freeSpeed = 1.1 })
add("Interface", "ui_toggle_off", 1, "toggle", { freeSpeed = 0.9 })
add("Interface", "ui_error", 0.9, "toggle", { freeSpeed = 0.7, voices = 1, gap = 0.2 })
add("Interface", "ui_buy", 1, "buy", { music = 0.6 })
add("Interface", "ui_equip", 1, "toggle")
add("Interface", "coin", 0.9, "coin", { sway = 0.03, gap = 0.06 })
add("Interface", "count_tick", 0.8, nil, { gap = 0.03 })
add("Interface", "vote", 1, "toggle", { freeSpeed = 1.2, gap = 0.08 })
add("Interface", "notify", 0.9, "cupDing", { voices = 1, gap = 0.4, yields = 0.5 })
add("Interface", "player_join", 0.8, "coin", { freeSpeed = 0.8, voices = 1, gap = 0.8, yields = 0.3 })
add("Interface", "player_leave", 0.6, "toggle", { freeSpeed = 0.7, voices = 1, gap = 0.8 })
add("Interface", "invite", 1, "cupDing", { voices = 1, gap = 1, music = 0.6 })
add("Interface", "scorecard", 0.9, "paper", { voices = 1, gap = 0.2 })
add("Interface", "power_tick", 0.8, nil, { gap = 0.02, rank = 1 })
add("Interface", "clock_tick", 0.8, "countdown", { voices = 1, gap = 0.3 })
add("Interface", "countdown", 1, "countdown", { voices = 1, gap = 0.3 })
add("Interface", "countdown_go", 1, "countdown", { freeSpeed = 2, voices = 1, gap = 0.3, music = 0.5 })
add("Interface", "time_up", 1, "timeUp", { voices = 1, gap = 1, rank = 3, music = 0.4 })
add("Interface", "hole_start", 0.9, "whistle", { voices = 1, gap = 1, music = 0.6 })
add("Interface", "level_up", 1, "levelUp", { voices = 1, gap = 1, rank = 3, music = 0.4 })

-- The end of a hole: one of these for the own ball.
add("Interface", "hole_ace", 1, "holeInOne", { voices = 1, gap = 1, rank = 4, music = 0.12 })
add("Interface", "hole_eagle", 1, "levelUp", { voices = 1, gap = 1, rank = 4, music = 0.25 })
add(
	"Interface",
	"hole_birdie",
	1,
	"holeDone",
	{ voices = 1, gap = 1, rank = 4, music = 0.35, freeSpeed = 1.1 }
)
add("Interface", "hole_par", 1, "holeDone", { voices = 1, gap = 1, rank = 4, music = 0.4 })
add(
	"Interface",
	"hole_over",
	0.9,
	"holeDone",
	{ voices = 1, gap = 1, rank = 4, music = 0.5, freeSpeed = 0.9 }
)
add("Interface", "hole_fail", 0.9, "fail", { voices = 1, gap = 1, rank = 4, music = 0.5 })

-- Loops -----------------------------------------------------------------------

add("Sounds", "roll_turf", 0.8, "roll", { freeSpeed = 0.7 })
add("Sounds", "roll_wood", 0.9, "roll")
add("Sounds", "roll_stone", 0.9, "roll", { freeSpeed = 1.1 })
add("Sounds", "roll_metal", 0.8, "roll", { freeSpeed = 1.3 })
add("Sounds", "roll_ice", 0.8, "roll", { freeSpeed = 1.5 })
add("Sounds", "roll_sand", 0.9, nil)
add("Sounds", "charge", 0.6, nil)
add("Ambience", "fan", 1, "fan", { reach = 40 })
add("Ambience", "windmill", 1, "fan", { freeSpeed = 0.6, reach = 60 })
add("Ambience", "clockwork", 1, nil, { reach = 40 })
add("Ambience", "conveyor", 1, nil, { reach = 35 })
add("Ambience", "water_flow", 1, "stream", { reach = 50 })
add("Ambience", "portal_hum", 1, "portalLoop", { reach = 26 })
add("Ambience", "magnet_hum", 1, "portalLoop", { freeSpeed = 0.7, reach = 26 })
add("Ambience", "meadow", 1, "meadow")
add("Ambience", "snow", 1, "snow")
add("Ambience", "bay", 1, "bay")
add("Ambience", "manor", 1, "manor")
add("Ambience", "nebula", 1, "nebula")
add("Ambience", "clubhouse", 1, "meadow")

return Cues
