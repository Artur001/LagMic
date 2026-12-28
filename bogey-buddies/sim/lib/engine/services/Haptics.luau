--!nonstrict
--[[
	HapticService and HapticEffect. What shakes is recorded in session.hapticLog
	{ time, peer, kind, looped, position } (kind: the effect type, or "Motor" for SetMotor).

	Gamepads have two motors, phones one (Small and Large do the same); a client gets the device of
	options.input ("Touch" or "Gamepad"), or options.haptics = true / false.
]]

local DEFAULT_SECONDS = {
	UIHover = 0.05,
	UIClick = 0.05,
	UINotification = 0.3,
	GameplayExplosion = 0.6,
	GameplayCollision = 0.2,
	Custom = 0.3,
}

return function(engine)
	local session = engine.session
	session.hapticLog = {}
	local playing = {} -- effects that will end, in the order they started

	local function hasMotors(peer)
		if peer.isServer then
			return false
		elseif peer.options.haptics ~= nil then
			return peer.options.haptics
		end
		return peer.options.input == "Gamepad" or peer.options.input == "Touch"
	end

	local function isGamepad(inputType)
		return string.match(inputType.Name, "^Gamepad%d$") ~= nil
	end

	local function record(peer, kind, looped, position)
		if hasMotors(peer) then
			table.insert(session.hapticLog, {
				time = session.now,
				peer = peer,
				kind = kind,
				looped = looped,
				position = position,
			})
		end
	end

	engine.methods("HapticService", {
		IsVibrationSupported = function(peer, _, inputType)
			return hasMotors(peer) and isGamepad(inputType)
		end,
		IsMotorSupported = function(peer, _, inputType, motor)
			local isRumble = motor.Name == "Large" or motor.Name == "Small"
			return hasMotors(peer) and isGamepad(inputType) and isRumble
		end,
		SetMotor = function(peer, self, inputType, motor, strength)
			local raw = engine.raw(self)
			raw.motors = raw.motors or {}
			raw.motors[inputType.Name .. motor.Name] = strength
			if (strength or 0) > 0 then
				record(peer, "Motor", false, nil)
			end
		end,
		GetMotor = function(_, self, inputType, motor)
			return (engine.raw(self).motors or {})[inputType.Name .. motor.Name] or 0
		end,
	})

	local function requireCustom(self)
		if self.Type ~= engine.Enum.HapticEffectType.Custom then
			engine.fail("HapticEffect.Type is not Custom")
		end
	end

	local function durationOf(self)
		local keys = engine.raw(self).waveform
		if self.Type == engine.Enum.HapticEffectType.Custom and keys and #keys > 0 then
			return keys[#keys].Time / 1000
		end
		return DEFAULT_SECONDS[self.Type.Name]
	end

	local function forget(self)
		local index = table.find(playing, self)
		if index then
			table.remove(playing, index)
		end
	end

	engine.methods("HapticEffect", {
		Play = function(peer, self)
			local raw = engine.raw(self)
			record(peer, self.Type.Name, self.Looped, self.Position)
			raw.endsAt = session.now + durationOf(self)
			if not table.find(playing, self) then
				table.insert(playing, self)
			end
		end,
		Stop = function(_, self)
			forget(self)
		end,
		SetWaveformKeys = function(_, self, keys)
			requireCustom(self)
			for index, key in keys do
				if typeof(key) ~= "FloatCurveKey" then
					engine.fail(`HapticEffect:SetWaveformKeys: item {index} is not a FloatCurveKey`)
				end
			end
			engine.raw(self).waveform = table.clone(keys)
		end,
		GetWaveformKeys = function(_, self)
			requireCustom(self)
			return table.clone(engine.raw(self).waveform or {})
		end,
	})

	engine.onFrame(function(peer)
		for _, effect in table.clone(playing) do
			local raw = engine.raw(effect)
			if raw.peer == peer and not effect.Looped and session.now >= raw.endsAt then
				forget(effect)
				engine.fire(effect, "Ended") -- not when a script stops the effect early
			end
		end
	end)
end
