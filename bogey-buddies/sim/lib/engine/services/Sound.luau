--!nonstrict
--[[
	Sound and SoundGroup. Playback runs on virtual time: loading, TimePosition, loops and Ended behave like
	in the game, only the air stays silent. What a player would hear is recorded in session.soundLog, one
	entry for each start of a sound on a client (logic/Hearing.luau):

		{ time, peer, soundName, id, region, volume, gain, distance, speed, looped, sound }

		region    Sound.PlaybackRegion when regions are enabled: which part of a packed file
		volume    Sound.Volume times the volume of its SoundGroups, 0 when out of reach
		gain      how much of it is left at the listener's distance, 1 = all
		distance  studs to the listener, nil for sounds that are not in the world

	Options: badAssets, assetLatency, assetLengths, see logic/Assets.luau.
]]

-- A start on the server reaches a client twice, as a changed property and as a call. Within this time
-- both count as one.
local SAME_START_SECONDS = 1

return function(engine)
	local Assets = engine.include("services/logic/Assets.luau")(engine)
	local Hearing = engine.include("services/logic/Hearing.luau")(engine)
	local Playback = engine.include("services/logic/Playback.luau")
	local OnClients = engine.include("services/logic/OnClients.luau")(engine)
	local session = engine.session
	session.soundLog = {}

	local playing = {} -- peer -> sounds with Playing = true, in the order they started

	engine.onCreate("Sound", function(_, self)
		engine.raw(self).playback = {
			position = 0,
			start = 0, -- the last TimePosition a script asked for, Play() begins there
			loops = 0,
			heard = false, -- whether this start is in the log already
			isCalled = false, -- Playing changes because of Play() or Resume(), not by itself
			startedByProperty = -math.huge, -- when Playing last became true by itself
		}
	end)

	-- Moves the position. The stored property follows silently: scripts are not told about the passing of time.
	local function seek(raw, position)
		raw.playback.position = position
		raw.props.TimePosition = position
	end

	local function isAudible(raw)
		return raw.inGame and raw.props.IsLoaded and raw.props.Playing
	end

	local function noteStart(raw)
		if isAudible(raw) and not raw.playback.heard then
			raw.playback.heard = true
			Hearing.record(raw.peer, raw.instance, raw.props.Looped)
		end
	end

	-- ------------------------------------------------------------ loading

	local function load(raw)
		local id = Hearing.contentOf(raw.instance)
		if raw.playback.loadedId == id then
			return
		end
		raw.playback.loadedId = id
		engine.setInternal(raw.instance, "IsLoaded", false)
		engine.setInternal(raw.instance, "TimeLength", 0)
		if id == "" then
			return
		end
		Assets.fetch(raw.peer, id, "Sound", function(loaded)
			if raw.playback.loadedId ~= id then
				return -- SoundId changed in the meantime
			elseif not loaded then
				engine.warn(raw.peer, `Failed to load sound {id}: Unable to download sound data`)
				return
			end
			engine.setInternal(raw.instance, "TimeLength", Assets.length(id, "Sound"))
			engine.setInternal(raw.instance, "IsLoaded", true)
			engine.fire(raw.instance, "Loaded", id)
			noteStart(raw)
		end)
	end

	local function loadInGame(_, self)
		local raw = engine.raw(self)
		if raw.inGame then
			load(raw)
			noteStart(raw)
		end
	end
	engine.onEnterGame("Sound", loadInGame)

	engine.onLeaveGame("Sound", function(peer, self)
		local raw = engine.raw(self)
		raw.playback.heard = false
		if raw.props.PlayOnRemove and raw.props.IsLoaded then
			Hearing.record(peer, self, false)
		end
	end)

	-- ------------------------------------------------------------ playing

	local function listOf(peer)
		playing[peer] = playing[peer] or {}
		return playing[peer]
	end

	local function forget(raw)
		local list = listOf(raw.peer)
		local index = table.find(list, raw)
		if index then
			table.remove(list, index)
		end
	end

	local function setPlaying(raw, value)
		raw.playback.isCalled = true
		engine.setInternal(raw.instance, "Playing", value)
		raw.playback.isCalled = false
	end

	local actions = {}

	function actions.Play(peer, self)
		local raw = engine.raw(self)
		if not raw.inGame then
			engine.warn(peer, `rosim: the sound {self.Name} is not in the game, nobody hears it play`)
		end
		local first = if raw.props.PlaybackRegionsEnabled then raw.props.PlaybackRegion.Min else 0
		seek(raw, math.max(raw.playback.start, first))
		raw.playback.loops = 0
		raw.playback.heard = false
		load(raw)
		setPlaying(raw, true)
		noteStart(raw)
		engine.fire(self, "Played", Hearing.contentOf(self))
	end

	function actions.Resume(_, self)
		setPlaying(engine.raw(self), true)
		engine.fire(self, "Resumed", Hearing.contentOf(self))
	end

	function actions.Pause(_, self)
		if self.Playing then
			setPlaying(engine.raw(self), false)
			engine.fire(self, "Paused", Hearing.contentOf(self))
		end
	end

	function actions.Stop(_, self)
		local raw = engine.raw(self)
		local wasActive = raw.props.Playing or raw.playback.position > 0
		setPlaying(raw, false)
		seek(raw, 0)
		raw.playback.loops = 0
		if wasActive then
			engine.fire(self, "Stopped", Hearing.contentOf(self))
		end
	end

	local function repeatOnClients(self, name)
		local start = engine.raw(self).playback.start
		OnClients.all(self, function(client, copy)
			local raw = engine.raw(copy)
			raw.playback.start = start
			if name == "Play" and session.now - raw.playback.startedByProperty < SAME_START_SECONDS then
				raw.playback.startedByProperty = -math.huge
				seek(raw, start)
				engine.fire(copy, "Played", Hearing.contentOf(copy))
			else
				actions[name](client, copy)
			end
		end)
	end

	local methods = {}
	for name, action in actions do
		methods[name] = function(peer, self)
			action(peer, self)
			if peer.isServer then
				repeatOnClients(self, name)
			end
		end
	end
	engine.methods("Sound", methods)

	engine.setters("Sound", {
		SoundId = loadInGame,
		AudioContent = loadInGame,
		-- Also runs when a change made by the server arrives on a client.
		Playing = function(peer, self, value)
			local raw = engine.raw(self)
			forget(raw)
			raw.playback.heard = false
			if value then
				table.insert(listOf(peer), raw)
				if not raw.playback.isCalled then
					raw.playback.startedByProperty = session.now
				end
				noteStart(raw)
			end
		end,
		TimePosition = function(_, self, value)
			local playback = engine.raw(self).playback
			playback.position = value
			playback.start = value
		end,
	})

	engine.getters("Sound", {
		IsPlaying = function(_, self)
			return engine.raw(self).props.Playing
		end,
		IsPaused = function(_, self)
			return not engine.raw(self).props.Playing
		end,
		TimePosition = function(_, self)
			return engine.raw(self).playback.position
		end,
	})

	local function spanOf(props)
		if not props.PlaybackRegionsEnabled then
			return Playback.whole(props.TimeLength)
		end
		local play, loop = props.PlaybackRegion, props.LoopRegion
		return Playback.regions(props.TimeLength, play.Min, play.Max, loop.Min, loop.Max)
	end

	local function advance(raw, dt)
		local self, playback, props = raw.instance, raw.playback, raw.props
		local position, loops, ended =
			Playback.advance(playback.position, dt, props.PlaybackSpeed, props.Looped, spanOf(props))
		seek(raw, position)
		for _ = 1, loops do
			playback.loops += 1
			engine.fire(self, "DidLoop", Hearing.contentOf(self), playback.loops)
		end
		if ended then
			setPlaying(raw, false)
			seek(raw, 0)
			engine.fire(self, "Ended", Hearing.contentOf(self))
		end
	end

	engine.onFrame(function(peer, dt)
		for _, raw in table.clone(listOf(peer)) do
			if raw.destroyed then
				forget(raw)
			elseif isAudible(raw) then
				advance(raw, dt)
			end
		end
	end)
end
