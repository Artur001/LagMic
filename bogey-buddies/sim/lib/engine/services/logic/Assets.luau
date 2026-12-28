--!nonstrict
--[[
	Which asset ids load, and how long sounds and animations are. One record per session, because every
	client keeps what it has loaded.

	session.options:
		badAssets     list of ids that never load ("rbxassetid://1", "1" or 1)
		slowAssets    list of ids for which the request times out every time
		assetLatency  seconds until an asset is loaded for the first time (default 0.1)
		assetLengths  { ["rbxassetid://123"] = 12.5 }: length in seconds of a sound or animation
]]

-- The files that ship with the Roblox client under rbxasset://sounds/. The lengths are estimates,
-- set session.options.assetLengths when a test depends on one.
local BUILT_IN_SOUNDS = {
	["action_falling.ogg"] = 1.6,
	["action_footsteps_plastic.mp3"] = 0.9,
	["action_get_up.mp3"] = 0.3,
	["action_jump.mp3"] = 0.3,
	["action_jump_land.mp3"] = 0.2,
	["action_swim.mp3"] = 1.5,
	["impact_explosion_03.mp3"] = 2.4,
	["impact_water.mp3"] = 1.2,
	["oof.ogg"] = 0.4,
	["ouch.ogg"] = 0.4,
	["volume_slider.ogg"] = 0.2,
}
local SOUND_FOLDER = "rbxasset://sounds/"
local DEFAULT_LENGTH = { Sound = 2, Animation = 1 }
local DEFAULT_LATENCY = 0.1

return function(engine)
	if engine.session.assets then
		return engine.session.assets
	end
	local options = engine.session.options
	local Assets = {}
	engine.session.assets = Assets

	local cached = {} -- peer -> normalised id -> true

	-- One spelling for all the ways an uploaded asset can be written.
	local function normalised(id: any): string
		local text = tostring(id)
		local number = string.match(text, "^rbxassetid://(%d+)$")
			or string.match(text, "^https?://www%.roblox%.com/asset/%?id=(%d+)$")
			or string.match(text, "^(%d+)$")
		return if number then `rbxassetid://{number}` else text
	end

	local function isListed(list: { any }?, id: string): boolean
		for _, entry in list or {} do
			if normalised(entry) == id then
				return true
			end
		end
		return false
	end

	function Assets.loads(contentId: any, className: string?): boolean
		local id = normalised(contentId)
		if isListed(options.badAssets, id) or isListed(options.slowAssets, id) then
			return false
		elseif string.sub(id, 1, #SOUND_FOLDER) == SOUND_FOLDER then
			return BUILT_IN_SOUNDS[string.sub(id, #SOUND_FOLDER + 1)] ~= nil
		elseif className == "Sound" then
			return string.match(id, "^rbxassetid://%d+$") ~= nil
		end
		-- bogey:// are our own files in a place made by Shot.placeWithArt
		return string.match(id, "^rbx%a+://.") ~= nil or string.match(id, "^bogey://.") ~= nil
	end

	-- className: "Sound" or "Animation"
	function Assets.length(contentId: any, className: string): number
		local id = normalised(contentId)
		for known, seconds in options.assetLengths or {} do
			if normalised(known) == id then
				return seconds
			end
		end
		return BUILT_IN_SOUNDS[string.sub(id, #SOUND_FOLDER + 1)] or DEFAULT_LENGTH[className]
	end

	--[[
		Gets an asset for one peer and then calls done(whether it loaded, the name of its AssetFetchStatus). Takes
		assetLatency seconds the first time and no time (the next frame) when this peer already has it.
	]]
	function Assets.fetch(
		peer: any,
		contentId: string,
		className: string?,
		done: (loaded: boolean, status: string) -> ()
	)
		local id = normalised(contentId)
		cached[peer] = cached[peer] or {}
		local latency = if cached[peer][id] then 0 else options.assetLatency or DEFAULT_LATENCY
		engine.delay(peer, latency, function()
			local loaded = Assets.loads(contentId, className)
			if loaded then
				cached[peer][id] = true
			end
			local refusal = if isListed(options.slowAssets, id) then "TimedOut" else "Failure"
			done(loaded, if loaded then "Success" else refusal)
		end)
	end

	return Assets
end
