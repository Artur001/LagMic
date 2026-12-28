--!strict
--[[
	Sounds and music of Roblox's own free library, for as long as our own files are not in the place. Every id belongs to
	Roblox or one of its partners (Pro Sound Effects, APM), which any game may play; the names behind them were
	checked on their store pages. Best one first: ids that do not load are skipped, and `last` is a file that is
	part of every Roblox client. At most 250 different ones are allowed in one game.
]]

export type FreeSound = {
	ids: { string },
	last: string?,
	volume: number,
	speed: { number }, -- between these two
	region: { number }?, -- the part of the file that is used, in seconds
}

local BUILT_IN = "rbxasset://sounds/"

local function contentIds(numbers: { number }): { string }
	local list = {}
	for index, number in numbers do
		list[index] = `rbxassetid://{number}`
	end
	return list
end

local function sound(
	ids: { number },
	volume: number,
	speed: { number },
	region: { number }?,
	last: string?
): FreeSound
	return {
		ids = contentIds(ids),
		volume = volume,
		speed = speed,
		region = region,
		last = if last then BUILT_IN .. last else nil,
	}
end

local THUD, STEP, HOP = "action_jump_land.mp3", "action_footsteps_plastic.mp3", "action_jump.mp3"
local TICK, SPLASH, BANG = "volume_slider.ogg", "impact_water.mp3", "impact_explosion_03.mp3"

local FreeSounds = {}

