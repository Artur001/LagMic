--!strict
--[[
	Turns whatever was saved (old, damaged, from a newer version of the game) into a profile the game can trust.

	Things this server does not know are kept where they do no harm: during an update old and new servers run side by
	side, and a ball bought on a new server must not vanish because the player visits an old one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Catalog = require(Shared.Catalog)
local Mastery = require(Shared.Mastery)
local Missions = require(Shared.Missions)
local Profile = require(Shared.Profile)

type Checker = (value: unknown) -> any

local Clean = {}

local LIMIT = 1e9 -- far more than anybody earns, and exact in every number format
local KEYS = 500 -- entries of a table that may come from a newer version

-- A finite number within the range, or nil.
local function number(value: unknown, low: number, high: number): number?
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	return math.clamp(value, low, high)
end

local function count(value: unknown): number
	return math.floor(number(value, 0, LIMIT) or 0)
end

local function between(low: number, high: number): Checker
	return function(value)
		return number(value, low, high)
	end
end

local function yesOrNo(value: unknown): any
	return if type(value) == "boolean" then value else nil
end

local function oneOf(...: string): Checker
	local choices = { ... }
	return function(value)
		return if type(value) == "string" and table.find(choices, value) then value else nil
	end
end

local SETTINGS: { [string]: Checker } = {
	music = between(0, 1),
	sounds = between(0, 1),
	ambience = between(0, 1),
	invert = yesOrNo,
	sensitivity = between(0.5, 2),
	leftHanded = yesOrNo,
	buttonMode = yesOrNo,
	lastPower = yesOrNo,
	otherAims = yesOrNo,
	reduceMotion = yesOrNo,
	quality = oneOf("auto", "low", "medium", "high"),
	captions = yesOrNo,
	ghost = yesOrNo,
	refusals = between(0, 2),
	help = oneOf("big", "some", "none"),
}

-- The value a setting gets, nil when there is no such setting or the value makes no sense.
function Clean.setting(name: unknown, value: unknown): any
	local check = type(name) == "string" and SETTINGS[name]
	return if check then check(value) else nil
end

local function tableOf(value: unknown): { [any]: any }
	return if type(value) == "table" then value :: any else {}
end

-- A short word such as "skin:marble" or "clover".
local function isKey(value: unknown): boolean
	return type(value) == "string" and #value <= 40 and string.match(value, "^[%w_:%-]+$") ~= nil
end

-- What a newer version of the game has added stays as it is.
local function keepUnknown(from: { [any]: any }, into: { [any]: any })
	local left = KEYS
	for key, value in from do
		if into[key] == nil and isKey(key) and left > 0 then
			left -= 1
			into[key] = value
		end
	end
end

-- What the player wears: known, and theirs.
function Clean.equipped(profile: Profile.Profile, kind: string, id: unknown): string
	local entry = if type(id) == "string" then Catalog.get(kind, id) else nil
	if entry and Catalog.owned(entry, profile) then
		return entry.id
	elseif id == "" and (kind == "Hat" or kind == "Trail") then
		return ""
	end
	return Profile.new().equipped[kind] or ""
end

function Clean.profile(saved: unknown): Profile.Profile
	local raw = tableOf(saved)
	local profile = Profile.new()

	profile.coins = if type(raw.coins) == "number" then count(raw.coins) else profile.coins
	profile.xp = count(raw.xp)
	profile.visits = count(raw.visits)
	profile.lastDay = count(raw.lastDay)
	profile.streak = count(raw.streak)

	for name in profile.stats :: any do
		(profile.stats :: any)[name] = count(tableOf(raw.stats)[name])
	end
	for name in SETTINGS do
		local value = Clean.setting(name, tableOf(raw.settings)[name])
		if value ~= nil then
			(profile.settings :: any)[name] = value
		end
	end

	local left = KEYS
	for key, owned in tableOf(raw.owned) do
		if owned == true and isKey(key) and left > 0 then
			left -= 1
			profile.owned[key] = true
		end
	end
	left = KEYS
	for course, best in tableOf(raw.best) do
		local strokes = number(tableOf(best).strokes, 1, 1000)
		local medal = tableOf(best).medal
		if isKey(course) and strokes and left > 0 then
			left -= 1
			profile.best[course] = {
				strokes = math.floor(strokes),
				medal = if medal == "gold" or medal == "silver" or medal == "bronze" then medal else "",
			}
		end
	end

	left = KEYS
	for name, earned in tableOf(raw.patches) do
		if earned == true and isKey(name) and left > 0 then
			left -= 1
			profile.patches[name] = true
		end
	end

	for _, name in { "stamps", "known" } do
		left = KEYS
		for course, value in tableOf(raw[name]) do
			local bits = number(value, 0, 2 ^ Mastery.HOLES - 1)
			if isKey(course) and bits and left > 0 then
				left -= 1
				(profile :: any)[name][course] = math.floor(bits)
			end
		end
	end

	-- After everything that decides what is owned.
	for _, kind in Catalog.KINDS do
		profile.equipped[kind] = Clean.equipped(profile, kind, tableOf(raw.equipped)[kind])
	end

	profile.missions = Missions.clean(raw.missions)

	keepUnknown(raw, profile :: any)
	keepUnknown(tableOf(raw.stats), profile.stats :: any)
	keepUnknown(tableOf(raw.settings), profile.settings :: any)
	return profile
end

return Clean
