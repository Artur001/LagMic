--!nonstrict
--[[
	AnalyticsService: every event is recorded in session.analytics
	{ time, kind, player, userId, customFields, ...the arguments by name }.
	Too many events per minute, invalid values and unknown custom fields give a warning.
]]

local FIELD_LIMIT = { funnelName = 10, currencyType = 10 }
local STEP_LIMIT = 100

return function(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)
	local session = engine.session
	session.analytics = {}

	local seen = {} -- field -> { count, values }, to notice more kinds than Roblox shows
	local windowStart, windowCount = 0, 0

	local function warnOnce(peer, field, value)
		seen[field] = seen[field] or { count = 0, values = {} }
		local known = seen[field]
		if known.values[value] then
			return
		end
		known.values[value] = true
		known.count += 1
		if known.count > FIELD_LIMIT[field] then
			engine.warn(
				peer,
				`AnalyticsService: "{value}" is more than the {FIELD_LIMIT[field]} different values of {field}`
			)
		end
	end

	local function checkRate(peer)
		if session.now - windowStart >= 60 then
			windowStart, windowCount = session.now, 0
		end
		windowCount += 1
		local limit = 120 + 20 * #session.clients
		if windowCount == limit + 1 then
			engine.warn(peer, `AnalyticsService: more than {limit} events in a minute, events are dropped`)
		end
		return windowCount <= limit
	end

	local function checkedCustomFields(peer, customFields)
		local known = engine.Enum.AnalyticsCustomFieldKeys
		local fields = {}
		for key, value in customFields or {} do
			local valid = key == known.CustomField01.Name
				or key == known.CustomField02.Name
				or key == known.CustomField03.Name
			if not valid then
				engine.warn(peer, `AnalyticsService: the custom field {tostring(key)} is ignored`)
			elseif type(value) ~= "string" then
				engine.warn(peer, `AnalyticsService: the custom field {key} must be a string`)
			else
				fields[key] = value
			end
		end
		return fields
	end

	local function record(peer, kind, player, customFields, fields)
		local api = `AnalyticsService:Log{kind}Event`
		Guards.server(peer, api)
		Guards.player(player, api)
		if
			(fields.step and (fields.step < 1 or fields.step > STEP_LIMIT))
			or (fields.amount and fields.amount < 0)
		then
			engine.warn(
				peer,
				`{api}: {if fields.step then "step must be 1 to 100" else "amount must be positive"}`
			)
			return
		end
		for field in FIELD_LIMIT do
			if fields[field] then
				warnOnce(peer, field, fields[field])
			end
		end
		if not checkRate(peer) then
			return
		end
		fields.time = session.now
		fields.kind = kind
		fields.player = player
		fields.userId = player.UserId
		fields.customFields = checkedCustomFields(peer, customFields)
		table.insert(session.analytics, fields)
	end

	local function progression(peer, player, path, status, level, levelName, customFields)
		record(peer, "Progression", player, customFields, {
			path = path,
			status = status,
			level = level,
			levelName = levelName,
		})
	end

	local function progressionWith(statusName)
		return function(peer, _, player, path, level, levelName, customFields)
			local status = engine.Enum.AnalyticsProgressionType[statusName]
			progression(peer, player, path, status, level, levelName, customFields)
		end
	end

	engine.methods("AnalyticsService", {
		LogCustomEvent = function(peer, _, player, eventName, value, customFields)
			record(peer, "Custom", player, customFields, { eventName = eventName, value = value })
		end,
		LogEconomyEvent = function(
			peer,
			_,
			player,
			flowType,
			currencyType,
			amount,
			endingBalance,
			transactionType,
			itemSku,
			customFields
		)
			record(peer, "Economy", player, customFields, {
				flowType = flowType,
				currencyType = currencyType,
				amount = amount,
				endingBalance = endingBalance,
				transactionType = transactionType,
				itemSku = itemSku,
			})
		end,
		LogFunnelStepEvent = function(
			peer,
			_,
			player,
			funnelName,
			funnelSessionId,
			step,
			stepName,
			customFields
		)
			record(peer, "FunnelStep", player, customFields, {
				funnelName = funnelName,
				funnelSessionId = funnelSessionId,
				step = step,
				stepName = stepName,
			})
		end,
		LogOnboardingFunnelStepEvent = function(peer, _, player, step, stepName, customFields)
			record(peer, "OnboardingFunnelStep", player, customFields, { step = step, stepName = stepName })
		end,
		LogJourneyEvent = function(peer, _, player, journeyName, nodeName, journeySessionId, customFields)
			record(peer, "Journey", player, customFields, {
				journeyName = journeyName,
				nodeName = nodeName,
				journeySessionId = journeySessionId,
			})
		end,
		LogProgressionEvent = function(peer, _, player, path, status, level, levelName, customFields)
			progression(peer, player, path, status, level, levelName, customFields)
		end,
		LogProgressionStartEvent = progressionWith("Start"),
		LogProgressionCompleteEvent = progressionWith("Complete"),
		LogProgressionFailEvent = progressionWith("Fail"),

		GetPlayerSegmentsAsync = function(peer, _, player)
			Guards.server(peer, "AnalyticsService:GetPlayerSegmentsAsync")
			Guards.player(player, "AnalyticsService:GetPlayerSegmentsAsync")
			return { HasData = false }
		end,
	})
end
