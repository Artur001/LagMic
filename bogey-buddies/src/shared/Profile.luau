--!strict
--[[
	A player's saved progress. New fields get their default from here when an old profile is loaded.
	Everything in it may be shown to the player it belongs to.
]]

local Config = require(script.Parent.Config)

export type Settings = {
	music: number, -- 0 to 1
	sounds: number,
	ambience: number,
	invert: boolean, -- pull direction
	sensitivity: number, -- 0.5 to 2
	leftHanded: boolean,
	buttonMode: boolean, -- hit with a button instead of letting go
	lastPower: boolean, -- mark the power of the last shot
	otherAims: boolean, -- show where others aim
	reduceMotion: boolean,
	quality: string, -- auto, low, medium, high
	captions: boolean, -- show sounds as small pictures
	ghost: boolean, -- a ghost of the own best round, when alone
	refusals: number, -- how often somebody said no when the game offered help
	help: string, -- big: long aim preview and a cup that pulls a little; some: short preview; none
}

export type Mission = {
	id: string,
	goal: number,
	progress: number,
	claimed: boolean,
}

export type Profile = {
	coins: number,
	xp: number,
	owned: { [string]: boolean }, -- catalog keys such as "skin:marble"
	equipped: { [string]: string }, -- kind to id
	settings: Settings,
	stats: {
		matches: number,
		wins: number,
		holes: number,
		strokes: number,
		aces: number,
		friendMatches: number, -- together with at least one friend
		boldCourses: number, -- with the stamp of every hole
	},
	best: { [string]: { strokes: number, medal: string } }, -- by course, complete rounds only
	stamps: { [string]: number }, -- by course, one bit for every hole whose bold line was equalled (Shared/Mastery)
	known: { [string]: number }, -- the same for every hole that was finished at least once
	patches: { [string]: boolean }, -- cloth patches, once each: by course, for playing all of it, and "friends"
	missions: { day: number, list: { Mission }, played: boolean }, -- played: finished a match on that day
	visits: number,
	lastDay: number, -- days since 1970, for the daily gift
	streak: number,
}

local Profile = {}

function Profile.new(): Profile
	return {
		coins = Config.START_COINS,
		xp = 0,
		owned = {},
		equipped = { Skin = "classic", Trail = "", Hat = "", Celebration = "confetti" },
		settings = {
			music = 0.5,
			sounds = 0.8,
			ambience = 0.6,
			invert = false,
			sensitivity = 1,
			leftHanded = false,
			buttonMode = false,
			lastPower = true,
			otherAims = true,
			reduceMotion = false,
			quality = "auto",
			captions = false,
			ghost = false,
			refusals = 0,
			help = "some",
		},
		stats = {
			matches = 0,
			wins = 0,
			holes = 0,
			strokes = 0,
			aces = 0,
			friendMatches = 0,
			boldCourses = 0,
		},
		best = {},
		stamps = {},
		known = {},
		patches = {},
		missions = { day = 0, list = {}, played = false },
		visits = 0,
		lastDay = 0,
		streak = 0,
	}
end

return Profile
