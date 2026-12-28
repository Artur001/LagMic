--!strict
-- Breaks text into lines the way a TextLabel does and measures it.
-- Kerning is ignored, so results are a hair wider than the real thing: text that fits here fits in the game too.

local Fonts, RichText = ...

type Face = any -- Fonts.Face
type Overrides = any -- RichText.Overrides

export type Style = {
	face: Face,
	fixedSize: number?, -- from <font size="">, in pixels before UIScale
	sizeFactor: number, -- small capitals are drawn smaller than their neighbours
	markup: Overrides,
}
export type Piece = { text: string, style: Style, width: number } -- width: at TextSize 1
type Word = {
	isBreak: boolean, -- a line break instead of a word
	gap: { Piece }, -- the spaces in front of it
	pieces: { Piece },
	-- Width = relative * TextSize + fixed. Pieces with their own font size do not follow TextSize.
	relative: number,
	fixed: number,
	gapRelative: number,
	gapFixed: number,
	usesTextSize: boolean,
	tallestFixed: number,
}
export type Prepared = {
	content: string, -- the text without tags
	problem: string?, -- what is wrong with the markup
	unknownFonts: { string }, -- families that do not exist
	words: { Word },
}
export type Settings = {
	size: number, -- TextSize in screen pixels
	zoom: number, -- the UIScale product, applies to sizes given in the markup
	lineHeight: number,
	wrapWidth: number, -- math.huge: no wrapping
}
export type LinePiece = { text: string, style: Style, width: number } -- width: in pixels
export type Line = { pieces: { LinePiece }, width: number, height: number, top: number }
export type Truncation = "None" | "AtEnd" | "SplitWord"

local Text = {}

local TOLERANCE = 0.01
local MAX_SCALED_SIZE = 100 -- TextScaled never goes beyond this
local ELLIPSIS = "..."

local function newWord(isBreak: boolean): Word
	return {
		isBreak = isBreak,
		gap = {},
		pieces = {},
		relative = 0,
		fixed = 0,
		gapRelative = 0,
		gapFixed = 0,
		usesTextSize = false,
		tallestFixed = 0,
	}
end

local function addPiece(word: Word, text: string, style: Style)
	local width = Fonts.width(style.face, text) * style.sizeFactor
	table.insert(word.pieces, { text = text, style = style, width = width })
	if style.fixedSize then
		word.fixed += width * style.fixedSize
		word.tallestFixed = math.max(word.tallestFixed, style.fixedSize)
	else
		word.relative += width
		word.usesTextSize = true
	end
end

local function addGap(word: Word, text: string, style: Style)
	local width = Fonts.width(style.face, text) * style.sizeFactor
	table.insert(word.gap, { text = text, style = style, width = width })
	if style.fixedSize then
		word.gapFixed += width * style.fixedSize
	else
		word.gapRelative += width
	end
end

-- Chinese, Japanese and Korean text may break between any two characters.
local function breaksAnywhere(code: number): boolean
	return (code >= 0x2E80 and code <= 0xD7FF) or (code >= 0xF900 and code <= 0xFAFF) or code >= 0x1F000
end

local function resolveStyle(
	baseFamily: string,
	baseWeight: number,
	baseItalic: boolean,
	markup: Overrides
): Style
	local family, weight, italic = baseFamily, baseWeight, baseItalic
	if markup.face then
		local faceFamily, faceWeight, faceItalic = Fonts.fromEnumName(markup.face)
		if faceFamily then
			family, weight, italic = faceFamily, faceWeight, faceItalic
		end
	elseif markup.family then
		family = markup.family
	end
	if markup.bold then
		weight = math.max(weight, 700)
	end
	return {
		face = Fonts.face(family, markup.weight or weight, italic or markup.italic == true),
		fixedSize = markup.size,
		sizeFactor = 1,
		markup = markup,
	}
end

