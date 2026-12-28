--!strict
--[[
	TweenService. Tweens advance right before PreRender on clients and at Heartbeat on the server, like in the engine.
	A tween that starts on a property takes it over from the one that was playing there.
]]

return function(engine, Instances)
	local RAW = "\0raw"
	local fail = engine.fail
	local datatypes = engine.datatypes
	local PlaybackState = engine.Enum.PlaybackState

	-- ------------------------------------------------------------ easing

	local BACK = 1.70158
	local ELASTIC_PERIOD = 0.3

	local function bounceOut(t)
		if t < 1 / 2.75 then
			return 7.5625 * t * t
		elseif t < 2 / 2.75 then
			t -= 1.5 / 2.75
			return 7.5625 * t * t + 0.75
		elseif t < 2.5 / 2.75 then
			t -= 2.25 / 2.75
			return 7.5625 * t * t + 0.9375
		end
		t -= 2.625 / 2.75
		return 7.5625 * t * t + 0.984375
	end

	-- The In direction of every style; the others are made from it.
	local EASE_IN = {
		Linear = function(t)
			return t
		end,
		Sine = function(t)
			return 1 - math.cos(t * math.pi / 2)
		end,
		Quad = function(t)
			return t * t
		end,
		Cubic = function(t)
			return t * t * t
		end,
		Quart = function(t)
			return t * t * t * t
		end,
		Quint = function(t)
			return t * t * t * t * t
		end,
		Exponential = function(t)
			return if t <= 0 then 0 else 2 ^ (10 * (t - 1))
		end,
		Circular = function(t)
			return 1 - math.sqrt(1 - t * t)
		end,
		Back = function(t)
			return t * t * ((BACK + 1) * t - BACK)
		end,
		Elastic = function(t)
			if t <= 0 or t >= 1 then
				return t
			end
			return -(2 ^ (10 * (t - 1)))
				* math.sin((t - 1 - ELASTIC_PERIOD / 4) * 2 * math.pi / ELASTIC_PERIOD)
		end,
		Bounce = function(t)
			return 1 - bounceOut(1 - t)
		end,
	}

	local function ease(t, style, direction)
		local easeIn = EASE_IN[style.Name]
		if not easeIn then
			fail(`EasingStyle {style.Name} is not supported here`)
		end
		local name = direction.Name
		if name == "In" then
			return easeIn(t)
		elseif name == "Out" then
			return 1 - easeIn(1 - t)
		elseif t < 0.5 then
			return easeIn(t * 2) / 2
		end
		return 1 - easeIn(2 - t * 2) / 2
	end

	-- ------------------------------------------------------------ interpolation

	local function lerp(a, b, t)
		return a + (b - a) * t
	end

	local function byMethod(a, b, t)
		return a:Lerp(b, t)
	end

	local function atTheEnd(a, b, t)
		return if t >= 1 then b else a
	end

	local INTERPOLATE = {
		number = lerp,
		Vector3 = lerp,
		Vector2 = lerp,
		CFrame = byMethod,
		Color3 = byMethod,
		UDim2 = byMethod,
		UDim = function(a, b, t)
			return datatypes.UDim.new(lerp(a.Scale, b.Scale, t), lerp(a.Offset, b.Offset, t))
		end,
		Rect = function(a, b, t)
			return datatypes.Rect.new(lerp(a.Min, b.Min, t), lerp(a.Max, b.Max, t))
		end,
		Vector2int16 = function(a, b, t)
			return datatypes.Vector2int16.new(lerp(a.X, b.X, t), lerp(a.Y, b.Y, t))
		end,
		boolean = atTheEnd,
		EnumItem = atTheEnd,
	}

	-- ------------------------------------------------------------ playing
	-- peer.tweens: tween raws that are playing or waiting for their delay, in the order they were started.
	-- A tween raw has: target (raw), goals = { { name, member, value, interpolate } }, starts, elapsed.

	engine.onPeer(function(peer)
		peer.tweens = {}
		peer.tweenOwners = {} -- target raw -> property -> tween raw
	end)

	local function setState(tween, state)
		engine.setInternal(tween.instance, "PlaybackState", state)
	end

	local function release(tween)
		local peer = tween.peer
		local index = table.find(peer.tweens, tween)
		if index then
			table.remove(peer.tweens, index)
		end
		local owners = peer.tweenOwners[tween.target]
		if owners then
			for _, goal in tween.goals do
				if owners[goal.name] == tween then
					owners[goal.name] = nil
				end
			end
			if next(owners) == nil then
				peer.tweenOwners[tween.target] = nil
			end
		end
	end

	local function finish(tween, state)
		release(tween)
		tween.elapsed = 0
		tween.starts = nil
		setState(tween, state)
		engine.fire(tween.instance, "Completed", state)
	end

	-- The delay is over: takes the properties over and remembers where they start.
	local function begin(tween)
		local target = tween.target
		local owners = target.peer.tweenOwners[target]
		if not owners then
			owners = {}
			target.peer.tweenOwners[target] = owners
		end
		local starts = {}
		for index, goal in tween.goals do
			local other = owners[goal.name]
			if other and other ~= tween then
				finish(other, PlaybackState.Cancelled)
				target.peer.tweenOwners[target] = owners
			end
			owners[goal.name] = tween
			starts[index] = target.instance[goal.name]
		end
		tween.starts = starts
		setState(tween, PlaybackState.Playing)
	end

	local function apply(tween, alpha)
		local target = tween.target
		for index, goal in tween.goals do
			local value = goal.interpolate(tween.starts[index], goal.value, alpha)
			Instances.write(target, goal.name, (goal.member.convert(value)))
		end
	end

	local function advance(tween, dt)
		local info = tween.props.TweenInfo
		tween.elapsed += dt
		local time = tween.elapsed - info.DelayTime
		if time < 0 then
			return
		elseif not tween.starts then
			begin(tween)
		end
		local legs = if info.Reverses then 2 else 1
		local cycle = info.Time * legs
		local cycles = if cycle > 0 then time / cycle else math.huge
		if info.RepeatCount >= 0 and cycles >= info.RepeatCount + 1 then
			apply(tween, if info.Reverses then 0 else 1)
			finish(tween, PlaybackState.Completed)
			return
		end
		local t = if cycle > 0 then (time % cycle) / info.Time else 1
		if t > 1 then
			t = 2 - t -- on the way back
		end
		apply(tween, ease(t, info.EasingStyle, info.EasingDirection))
	end

	local function advanceAll(peer, dt)
		if peer.tweens[1] then
			for _, tween in table.clone(peer.tweens) do
				local state = tween.props.PlaybackState
				if state == PlaybackState.Playing or state == PlaybackState.Delayed then
					advance(tween, dt)
				end
			end
		end
	end
	engine.onPhase("PreRender", advanceAll)
	engine.onPhase("Heartbeat", function(peer, dt)
		if peer.isServer then
			advanceAll(peer, dt)
		end
	end)

	-- ------------------------------------------------------------ the API

	local function goalFor(target, name, value)
		local member = if type(name) == "string" then target.class.members[name] else nil
		if not member or member.kind ~= "property" then
			fail(`TweenService:Create no property named '{tostring(name)}' for object '{target.name}'`)
		end
		local current = target.instance[name]
		local interpolate = INTERPOLATE[typeof(current)]
		if not interpolate then
			fail(
				`TweenService:Create property named '{name}' on object '{target.name}' is not a data type that can be tweened`
			)
		elseif member.readOnly or member.writeCapability then
			fail(`TweenService:Create property named '{name}' on object '{target.name}' cannot be written`)
		end
		local converted, ok = member.convert(value)
		if not ok or typeof(converted) ~= typeof(current) then
			fail(
				`TweenService:Create property named '{name}' cannot be tweened due to type mismatch (property is a '{typeof(
					current
				)}', but given type is '{typeof(value)}')`
			)
		end
		return { name = name, member = member, value = converted, interpolate = interpolate }
	end

	engine.methods("TweenService", {
		Create = function(peer, _, instance, info, properties)
			local target = instance[RAW]
			local tween = Instances.create(peer, "Tween")
			tween.target = target
			tween.goals = {}
			tween.elapsed = 0
			for name, value in properties do
				table.insert(tween.goals, goalFor(target, name, value))
			end
			-- the order of a dictionary is not defined; keep runs repeatable
			table.sort(tween.goals, function(a, b)
				return a.name < b.name
			end)
			engine.setInternal(tween.instance, "Instance", instance)
			engine.setInternal(tween.instance, "TweenInfo", info)
			return tween.instance
		end,
		GetValue = function(_, _, alpha, style, direction)
			return ease(math.clamp(alpha, 0, 1), style, direction)
		end,
		SmoothDamp = function(_, _, current, target, velocity, smoothTime, maxSpeed, dt)
			smoothTime = math.max(smoothTime, 1e-4)
			dt = dt or 1 / 60
			local omega = 2 / smoothTime
			local x = omega * dt
			local decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
			if typeof(current) == "CFrame" then
				fail("TweenService:SmoothDamp with CFrames is not implemented in rosim")
			end
			local change = current - target
			local length = if type(change) == "number" then math.abs(change) else change.Magnitude
			local limit = (maxSpeed or math.huge) * smoothTime
			if length > limit then
				change = change * (limit / length)
			end
			local goal = current - change
			local step = (velocity + change * omega) * dt
			return goal + (change + step) * decay, (velocity - step * omega) * decay
		end,
	})

	engine.methods("TweenBase", {
		Play = function(peer, self)
			local tween = self[RAW]
			local state = tween.props.PlaybackState
			if state == PlaybackState.Playing or state == PlaybackState.Delayed then
				return
			end
			table.insert(peer.tweens, tween)
			local waiting = tween.elapsed < tween.props.TweenInfo.DelayTime
			if waiting then
				setState(tween, PlaybackState.Delayed)
			elseif state == PlaybackState.Paused then
				setState(tween, PlaybackState.Playing)
			else
				begin(tween)
			end
		end,
		Pause = function(_, self)
			local tween = self[RAW]
			if tween.props.PlaybackState == PlaybackState.Playing then
				release(tween)
				setState(tween, PlaybackState.Paused)
			end
		end,
		Cancel = function(_, self)
			local tween = self[RAW]
			local state = tween.props.PlaybackState
			if
				state == PlaybackState.Playing
				or state == PlaybackState.Delayed
				or state == PlaybackState.Paused
			then
				finish(tween, PlaybackState.Cancelled)
			end
		end,
	})
	engine.onDestroy("TweenBase", function(_, self)
		release(self[RAW])
	end)
end
