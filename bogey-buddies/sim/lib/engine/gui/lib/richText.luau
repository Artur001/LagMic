--!strict
-- Splits RichText markup into runs of equally styled text.
-- A mistake in the markup makes Roblox show the raw string with all its tags, so parse() reports it instead of guessing.

export type StrokeStyle = { color: { number }?, thickness: number?, transparency: number?, joins: string? }
export type MarkStyle = { color: { number }?, transparency: number? }

-- Only what the markup changes; everything else comes from the text object.
export type Overrides = {
	bold: boolean?,
	italic: boolean?,
	underline: boolean?,
	strike: boolean?,
	uppercase: boolean?,
	smallCaps: boolean?,
	color: { number }?, -- red, green, blue from 0 to 1
	transparency: number?,
	size: number?,
	family: string?,
	face: string?, -- name of an Enum.Font item
	weight: number?,
	stroke: StrokeStyle?,
	mark: MarkStyle?,
}
export type Run = { text: string, style: Overrides }

local RichText = {}

local ESCAPES = { lt = "<", gt = ">", quot = '"', apos = "'", amp = "&" }

local WEIGHTS = {
	thin = 100,
	extralight = 200,
	light = 300,
	regular = 400,
	medium = 500,
	semibold = 600,
	bold = 700,
	extrabold = 800,
	heavy = 900,
}

local TAG_ALIASES = { uc = "uppercase", sc = "smallcaps" }

local function parseColor(value: string): { number }?
	local red, green, blue = string.match(value, "^#?(%x%x)(%x%x)(%x%x)$")
	local base = 16
	if not red then
		red, green, blue = string.match(value, "^%s*rgb%(%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*%)%s*$")
		base = 10
	end
	if not (red and green and blue) then
		return nil
	end
	return {
		tonumber(red, base) :: number / 255,
		tonumber(green, base) :: number / 255,
		tonumber(blue, base) :: number / 255,
	}
end

-- One function per tag: changes `style` from the tag's attributes, returns a message when an attribute makes no sense.
type Attributes = { [string]: string }
local TAGS: { [string]: (style: Overrides, attributes: Attributes) -> string? } = {}

function TAGS.b(style)
	style.bold = true
	return nil
end

function TAGS.i(style)
	style.italic = true
	return nil
end

function TAGS.u(style)
	style.underline = true
	return nil
end

function TAGS.s(style)
	style.strike = true
	return nil
end

function TAGS.uppercase(style)
	style.uppercase = true
	return nil
end

function TAGS.smallcaps(style)
	style.smallCaps = true
	return nil
end

function TAGS.font(style, attributes)
	for name, value in attributes do
		if name == "color" then
			style.color = parseColor(value)
			if not style.color then
				return `<font color="{value}"> is not a colour`
			end
		elseif name == "size" then
			style.size = tonumber(value)
			if not style.size then
				return `<font size="{value}"> is not a number`
			end
		elseif name == "transparency" then
			style.transparency = tonumber(value)
		elseif name == "face" then
			style.face, style.family = value, nil
		elseif name == "family" then
			style.family, style.face = value, nil
		elseif name == "weight" then
			style.weight = tonumber(value) or WEIGHTS[string.lower(value)]
			if not style.weight then
				return `<font weight="{value}"> is not a weight`
			end
		else
			return `<font> has no attribute "{name}"`
		end
	end
	return nil
end

function TAGS.stroke(style, attributes)
	style.stroke = {
		color = parseColor(attributes.color or ""),
		thickness = tonumber(attributes.thickness or attributes.th or "1"),
		transparency = tonumber(attributes.transparency or attributes.tr or "0"),
		joins = attributes.joins,
	}
	return nil
end

function TAGS.mark(style, attributes)
	style.mark = {
		color = parseColor(attributes.color or ""),
		transparency = tonumber(attributes.transparency or "0"),
	}
	return nil
end

local function unescape(text: string): string
	return (string.gsub(text, "&(%a+);", ESCAPES))
end

-- Returns the runs, or nil and what is wrong with the markup.
function RichText.parse(source: string): ({ Run }?, string?)
	local runs: { Run } = {}
	local style: Overrides = {}
	local openTags: { { name: string, outer: Overrides } } = {}
	local position = 1

	local function addText(text: string)
		if text ~= "" then
			local plain = unescape(text)
			if style.uppercase then
				plain = string.upper(plain)
			end
			table.insert(runs, { text = plain, style = style })
		end
	end

	while true do
		local open = string.find(source, "<", position, true)
		addText(string.sub(source, position, (open or #source + 1) - 1))
		if not open then
			break
		end
		if string.sub(source, open, open + 3) == "<!--" then
			local _, commentEnd = string.find(source, "-->", open, true)
			if not commentEnd then
				return nil, "a <!-- comment is never closed"
			end
			position = commentEnd + 1
			continue
		end
		local close = string.find(source, ">", open, true)
		if not close then
			return nil, 'a "<" does not start a tag (write &lt;)'
		end
		local slash, tagName, rest = string.match(string.sub(source, open, close), "^<(/?)(%a+)(.-)>$")
		if not tagName then
			return nil, 'a "<" does not start a tag (write &lt;)'
		end
		tagName = string.lower(tagName :: string)
		tagName = TAG_ALIASES[tagName] or tagName
		position = close + 1

		if tagName == "br" then
			addText("\n")
		elseif slash == "/" then
			local last = table.remove(openTags)
			if not last or last.name ~= tagName then
				return nil, `</{tagName}> does not match {if last then `<{last.name}>` else "any open tag"}`
			end
			style = last.outer
		else
			local apply = TAGS[tagName]
			if not apply then
				return nil, `unknown tag <{tagName}>`
			end
			local attributes: Attributes = {}
			local leftover = string.gsub(
				rest :: string,
				"%s*([%w_]+)%s*=%s*([\"'])(.-)%2",
				function(name, _, value)
					attributes[string.lower(name)] = unescape(value)
					return ""
				end
			)
			if string.find(leftover, "[^%s]") then
				return nil, `cannot read the attributes of <{tagName}{rest}>`
			end
			table.insert(openTags, { name = tagName, outer = style })
			style = table.clone(style)
			local problem = apply(style, attributes)
			if problem then
				return nil, problem
			end
		end
	end
	if #openTags > 0 then
		return nil, `<{openTags[#openTags].name}> is never closed`
	end
	return runs
end

-- The text without tags, as TextLabel.ContentText gives it.
function RichText.strip(source: string): string
	local runs = RichText.parse(source)
	if not runs then
		return source
	end
	local parts = {}
	for index, run in runs do
		parts[index] = run.text
	end
	return table.concat(parts)
end

return RichText