local function buildWords(
	runs: { { text: string, style: Overrides } },
	family: string,
	weight: number,
	italic: boolean
): { Word }
	local words: { Word } = {}
	local current: Word? = nil -- the word being filled, or only the spaces in front of it so far

	local function openWord(): Word
		local word = current
		if not word then
			word = newWord(false)
			table.insert(words, word :: Word)
			current = word
		end
		return word :: Word
	end

	local function addLetters(text: string, style: Style)
		if not string.find(text, "[\xE2-\xF4]") then
			addPiece(openWord(), text, style)
			return
		end
		-- May contain characters that allow a break on both sides: these become words of their own.
		local start = 1
		for position, code in utf8.codes(text) do
			if breaksAnywhere(code) then
				if position > start then
					addPiece(openWord(), string.sub(text, start, position - 1), style)
				end
				start = position + #utf8.char(code)
				if current and #current.pieces > 0 then
					current = nil
				end
				addPiece(openWord(), utf8.char(code), style)
				current = nil
			end
		end
		if start <= #text then
			addPiece(openWord(), string.sub(text, start), style)
		end
	end

	local function addSmallCaps(text: string, style: Style)
		local small = table.clone(style)
		small.sizeFactor = 0.8
		for others, lower in string.gmatch(text, "([^%l]*)(%l*)") do
			if others ~= "" then
				addLetters(others, style)
			end
			if lower ~= "" then
				addLetters(string.upper(lower), small)
			end
		end
	end

	for _, run in runs do
		local style = resolveStyle(family, weight, italic, run.style)
		local text = string.gsub(string.gsub(run.text, "\r", ""), "\t", " ")
		if not utf8.len(text) then
			text = string.gsub(text, "[\x80-\xFF]", "?")
		end
		local position = 1
		while position <= #text do
			local byte = string.byte(text, position)
			if byte == 10 then
				current = nil
				table.insert(words, newWord(true))
				position += 1
			elseif byte == 32 then
				local _, last = string.find(text, "^ +", position)
				if current and #current.pieces > 0 then
					current = nil
				end
				addGap(openWord(), string.sub(text, position, last), style)
				position = last :: number + 1
			else
				local _, last = string.find(text, "^[^ \n]+", position)
				local letters = string.sub(text, position, last)
				if style.markup.smallCaps then
					addSmallCaps(letters, style)
				else
					addLetters(letters, style)
				end
				position = last :: number + 1
			end
		end
	end
	return words
end

local cache: { [string]: Prepared } = {}
local cacheCount = 0

-- Splits the text into words once; measuring it at any size afterwards is cheap.
function Text.prepare(text: string, rich: boolean, family: string, weight: number, italic: boolean): Prepared
	local key = `{family}|{weight}|{italic}|{rich}|{text}`
	local prepared = cache[key]
	if prepared then
		return prepared
	end
	local runs, problem
	if rich then
		runs, problem = RichText.parse(text)
	end
	local usedRuns = runs or { { text = text, style = {} } }
	local parts = {}
	local unknownFonts = {}
	for index, run in usedRuns do
		parts[index] = run.text
		local face = resolveStyle(family, weight, italic, run.style).face
		if not face.known and not table.find(unknownFonts, face.wanted) then
			table.insert(unknownFonts, face.wanted)
		end
	end
	prepared = {
		content = table.concat(parts),
		problem = problem,
		unknownFonts = unknownFonts,
		words = buildWords(usedRuns, family, weight, italic),
	}
	if cacheCount > 4000 then
		cache, cacheCount = {}, 0
	end
	cache[key] = prepared
	cacheCount += 1
	return prepared
end

