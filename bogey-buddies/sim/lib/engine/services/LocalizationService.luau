--!nonstrict
--[[
	LocalizationService and LocalizationTable. A client's language is options.locale ("en-us" by default),
	its country options.country ("US").

	session.options.localization: latency and fail as in logic/WebCall.luau.
]]

local DEFAULT_LOCALE, DEFAULT_COUNTRY = "en-us", "US"

return function(engine)
	local People = engine.include("services/logic/People.luau")(engine)
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)

	local function localeOf(peer)
		return if peer.isServer then DEFAULT_LOCALE else peer.options.locale or DEFAULT_LOCALE
	end

	local function entriesOf(tableInstance)
		local raw = engine.raw(tableInstance)
		if not raw.entries then
			raw.entries = {}
			-- a table saved in the place file keeps its entries as JSON text
			local saved = raw.props.Contents
			if type(saved) == "string" and saved ~= "" then
				for _, entry in host.jsonDecode(saved) do
					table.insert(raw.entries, {
						Key = entry.key or "",
						Source = entry.source or "",
						Context = entry.context or "",
						Example = entry.examples or "",
						Values = entry.values or {},
					})
				end
			end
		end
		return raw.entries
	end

	local function findEntry(tableInstance, key, source, context)
		for index, entry in entriesOf(tableInstance) do
			local sameKey = if key ~= "" then entry.Key == key else entry.Source == source
			if sameKey and (context == "" or entry.Context == context) then
				return entry, index
			end
		end
		return nil, nil
	end

	-- "nb-no" falls back to "nb"
	local function valueFor(entry, locale)
		return entry.Values[locale] or entry.Values[string.match(locale, "^[^-]+")]
	end

	local function newTranslator(peer, locale, tables)
		local translator = engine.new(peer, "Translator")
		engine.setInternal(translator, "LocaleId", locale)
		engine.raw(translator).tables = tables
		return translator
	end

	local function allTables(peer)
		local tables = {}
		for _, child in engine.service(peer, "LocalizationService"):GetDescendants() do
			if child:IsA("LocalizationTable") then
				table.insert(tables, child)
			end
		end
		return tables
	end

	engine.getters("LocalizationService", {
		RobloxLocaleId = localeOf,
		SystemLocaleId = localeOf,
	})

	engine.methods("LocalizationService", {
		GetCountryRegionForPlayerAsync = function(peer, _, player)
			WebCall.call(peer, "localization", "LocalizationService:GetCountryRegionForPlayerAsync")
			local client = People.clientOf(player)
			return client and client.options.country or DEFAULT_COUNTRY
		end,
		GetTranslatorForLocaleAsync = function(peer, _, locale)
			WebCall.call(peer, "localization", "LocalizationService:GetTranslatorForLocaleAsync")
			return newTranslator(peer, locale, allTables(peer))
		end,
		GetTranslatorForPlayerAsync = function(peer, _, player)
			WebCall.call(peer, "localization", "LocalizationService:GetTranslatorForPlayerAsync")
			local client = People.clientOf(player)
			local locale = client and localeOf(client) or DEFAULT_LOCALE
			return newTranslator(peer, locale, allTables(peer))
		end,
	})

	local function fillIn(text, arguments)
		return (
			string.gsub(text, "{([^{}:]+):?[^{}]*}", function(name)
				local value = (arguments or {})[tonumber(name) or name]
				return if value == nil then nil else tostring(value)
			end)
		)
	end

	engine.methods("Translator", {
		FormatByKey = function(_, self, key, arguments)
			local raw = engine.raw(self)
			for _, tableInstance in raw.tables do
				local entry = findEntry(tableInstance, key, "", "")
				local text = entry and (valueFor(entry, raw.props.LocaleId) or entry.Source)
				if text and text ~= "" then
					return fillIn(text, arguments)
				end
			end
			return engine.fail(
				`LocalizationTable or parent tables do not contain a translation for key '{key}'`
			)
		end,
		Translate = function(_, self, _, text)
			local raw = engine.raw(self)
			for _, tableInstance in raw.tables do
				local entry = findEntry(tableInstance, "", text, "")
				local translated = entry and valueFor(entry, raw.props.LocaleId)
				if translated then
					return translated
				end
			end
			return text
		end,
	})

	local function withEntry(change)
		return function(_, self, key, source, context, ...)
			local entry, index = findEntry(self, key, source, context)
			if entry then
				change(entry, entriesOf(self), index, ...)
			end
		end
	end

	engine.methods("LocalizationTable", {
		GetEntries = function(_, self)
			local entries = {}
			for index, entry in entriesOf(self) do
				entries[index] = table.clone(entry)
				entries[index].Values = table.clone(entry.Values)
			end
			return entries
		end,
		SetEntries = function(_, self, entries)
			local raw = engine.raw(self)
			raw.entries = {}
			for index, entry in entries do
				raw.entries[index] = {
					Key = entry.Key or "",
					Source = entry.Source or "",
					Context = entry.Context or "",
					Example = entry.Example or "",
					Values = table.clone(entry.Values or {}),
				}
			end
		end,
		SetEntryValue = function(_, self, key, source, context, locale, text)
			local entry = findEntry(self, key, source, context)
			if not entry then
				entry = { Key = key, Source = source, Context = context, Example = "", Values = {} }
				table.insert(entriesOf(self), entry)
			end
			entry.Values[locale] = text
		end,
		RemoveEntry = withEntry(function(_, entries, index)
			table.remove(entries, index)
		end),
		RemoveEntryValue = withEntry(function(entry, _, _, locale)
			entry.Values[locale] = nil
		end),
		GetTranslator = function(peer, self, locale)
			return newTranslator(peer, locale, { self })
		end,
	})
end
