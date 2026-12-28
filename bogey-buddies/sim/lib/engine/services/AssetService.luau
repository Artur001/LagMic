--!nonstrict
--[[
	AssetService: facts about uploaded sounds, a SurfaceAppearance made from pictures, and the vertex colours of a mesh. The
	rest is not simulated. logic/Assets.luau decides which ids exist and how long sounds are.
	Slow or failing with session.options.assets, see logic/WebCall.luau.
	session.options.meshColors: { [mesh id] = { Color3, ... } }; meshes that are not listed are white. `false`: scripts may not
	look into meshes, as in an experience without "Allow Mesh / Image APIs".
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

		CreateEditableMeshAsync = function(peer, _, content)
			if typeof(content) ~= "Content" then
				engine.fail("AssetService:CreateEditableMeshAsync needs a Content")
			end
			WebCall.call(peer, "assets", "AssetService:CreateEditableMeshAsync")
			if not Assets.loads(content.Uri) then
				engine.fail(`AssetService:CreateEditableMeshAsync: {content.Uri} is not available`)
			end
			local colors = engine.session.options.meshColors
			if colors == false then
				engine.fail("AssetService:CreateEditableMeshAsync: Mesh / Image APIs are not allowed here")
			end
			local mesh = engine.new(peer, "EditableMesh")
			colors = colors or {}
			engine.raw(mesh).meshColors = colors[content.Uri] or { engine.datatypes.Color3.new(1, 1, 1) }
			return mesh
		end,
	})

	engine.methods("EditableMesh", {
		GetColors = function(_, self)
			local ids = {}
			for id in engine.raw(self).meshColors do
				table.insert(ids, id)
			end
			return ids
		end,
		GetColor = function(_, self, id)
			return engine.raw(self).meshColors[id]
		end,
		Destroy = function(_, self)
			engine.raw(self).meshColors = {}
		end,
	})
end