-- Walks through the words and calls the optional collectors; both measuring and drawing use it so they always agree.
local function flow(prepared: Prepared, settings: Settings, lines: { Line }?): (number, number, boolean)
	local size, zoom, lineHeight, limit =
		settings.size, settings.zoom, settings.lineHeight, settings.wrapWidth
	local widest, bottom, splitWord = 0, 0, false
	local width, tallest, isEmpty = 0, 0, true
	local startedByWrap = false
	local pieces: { LinePiece } = {}

	local function finishLine()
		local height = if tallest > 0 then tallest else size
		local top = if bottom == 0 then 0 else bottom + height * (lineHeight - 1)
		bottom = top + height
		widest = math.max(widest, width)
		if lines then
			table.insert(lines, { pieces = pieces, width = width, height = height, top = top })
			pieces = {}
		end
		width, tallest, isEmpty = 0, 0, true
	end

	local function put(source: { Piece })
		for _, piece in source do
			local pieceSize = if piece.style.fixedSize then piece.style.fixedSize * zoom else size
			local pieceWidth = piece.width * pieceSize
			local last = pieces[#pieces]
			if last and last.style == piece.style then
				last.text ..= piece.text
				last.width += pieceWidth
			else
				table.insert(pieces, { text = piece.text, style = piece.style, width = pieceWidth })
			end
		end
	end

	-- A word longer than a whole line is cut wherever the line is full.
	local function putLetterByLetter(word: Word)
		for _, piece in word.pieces do
			local pieceSize = if piece.style.fixedSize then piece.style.fixedSize * zoom else size
			tallest = math.max(tallest, pieceSize)
			for _, code in utf8.codes(piece.text) do
				local advance = Fonts.advance(piece.style.face, code) * piece.style.sizeFactor
				if not isEmpty and width + advance * pieceSize > limit + TOLERANCE then
					finishLine()
					tallest = pieceSize
				end
				width += advance * pieceSize
				isEmpty = false
				if lines then
					put({ { text = utf8.char(code), style = piece.style, width = advance } })
				end
			end
		end
	end

	for _, word in prepared.words do
		if word.isBreak then
			finishLine()
			startedByWrap = false
			continue
		end
		local gap = word.gapRelative * size + word.gapFixed * zoom
		local letters = word.relative * size + word.fixed * zoom
		if #word.pieces == 0 then
			-- Spaces at the very end: they count unless they are what no longer fits.
			if width + gap <= limit + TOLERANCE then
				width += gap
				if lines then
					put(word.gap)
				end
			end
			continue
		end
		if not isEmpty and width + gap + letters > limit + TOLERANCE then
			finishLine()
			startedByWrap = true
		end
		if not (isEmpty and startedByWrap) and gap > 0 then
			width += gap
			if lines then
				put(word.gap)
			end
		end
		if letters > limit + TOLERANCE then
			splitWord = true
			putLetterByLetter(word)
		else
			width += letters
			isEmpty = false
			tallest = math.max(tallest, word.tallestFixed * zoom, if word.usesTextSize then size else 0)
			if lines then
				put(word.pieces)
			end
		end
	end
	finishLine()
	return widest, bottom, splitWord
end

-- Width and height of the text, and whether a word had to be cut in two because it is longer than a line.
function Text.measure(prepared: Prepared, settings: Settings): (number, number, boolean)
	if prepared.content == "" then
		return 0, settings.size, false
	end
	return flow(prepared, settings)
end

-- The largest whole TextSize at which the text fits the box without cutting words (TextScaled).
function Text.scaledSize(
	prepared: Prepared,
	settings: Settings,
	boxHeight: number,
	minSize: number,
	maxSize: number
): number
	local low = math.max(1, math.ceil(minSize))
	local high = math.max(low, math.floor(math.min(maxSize, MAX_SCALED_SIZE)))
	local trial = table.clone(settings)
	local best = low
	while low <= high do
		local middle = (low + high) // 2
		trial.size = middle
		local width, height, splitWord = Text.measure(prepared, trial)
		if not splitWord and width <= settings.wrapWidth + TOLERANCE and height <= boxHeight + TOLERANCE then
			best, low = middle, middle + 1
		else
			high = middle - 1
		end
	end
	return best
end

local function pieceSize(piece: LinePiece, settings: Settings): number
	local fixed = piece.style.fixedSize
	return if fixed then fixed * settings.zoom else settings.size
end

-- Removes letters from the end of the line until the dots fit.
local function shorten(line: Line, room: number, settings: Settings, wholeWords: boolean)
	local pieces = line.pieces
	local lastStyle = pieces[#pieces] and pieces[#pieces].style
	if not lastStyle then
		return
	end
	local dots: LinePiece = { text = ELLIPSIS, style = lastStyle, width = 0 }
	dots.width = Fonts.width(lastStyle.face, ELLIPSIS) * lastStyle.sizeFactor * pieceSize(dots, settings)
	local firstRemoved = " "
	while line.width + dots.width > room + TOLERANCE and #pieces > 0 do
		local last = pieces[#pieces]
		local cut = utf8.offset(last.text, -1)
		if last.text == "" or not cut then
			table.remove(pieces)
			continue
		end
		local letter = string.sub(last.text, cut)
		local width = Fonts.width(last.style.face, letter) * last.style.sizeFactor * pieceSize(last, settings)
		last.text = string.sub(last.text, 1, cut - 1)
		last.width -= width
		line.width -= width
		firstRemoved = letter
	end
	local last = pieces[#pieces]
	if wholeWords and firstRemoved ~= " " and last then
		local lastSpace = string.match(last.text, "^.*() ")
		if lastSpace then
			local tail = string.sub(last.text, lastSpace)
			local width = Fonts.width(last.style.face, tail)
				* last.style.sizeFactor
				* pieceSize(last, settings)
			last.text = string.sub(last.text, 1, lastSpace - 1)
			last.width -= width
			line.width -= width
		end
	end
	table.insert(pieces, dots)
	line.width += dots.width
end

-- The lines as they are drawn: wrapped text loses the lines below the box, truncation adds the dots.
function Text.lines(
	prepared: Prepared,
	settings: Settings,
	boxWidth: number,
	boxHeight: number,
	truncation: Truncation
): { Line }
	local lines: { Line } = {}
	flow(prepared, settings, lines)
	local isWrapped = settings.wrapWidth < math.huge
	local hidden = false
	if isWrapped then
		while #lines > 0 and lines[#lines].top + lines[#lines].height > boxHeight + 0.5 do
			table.remove(lines)
			hidden = true
		end
	end
	if truncation ~= "None" then
		for index, line in lines do
			if line.width > boxWidth + 0.5 or (hidden and index == #lines) then
				shorten(line, boxWidth, settings, truncation == "AtEnd")
			end
		end
	end
	return lines
end

return Text
