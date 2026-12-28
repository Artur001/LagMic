--!nonstrict
--[[
	The text filter: words from session.options.blockedWords come out as "####", whatever their case.
	Without that option every text passes.
]]

return function(engine)
	local Words = {}

	local function hidden(word: string): string
		return string.rep("#", utf8.len(word) or #word)
	end

	function Words.filter(text: string): string
		local result = text
		for _, word in engine.session.options.blockedWords or {} do
			local searched, from = string.lower(word), 1
			while true do
				local first, last = string.find(string.lower(result), searched, from, true)
				if not first then
					break
				end
				local cover = hidden(string.sub(result, first, last))
				result = string.sub(result, 1, first - 1) .. cover .. string.sub(result, last + 1)
				from = first + #cover
			end
		end
		return result
	end

	return Words
end
