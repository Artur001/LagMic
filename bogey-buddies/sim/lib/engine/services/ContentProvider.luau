--!nonstrict
--[[
	ContentProvider. PreloadAsync waits for every asset, never raises an error for a missing one and tells
	the callback how each went, as in Roblox. logic/Assets.luau decides what loads.
]]

-- Properties that point at an asset, by class. Classes that PreloadAsync ignores are left out on purpose.
local CONTENT_PROPERTIES = {
	{ "Sound", { "SoundId" } },
	{ "Animation", { "AnimationId" } },
	{ "ImageLabel", { "Image" } },
	{ "ImageButton", { "Image", "HoverImage", "PressedImage" } },
	{ "Decal", { "Texture" } },
	{ "MeshPart", { "MeshId", "TextureID" } },
	{ "FileMesh", { "MeshId", "TextureId" } },
	{ "ParticleEmitter", { "Texture" } },
	{ "Beam", { "Texture" } },
	{ "Trail", { "Texture" } },
	{ "Sky", { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" } },
	{ "VideoFrame", { "Video" } },
}
local PARALLEL = 10 -- how many assets load at the same time

return function(engine)
	local Assets = engine.include("services/logic/Assets.luau")(engine)
	local fetches = {} -- peer -> content id -> { status, signal, fire }
	local waiting = {} -- peer -> number of assets on their way

	local function fetchOf(peer, contentId)
		fetches[peer] = fetches[peer] or {}
		local fetch = fetches[peer][contentId]
		if not fetch then
			local signal, fire = engine.signal(peer, "AssetFetchStatusChanged")
			fetch = { status = engine.Enum.AssetFetchStatus.None, signal = signal, fire = fire }
			fetches[peer][contentId] = fetch
		end
		return fetch
	end

	local function setStatus(peer, contentId, name)
		local fetch = fetchOf(peer, contentId)
		fetch.status = engine.Enum.AssetFetchStatus[name]
		fetch.fire(fetch.status)
	end

	-- What has to be loaded for an instance: { content id, class that uses it }.
	local function contentOf(instance, found)
		for _, entry in CONTENT_PROPERTIES do
			if engine.isA(instance, entry[1]) then
				for _, property in entry[2] do
					local contentId = instance[property]
					if contentId ~= "" then
						table.insert(found, { contentId, entry[1] })
					end
				end
			end
		end
	end

	local function wanted(list)
		local found = {}
		for index, item in list do
			if type(item) == "string" then
				table.insert(found, { item })
			elseif typeof(item) == "Instance" then
				contentOf(item, found)
				for _, descendant in item:GetDescendants() do
					contentOf(descendant, found)
				end
			else
				engine.fail(
					`ContentProvider:PreloadAsync: item {index} is a {typeof(item)}, not an Instance or a string`
				)
			end
		end
		return found
	end

	engine.getters("ContentProvider", {
		RequestQueueSize = function(peer)
			return waiting[peer] or 0
		end,
	})

	engine.methods("ContentProvider", {
		PreloadAsync = function(peer, self, list, callback)
			local assets = wanted(list)
			if #assets == 0 then
				return
			end
			waiting[peer] = (waiting[peer] or 0) + #assets
			for _, asset in assets do
				setStatus(peer, asset[1], "Loading")
			end

			local thread, started, finished = engine.running(), 0, 0
			local function fetchNext()
				started += 1
				local asset = assets[started]
				if not asset then
					return
				end
				local contentId = asset[1]
				Assets.fetch(peer, contentId, asset[2], function(loaded)
					waiting[peer] -= 1
					setStatus(peer, contentId, if loaded then "Success" else "Failure")
					if not loaded then
						engine.warn(peer, `Failed to load {contentId}: Asset is not available`)
						engine.fire(self, "AssetFetchFailed", contentId)
					end
					if callback then
						engine.spawn(peer, callback, contentId, fetchOf(peer, contentId).status)
					end
					finished += 1
					if finished == #assets then
						engine.resume(peer, thread)
					else
						fetchNext()
					end
				end)
			end
			for _ = 1, PARALLEL do
				fetchNext()
			end
			coroutine.yield()
		end,
		GetAssetFetchStatus = function(peer, _, contentId)
			return fetchOf(peer, contentId).status
		end,
		GetAssetFetchStatusChangedSignal = function(peer, _, contentId)
			return fetchOf(peer, contentId).signal
		end,
	})
end