local sounds: { [string]: FreeSound } = {
	putt = sound({ 9120907213, 9113304581, 12222140 }, 0.6, { 1.5, 1.9 }, { 0, 0.35 }, THUD),
	puttHard = sound({ 9120906684, 9113304581, 12222046 }, 0.8, { 1.2, 1.4 }, { 0, 0.6 }, THUD),
	swing = sound({ 9113318154, 9126284289, 12222200 }, 0.4, { 1, 1.2 }, nil, nil),
	wood = sound({ 9120907213, 9114790350, 12221984 }, 0.45, { 1.7, 2.3 }, { 0, 0.25 }, STEP),
	soft = sound({ 9114790350, 12221984, 9114768231 }, 0.35, { 1.1, 1.4 }, { 0, 0.3 }, THUD),
	stone = sound({ 9118628948, 9114768231, 9118627630 }, 0.45, { 1.2, 1.6 }, nil, STEP),
	metal = sound({ 9113134016, 9116669896, 9125594507 }, 0.4, { 1.2, 1.6 }, { 0, 0.8 }, STEP),
	ball = sound({ 9118628948, 9114768231, 12221984 }, 0.5, { 1.7, 2.2 }, { 0, 0.25 }, STEP),
	roll = sound({ 9125369865 }, 0.12, { 0.8, 0.9 }, nil, nil),
	cupRattle = sound({ 9116746015, 9114768231 }, 0.6, { 1.6, 1.8 }, { 0, 1.4 }, THUD),
	cupDing = sound({ 9126073011, 12221990, 9126072433 }, 0.5, { 1, 1 }, nil, TICK),
	holeDone = sound({ 12222253, 9126072433 }, 0.5, { 1, 1 }, nil, TICK),
	holeInOne = sound({ 1841605720, 1836370118, 9039520885 }, 0.7, { 1, 1 }, { 0, 5 }, TICK),
	splash = sound({ 9120584388, 9120584650, 1846549808 }, 0.6, { 0.95, 1.1 }, nil, SPLASH),
	sink = sound({ 9120311809, 9112752570 }, 0.3, { 1, 1 }, { 0, 2 }, nil),
	sand = sound({ 9113314703, 9114083544, 9113476350 }, 0.5, { 0.9, 1.1 }, { 0, 0.8 }, THUD),
	boing = sound({ 12222124 }, 0.6, { 0.9, 1.2 }, nil, HOP),
	boost = sound({ 9114323612, 12222095, 9125973984 }, 0.5, { 1.1, 1.3 }, { 0, 1.6 }, HOP),
	zap = sound({ 9114247505, 9126001430 }, 0.4, { 0.9, 1.2 }, { 0, 0.5 }, nil),
	portalIn = sound({ 9116384799, 9116420445 }, 0.5, { 1, 1.1 }, { 0, 2 }, HOP),
	portalOut = sound({ 9126062181, 9116384799 }, 0.5, { 1.4, 1.6 }, { 0, 2 }, HOP),
	portalLoop = sound({ 9116386540 }, 0.3, { 1, 1 }, nil, nil),
	cannonLoad = sound({ 9125973984, 9116231442 }, 0.4, { 0.8, 0.9 }, { 0, 0.7 }, nil),
	cannonFire = sound({ 9114363548, 9125402735, 12222065 }, 0.8, { 1, 1.1 }, { 0, 2.5 }, BANG),
	fan = sound({ 9112777624, 9116258071 }, 0.4, { 0.95, 1.05 }, nil, nil),
	fireworkUp = sound({ 12222065, 12222095 }, 0.4, { 1.2, 1.5 }, nil, HOP),
	fireworkBurst = sound({ 9114363548, 9125402735 }, 0.5, { 1.4, 1.8 }, { 0, 2 }, BANG),
	confetti = sound({ 9113263649, 9112872239 }, 0.5, { 1.2, 1.6 }, { 0, 1.5 }, HOP),
	cheer = sound({ 9112766203 }, 0.5, { 1, 1 }, { 2, 6 }, nil),
	clap = sound({ 9114671328, 9114670628 }, 0.5, { 0.95, 1.05 }, nil, nil),
	fail = sound({ 1836245036, 9113035026, 9113034219 }, 0.4, { 1, 1 }, { 0, 3 }, nil),
	hover = sound({ 10066931761 }, 0.15, { 1, 1 }, nil, nil),
	click = sound({ 10066968815, 12221967 }, 0.5, { 1, 1 }, nil, TICK),
	toggle = sound({ 12222183, 9114480402 }, 0.4, { 1, 1 }, nil, TICK),
	buy = sound({ 10066947742, 9117152867 }, 0.5, { 1, 1 }, nil, TICK),
	paper = sound({ 12222076, 9117221130 }, 0.5, { 1, 1 }, nil, TICK),
	countdown = sound({ 9113401879, 9125397532 }, 0.5, { 1, 1 }, nil, TICK),
	whistle = sound({ 9117258522, 9117261702 }, 0.4, { 1, 1 }, { 0, 1.5 }, TICK),
	timeUp = sound({ 9113083860, 9113086365 }, 0.5, { 1, 1 }, { 0, 2 }, TICK),
	coin = sound({ 9117152867, 9126072433 }, 0.5, { 1.2, 1.4 }, { 0, 0.8 }, TICK),
	levelUp = sound({ 9119221921, 1836370118, 12222253 }, 0.6, { 1, 1 }, { 0, 4 }, TICK),

	meadow = sound({ 9112781510, 9112742473 }, 0.5, { 1, 1 }, nil, nil),
	snow = sound({ 9116258071 }, 0.4, { 0.85, 0.85 }, nil, nil),
	bay = sound({ 9120549564 }, 0.25, { 0.8, 0.8 }, nil, nil),
	manor = sound({ 9112795295, 9112775175 }, 0.4, { 1, 1 }, nil, nil),
	nebula = sound({ 9119413354, 9125515917 }, 0.35, { 1, 1 }, nil, nil),
	stream = sound({ 9120549564 }, 0.4, { 1.1, 1.1 }, nil, nil),
}
FreeSounds.sounds = sounds

-- Playlists, by the name of our own piece of music. Most of these tracks are not made to repeat.
local music: { [string]: { string } } = {
	music_clubhouse = contentIds({ 1843404009, 1841476350, 1842228058, 15675069601 }),
	music_podium = contentIds({ 9039520885, 1841476350 }),
	music_clover = contentIds({ 1843640051, 1839857296, 9044702906, 1839620279, 9043887091 }),
	music_frost = contentIds({ 9038469771, 1839131582 }),
	music_cove = contentIds({ 1837779005, 1839879031, 1837052375, 1835925711, 1841610146 }),
	music_manor = contentIds({ 1837467226, 1839910215, 1837467234 }),
	music_nebula = contentIds({ 9043619812, 1838820399, 1848094128 }),
}
FreeSounds.music = music

return FreeSounds
