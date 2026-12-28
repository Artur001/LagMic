--!nonstrict
--[[
	AssetService: facts about uploaded sounds, and a SurfaceAppearance made from pictures. The rest is not simulated.
	logic/Assets.luau decides which ids exist and how long sounds are.
	Slow or failing with session.options.assets, see logic/WebCall.luau.
]]

local MAX_IDS = 30
local MAPS = { "ColorMap", "MetalnessMap", "NormalMap", "RoughnessMap", "EmissiveMask" }

return function(engine)
	local Assets = engine.include("services/logic/Assets.luau")(engine)
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)

	engine.methods("AssetService", {
		-- An id that does not exist is in the answer too, with nothing but its AssetId.
		GetAudioMetadataAsync = function(peer, _, ids)
			if #ids > MAX_IDS then
				engine.fail(`AssetService:GetAudioMetadataAsync: at most {MAX_IDS} ids per call, got {#ids}`)
			end
			WebCall.call(peer, "assets", "AssetService:GetAudioMetadataAsync")
			local rows = {}
			for index, id in ids do
				local number = string.match(tostring(id), "%d+$") or tostring(id)
				rows[index] = { AssetId = number }
				if Assets.loads(id, "Sound") then
					rows[index] = {
						AssetId = number,
						Title = `Sound {number}`,
						Artist = "Unknown",
						Duration = Assets.length(id, "Sound"),
						AudioType = engine.Enum.AudioSubType.SoundEffect,
					}
				end
			end
			return rows
		end,

		CreateSurfaceAppearanceAsync = function(peer, _, maps)
			local surface = engine.new(peer, "SurfaceAppearance")
			for name, content in maps do
				if not table.find(MAPS, name) then
					engine.warn(
						peer,
						`AssetService:CreateSurfaceAppearanceAsync does not know the map {name}`
					)
				elseif typeof(content) ~= "Content" then
					engine.fail(`AssetService:CreateSurfaceAppearanceAsync: {name} is not a Content`)
				else
					engine.setInternal(surface, `{name}Content`, content)
				end
			end
			WebCall.call(peer, "assets", "AssetService:CreateSurfaceAppearanceAsync")
			return surface
		end,
	})
end
