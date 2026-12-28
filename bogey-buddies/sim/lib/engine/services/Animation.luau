--!nonstrict
--[[
	Animator, AnimationTrack and emotes. No limbs move: tracks load, play, loop and end on virtual time, so
	scripts that wait for them work. A track lives only on the peer that loaded it, it is not shown to others.

	session.options.assetLengths gives an animation its length (see logic/Assets.luau).
	Log: session.animationLog { time, peer, id, name, character }, one entry per Play.
]]

local MAX_TRACKS = 256
local KEYFRAME_MISSING = "Could not find a keyframe by that name!"

return function(engine)
	local Assets = engine.include("services/logic/Assets.luau")(engine)
	local Playback = engine.include("services/logic/Playback.luau")
	local session = engine.session
	session.animationLog = {}
	local active = {} -- tracks that play or fade out, in the order they started

	local function characterOf(animator)
		local model = animator:FindFirstAncestorWhichIsA("Model")
		return if model then model.Name else nil
	end

	local function deactivate(track)
		local index = table.find(active, track)
		if index then
			table.remove(active, index)
		end
	end

	local function stopTrack(track, fadeTime)
		local raw = engine.raw(track)
		if raw.props.IsPlaying then
			engine.setInternal(track, "IsPlaying", false)
			raw.fadesUntil = session.now + fadeTime
			engine.fire(track, "Stopped")
		end
	end

	-- ------------------------------------------------------------ loading

	-- done: called once the animation is there, or failed to load
	local function loadTrack(peer, animator, animation, done)
		local raw = engine.raw(animator)
		raw.trackCount = (raw.trackCount or 0) + 1
		if raw.trackCount == MAX_TRACKS + 1 then
			engine.warn(
				peer,
				`AnimationTrack limit of {MAX_TRACKS} tracks for one Animator exceeded, new animations will not be played.`
			)
		end
		local id = animation.AnimationId
		local track = engine.new(peer, "AnimationTrack")
		engine.setInternal(track, "Name", animation.Name)
		engine.setInternal(track, "Animation", animation)
		engine.setInternal(track, "Priority", engine.Enum.AnimationPriority.Action)
		engine.setInternal(track, "WeightTarget", 1)
		local trackRaw = engine.raw(track)
		trackRaw.animator = animator
		trackRaw.loops = 0
		Assets.fetch(peer, id, "Animation", function(loaded)
			if loaded then
				engine.setInternal(track, "Length", Assets.length(id, "Animation"))
			else
				engine.warn(peer, `Failed to load animation with sanitized ID {id}: Asset is not available`)
			end
			if done then
				done()
			end
		end)
		return track
	end

	local function tracksOf(animator)
		local found = {}
		for _, track in active do
			if engine.raw(track).animator == animator and track.IsPlaying then
				table.insert(found, track)
			end
		end
		return found
	end

	engine.methods("Animator", {
		LoadAnimation = function(peer, self, animation)
			if not engine.raw(self).inGame then
				engine.fail("Cannot load the AnimationClipProvider Service.")
			end
			return loadTrack(peer, self, animation)
		end,
		GetPlayingAnimationTracks = function(_, self)
			return tracksOf(self)
		end,
		GetTrackByAnimationId = function(_, self, id)
			for _, track in tracksOf(self) do
				if track.Animation.AnimationId == id then
					return track
				end
			end
			return nil
		end,
	})

	-- ------------------------------------------------------------ playing

	engine.methods("AnimationTrack", {
		Play = function(peer, self, _, weight, speed)
			local raw = engine.raw(self)
			raw.position = 0
			raw.loops = 0
			raw.fadesUntil = nil
			engine.setInternal(self, "Speed", speed)
			engine.setInternal(self, "WeightTarget", weight)
			engine.setInternal(self, "WeightCurrent", weight)
			engine.setInternal(self, "IsPlaying", true)
			if not table.find(active, self) then
				table.insert(active, self)
			end
			table.insert(session.animationLog, {
				time = session.now,
				peer = peer,
				id = self.Animation.AnimationId,
				name = self.Name,
				character = characterOf(raw.animator),
			})
			engine.fire(raw.animator, "AnimationPlayed", self)
		end,
		Stop = function(_, self, fadeTime)
			stopTrack(self, fadeTime)
		end,
		AdjustSpeed = function(_, self, speed)
			engine.setInternal(self, "Speed", speed)
		end,
		AdjustWeight = function(_, self, weight)
			engine.setInternal(self, "WeightTarget", weight)
			engine.setInternal(self, "WeightCurrent", weight)
		end,
		GetMarkerReachedSignal = function(peer, _, name)
			return (engine.signal(peer, name)) -- animations here have no markers, so it never fires
		end,
		GetTimeOfKeyframe = function()
			engine.fail(KEYFRAME_MISSING)
		end,
	})

	engine.getters("AnimationTrack", {
		TimePosition = function(_, self)
			return engine.raw(self).position or 0
		end,
	})
	engine.setters("AnimationTrack", {
		TimePosition = function(_, self, value)
			engine.raw(self).position = value
		end,
	})

	local function advance(track, raw, dt)
		local length = raw.props.Length
		if length <= 0 then
			return -- still loading
		end
		local span = Playback.whole(length)
		local looped = raw.props.Looped
		local position, loops, ended = Playback.advance(raw.position or 0, dt, raw.props.Speed, looped, span)
		raw.position = position
		for _ = 1, loops do
			engine.fire(track, "DidLoop")
		end
		if ended then
			stopTrack(track, 0)
		end
	end

	engine.onPhase("PreAnimation", function(peer, dt)
		for _, track in table.clone(active) do
			local raw = engine.raw(track)
			if raw.peer == peer then
				if raw.props.IsPlaying then
					advance(track, raw, dt)
				elseif session.now >= raw.fadesUntil then
					deactivate(track)
					engine.setInternal(track, "WeightCurrent", 0)
					engine.fire(track, "Ended")
				end
			end
		end
	end)

	-- ------------------------------------------------------------ emotes

	local function emotesOf(description)
		local raw = engine.raw(description)
		raw.emotes = raw.emotes or {}
		raw.equippedEmotes = raw.equippedEmotes or {}
		return raw
	end

	local function copyEmotes(emotes)
		local copy = {}
		for name, ids in emotes do
			copy[name] = table.clone(ids)
		end
		return copy
	end

	local function copyList(list)
		local copy = {}
		for index, item in list do
			copy[index] = table.clone(item)
		end
		return copy
	end

	engine.methods("HumanoidDescription", {
		GetEmotes = function(_, self)
			return copyEmotes(emotesOf(self).emotes)
		end,
		SetEmotes = function(_, self, emotes)
			for name, ids in emotes do
				if type(name) ~= "string" or type(ids) ~= "table" or type(ids[1]) ~= "number" then
					engine.fail(
						"HumanoidDescription:SetEmotes needs a table like { Salute = { 3360689775 } }"
					)
				end
			end
			emotesOf(self).emotes = copyEmotes(emotes)
			engine.fire(self, "EmotesChanged", copyEmotes(emotes))
		end,
		AddEmote = function(_, self, name, id)
			local emotes = emotesOf(self).emotes
			emotes[name] = emotes[name] or {}
			table.insert(emotes[name], id)
			engine.fire(self, "EmotesChanged", copyEmotes(emotes))
		end,
		RemoveEmote = function(_, self, name)
			local emotes = emotesOf(self).emotes
			if emotes[name] then
				emotes[name] = nil
				engine.fire(self, "EmotesChanged", copyEmotes(emotes))
			end
		end,
		GetEquippedEmotes = function(_, self)
			return copyList(emotesOf(self).equippedEmotes)
		end,
		SetEquippedEmotes = function(_, self, equipped)
			local list = {}
			for index, item in equipped do
				table.insert(
					list,
					if type(item) == "string" then { Slot = index, Name = item } else table.clone(item)
				)
			end
			emotesOf(self).equippedEmotes = list
			engine.fire(self, "EquippedEmotesChanged", copyList(list))
		end,
	})

	engine.methods("Humanoid", {
		PlayEmoteAsync = function(peer, self, name)
			local description = self:FindFirstChildOfClass("HumanoidDescription")
			local ids = if description then emotesOf(description).emotes[name] else nil
			local animator = self:FindFirstChildOfClass("Animator")
			if not ids or not animator then
				engine.fail(`Humanoid:PlayEmoteAsync: the emote "{name}" is not in the HumanoidDescription`)
			end
			local animation = engine.new(peer, "Animation")
			animation.Name = name
			animation.AnimationId = `rbxassetid://{ids[1]}`
			local thread = engine.running()
			local track = loadTrack(peer, animator, animation, function()
				engine.resume(peer, thread)
			end)
			coroutine.yield()
			track:Play()
			return true
		end,
	})
end
