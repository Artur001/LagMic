--!nonstrict
--[[
	What a player hears: where the client's ears are (SoundService:SetListener, the camera by default), how
	much of a sound arrives there, and session.soundLog, the list of everything that became audible.
]]

return function(engine)
	local Assets = engine.include("services/logic/Assets.luau")(engine)
	local session = engine.session
	local Hearing = {}

	-- What SoundService:SetListener chose: { type: EnumItem, target: any }
	function Hearing.listener(peer)
		peer.soundListener = peer.soundListener or { type = engine.Enum.ListenerType.Camera, target = nil }
		return peer.soundListener
	end

	local function earsOf(peer): any
		local target = Hearing.listener(peer).target
		if target then
			return target.Position -- of a CFrame or a part
		end
		local camera = peer.workspace.CurrentCamera
		return if camera then camera.CFrame.Position else nil
	end

	local function sourceOf(sound): any
		local parent = sound.Parent
		if engine.isA(parent, "Attachment") then
			return parent.WorldPosition
		end
		return if engine.isA(parent, "BasePart") then parent.Position else nil
	end

	local function rollOff(mode: string, distance: number, near: number, far: number): number
		if distance >= far then
			return 0
		elseif distance <= near then
			return 1
		end
		local inverse = near / distance
		local linear = (far - distance) / (far - near)
		if mode == "Inverse" then
			return inverse
		elseif mode == "Linear" then
			return linear
		elseif mode == "LinearSquare" then
			return linear * linear
		end
		return math.min(inverse, linear * linear) -- InverseTapered
	end

	-- Returns 0 to 1 and the distance in studs; 1 and nil for sounds without a place in the world.
	local function gainAt(peer, sound): (number, number?)
		local source, ears = sourceOf(sound), earsOf(peer)
		if not source or not ears then
			return 1, nil
		end
		local distance = (source - ears).Magnitude
		return rollOff(sound.RollOffMode.Name, distance, sound.RollOffMinDistance, sound.RollOffMaxDistance),
			distance
	end

	function Hearing.contentOf(sound): string
		local id = sound.SoundId
		return if id ~= "" then id else sound.AudioContent.Uri or ""
	end

	-- A region behind the end of the file is silent, as in Roblox. In a test that mostly means that nobody
	-- said how long the file is, so tell.
	local function isRegionInside(peer, sound): boolean
		local region = sound.PlaybackRegion
		if not sound.PlaybackRegionsEnabled or region.Min == region.Max then
			return true
		end
		local id = Hearing.contentOf(sound)
		local length = Assets.length(id, "Sound")
		if region.Min < length then
			return true
		end
		engine.warn(
			peer,
			`rosim: {sound.Name} is silent, its region starts at {region.Min} s but {id} is {length} s long. `
				.. `session.options.assetLengths tells the length of uploaded files.`
		)
		return false
	end

	-- A sound starts on this peer. looped: a local copy never repeats, whatever the original says.
	function Hearing.record(peer, sound, looped: boolean)
		if peer.isServer or not isRegionInside(peer, sound) then
			return
		end
		local volume, group = sound.Volume, sound.SoundGroup
		while engine.isA(group, "SoundGroup") do
			volume *= group.Volume
			group = group.Parent
		end
		local gain, distance = gainAt(peer, sound)
		table.insert(session.soundLog, {
			time = session.now,
			peer = peer,
			soundName = sound.Name,
			id = Hearing.contentOf(sound),
			volume = if gain > 0 then volume else 0,
			gain = gain,
			distance = distance,
			speed = sound.PlaybackSpeed,
			region = if sound.PlaybackRegionsEnabled then sound.PlaybackRegion else nil,
			looped = looped,
			sound = sound,
		})
	end

	return Hearing
end
