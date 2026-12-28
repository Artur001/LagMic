--!strict
-- Small services: Debris, HttpService, Lighting's clock, Workspace's clock, and links between properties that show the
-- same thing twice.

return function(engine, Instances)
	local RAW = "\0raw"
	local fail = engine.fail
	local session = engine.session
	local datatypes = engine.datatypes

	-- ------------------------------------------------------------ Workspace

	local function serverTime(peer)
		return engine.unixTime(peer)
	end

	engine.methods("Workspace", {
		GetServerTimeNow = serverTime,
		GetRealPhysicsFPS = function(peer)
			return peer.frameRate
		end,
		GetPhysicsThrottling = function()
			return 100
		end,
		GetNumAwakeParts = function()
			return 0
		end,
		PGSIsEnabled = function()
			return true
		end,
	})
	engine.getters("Workspace", {
		DistributedGameTime = function()
			return session.now
		end,
	})

	-- ------------------------------------------------------------ Debris

	local MAX_DEBRIS = 1000

	engine.methods("Debris", {
		AddItem = function(peer, _, item, lifetime)
			local raw = item[RAW]
			peer.debris = peer.debris or {}
			table.insert(peer.debris, raw)
			if #peer.debris > MAX_DEBRIS then
				Instances.destroy(table.remove(peer.debris, 1))
			end
			engine.delay(peer, lifetime, function()
				local index = table.find(peer.debris, raw)
				if index then
					table.remove(peer.debris, index)
					Instances.destroy(raw)
				end
			end)
		end,
	})

	-- ------------------------------------------------------------ HttpService

	-- Roblox writes unsupported values as null, which is hardly ever what was meant.
	local function forJson(peer, value, open)
		local kind = typeof(value)
		if kind == "table" then
			if open[value] then
				fail("tables cannot be cyclic")
			end
			open[value] = true
			local out = {}
			if #value > 0 then
				for index, item in ipairs(value) do
					out[index] = forJson(peer, item, open)
				end
			else
				for key, item in value do
					if type(key) ~= "string" and type(key) ~= "number" then
						fail("Can't convert to JSON")
					end
					out[tostring(key)] = forJson(peer, item, open)
				end
			end
			open[value] = nil
			return out
		elseif kind == "string" or kind == "number" or kind == "boolean" or kind == "nil" then
			return value
		elseif kind == "buffer" then
			return { t = "buffer", base64 = engine.encoding.toBase64(value) }
		elseif kind == "function" or kind == "thread" then
			fail("Can't convert to JSON")
		end
		engine.warn(peer, `HttpService:JSONEncode turned a {kind} into null`)
		return nil
	end

	local function fromJson(value)
		if type(value) ~= "table" then
			return value
		elseif value.t == "buffer" and type(value.base64) == "string" then
			return engine.encoding.fromBase64(value.base64)
		end
		for key, item in value do
			value[key] = fromJson(item)
		end
		return value
	end

	local function noNetwork(peer)
		if not peer.isServer then
			fail("Http requests can only be executed by game server")
		end
		fail("Http requests are not enabled. Enable via game settings")
	end

	engine.methods("HttpService", {
		JSONEncode = function(peer, _, value)
			return host.jsonEncode(forJson(peer, value, {}))
		end,
		JSONDecode = function(_, _, text)
			local ok, value = pcall(host.jsonDecode, text)
			if not ok then
				fail("Can't parse JSON")
			end
			return fromJson(value)
		end,
		GenerateGUID = function(_, _, wrap)
			local digits = string.gsub("xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx", "[xy]", function(kind)
				local digit = math.floor(engine.random() * 16)
				return string.format("%x", if kind == "x" then digit else digit % 4 + 8)
			end)
			return if wrap then `\{{digits}}` else digits
		end,
		UrlEncode = function(_, _, text)
			return (
				string.gsub(text, "[^%w%-_~]", function(character)
					return string.format("%%%02X", string.byte(character))
				end)
			)
		end,
		GetAsync = noNetwork,
		PostAsync = noNetwork,
		RequestAsync = noNetwork,
	})

	-- ------------------------------------------------------------ Lighting: ClockTime and TimeOfDay

	local function minutesOf(text)
		local hours, minutes, seconds = string.match(text, "^(%d+):?(%d*):?(%d*)$")
		return (tonumber(hours) or 0) * 60 + (tonumber(minutes) or 0) + (tonumber(seconds) or 0) / 60
	end

	local function setMinutes(raw, minutes)
		local seconds = math.round(minutes * 60) % 86400
		local text = string.format("%02d:%02d:%02d", seconds // 3600, seconds // 60 % 60, seconds % 60)
		Instances.store(raw, raw.class.members.TimeOfDay, text)
		raw.minutes = minutes % 1440
		Instances.touch(raw, "ClockTime")
	end

	local function currentMinutes(raw)
		return raw.minutes or minutesOf(raw.props.TimeOfDay)
	end

	-- Direction towards the sun, as a unit vector: up at noon, tilted by the latitude.
	local function sunDirection(raw)
		local angle = (currentMinutes(raw) / 1440 - 0.25) * 2 * math.pi
		local tilt = math.rad(raw.props.GeographicLatitude - 23.5)
		return vector.create(
			math.cos(angle),
			math.sin(angle) * math.cos(tilt),
			math.sin(angle) * math.sin(tilt)
		)
	end

	engine.writers("Lighting", {
		ClockTime = function(raw, hours)
			setMinutes(raw, hours * 60)
		end,
		TimeOfDay = function(raw, text)
			setMinutes(raw, minutesOf(text))
		end,
	})
	engine.derived("Lighting", {
		ClockTime = function(raw)
			return currentMinutes(raw) / 60
		end,
	})
	engine.methods("Lighting", {
		GetMinutesAfterMidnight = function(_, self)
			return currentMinutes(self[RAW])
		end,
		SetMinutesAfterMidnight = function(_, self, minutes)
			setMinutes(self[RAW], minutes)
		end,
		GetSunDirection = function(_, self)
			return sunDirection(self[RAW])
		end,
		GetMoonDirection = function(_, self)
			return -sunDirection(self[RAW])
		end,
		GetMoonPhase = function()
			return 0.75
		end,
	})
	engine.onChanged("Lighting", function(_, self, name)
		engine.fire(self, "LightingChanged", name == "GlobalShadows")
	end)

	-- ------------------------------------------------------------ two names for one value

	-- Text objects: Font is the enum view of FontFace.
	for _, className in { "TextLabel", "TextButton", "TextBox" } do
		engine.derived(className, {
			Font = function(raw)
				return datatypes.fontToEnum(raw.props.FontFace)
			end,
		})
		engine.writers(className, {
			Font = function(raw, item)
				if item == engine.Enum.Font.Unknown then
					fail("Font cannot be set to Unknown")
				end
				Instances.write(raw, "FontFace", datatypes.Font.fromEnum(item))
			end,
		})
		engine.setters(className, {
			FontFace = function(_, self)
				Instances.touch(self[RAW], "Font")
			end,
		})
	end

	engine.getters("Player", {
		Team = function(peer, self)
			local color = self.TeamColor
			for _, team in peer.services.Teams.children do
				if team.className == "Team" and team.props.TeamColor == color and not self.Neutral then
					return team.instance
				end
			end
			return nil
		end,
	})
	engine.writers("Player", {
		Team = function(raw, team)
			engine.setInternal(raw.instance, "Neutral", team == nil)
			if team then
				engine.setInternal(raw.instance, "TeamColor", team.TeamColor)
			end
		end,
	})
end
