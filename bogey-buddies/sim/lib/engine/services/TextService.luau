--!nonstrict
--[[
	TextService: the text filter and text measuring (with the font metrics of ../gui).

	session.options.text: latency and fail as in logic/WebCall.luau.
	session.options.blockedWords = { "badword" }: the filter turns these into "#######".
]]

-- Pixels that the player's text size setting adds. Roblox does not publish the numbers, these are estimates.
local PREFERRED_SIZE_OFFSET = { Medium = 0, Large = 2, Larger = 4, Largest = 6 }

return function(engine)
	local Guards = engine.include("services/logic/Guards.luau")(engine)
	local Words = engine.include("services/logic/Words.luau")(engine)
	local WebCall = engine.include("services/logic/WebCall.luau")(engine)
	local Text = engine.include("gui/lib/kit.luau").Text

	-- width 0 or less: one long line
	local function measure(text, isRich, font, size, width)
		local isItalic = font.Style == engine.Enum.FontStyle.Italic
		local prepared = Text.prepare(text, isRich, font.Family, font.Weight.Value, isItalic)
		local settings =
			{ size = size, zoom = 1, lineHeight = 1, wrapWidth = if width > 0 then width else math.huge }
		local widest, height = Text.measure(prepared, settings)
		return math.ceil(widest), math.ceil(height)
	end

	engine.methods("TextService", {
		GetTextSize = function(_, _, text, fontSize, font, frameSize)
			local width, height =
				measure(text, false, engine.datatypes.Font.fromEnum(font), fontSize, frameSize.X)
			-- lines below the frame are cut off
			return engine.datatypes.Vector2.new(width, math.min(height, math.max(frameSize.Y, fontSize)))
		end,

		GetTextBoundsAsync = function(peer, _, params)
			if not engine.isA(params, "GetTextBoundsParams") then
				engine.fail("TextService:GetTextBoundsAsync needs a GetTextBoundsParams object")
			end
			WebCall.call(peer, "text", "TextService:GetTextBoundsAsync")
			return engine.datatypes.Vector2.new(
				measure(params.Text, params.RichText, params.Font, params.Size, params.Width)
			)
		end,

		GetTextSizeOffsetAsync = function(peer)
			WebCall.call(peer, "text", "TextService:GetTextSizeOffsetAsync")
			return PREFERRED_SIZE_OFFSET[engine.service(peer, "GuiService").PreferredTextSize.Name]
		end,

		FilterStringAsync = function(peer, _, text, fromUserId)
			Guards.server(peer, "TextService:FilterStringAsync")
			WebCall.call(
				peer,
				"text",
				"TextService:FilterStringAsync",
				"TextService:FilterStringAsync failed: an internal error occurred"
			)
			if not engine.service(peer, "Players"):GetPlayerByUserId(fromUserId) then
				engine.fail(
					`TextService:FilterStringAsync: the user {fromUserId} is not online on this server`
				)
			end
			local result = engine.new(peer, "TextFilterResult")
			engine.raw(result).filtered = Words.filter(text)
			return result
		end,
	})

	local function filtered(peer, self)
		WebCall.wait(peer, "text")
		return engine.raw(self).filtered
	end

	engine.methods("TextFilterResult", {
		GetNonChatStringForBroadcastAsync = filtered,
		GetNonChatStringForUserAsync = filtered,
	})
end
