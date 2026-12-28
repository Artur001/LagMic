--!strict
-- Widths and line heights of the stand-in fonts in sim/data/fonts.json (made by tools/render/gui_fonts.mjs).
-- Roblox scales every font so that one line is exactly TextSize pixels high. All numbers here are therefore per
-- unit of TextSize, not per em: multiply by TextSize to get pixels.

export type Face = {
	family: string, -- name of the family file, "Montserrat"
	weight: number, -- the weight that exists closest to the one asked for
	italic: boolean,
	wanted: string, -- the family that was asked for
	known: boolean, -- false: we have no such family and measure Montserrat instead
	advances: { [number]: number }, -- codepoint -> width
	em: number, -- size of the em square
	ascent: number, -- distance from the top of the line to the baseline
}

type FamilyData = {
	ascent: number,
	descent: number,
	normal: { [string]: { number } },
	italic: { [string]: { number } }?,
}

local Fonts = {}

local FALLBACK_FAMILY = "Montserrat"

-- Families we have no metrics for, mapped to the nearest one we do have.
local ALIASES: { [string]: string } = {
	GothamSSm = "Montserrat",
	Guru = "AccanthisADFStd",
	LegacyArial = "Arimo",
	LegacyArimo = "Arimo",
	RomanAntique = "Balthazar",
}

-- Enum.Font items whose name is not simply the family name. Rich text uses these names in <font face="">.
local ENUM_FACES: { [string]: { any } } = {
	Antique = { "RomanAntique", 400 },
	Arcade = { "PressStart2P", 400 },
	ArialBold = { "Arimo", 700 },
	Arial = { "Arimo", 400 },
	ArimoBold = { "Arimo", 700 },
	Bodoni = { "AccanthisADFStd", 400 },
	BuilderSansBold = { "BuilderSans", 700 },
	BuilderSansExtraBold = { "BuilderSans", 800 },
	BuilderSansMedium = { "BuilderSans", 500 },
	Cartoon = { "ComicNeueAngular", 400 },
	Code = { "Inconsolata", 400 },
	Fantasy = { "Balthazar", 400 },
	Garamond = { "Guru", 400 },
	Gotham = { "Montserrat", 400 },
	GothamBlack = { "Montserrat", 900 },
	GothamBold = { "Montserrat", 700 },
	GothamMedium = { "Montserrat", 500 },
	Highway = { "HighwayGothic", 400 },
	Legacy = { "LegacyArial", 400 },
	SciFi = { "Zekton", 400 },
	SourceSans = { "SourceSansPro", 400 },
	SourceSansBold = { "SourceSansPro", 700 },
	SourceSansItalic = { "SourceSansPro", 400, true },
	SourceSansLight = { "SourceSansPro", 300 },
	SourceSansSemibold = { "SourceSansPro", 600 },
}

local data = host.jsonDecode(host.readFile("sim/data/fonts.json"))
local families: { [string]: FamilyData } = data.families

local characterCodes: { number } = {}
for _, code in utf8.codes(data.characters) do
	table.insert(characterCodes, code)
end

local function nearestWeight(available: { [string]: { number } }, wanted: number): number
	local best, bestDistance = 400, math.huge
	for key in available do
		local weight = tonumber(key) :: number
		local distance = math.abs(weight - wanted)
		-- On a tie bold requests go up and light requests go down.
		if distance < bestDistance or (distance == bestDistance and (weight > best) == (wanted > 400)) then
			best, bestDistance = weight, distance
		end
	end
	return best
end

local function buildFace(name: string, weight: number, italic: boolean): Face
	local familyName = ALIASES[name] or name
	local family = families[familyName]
	local known = family ~= nil
	if not family then
		familyName, family = FALLBACK_FAMILY, families[FALLBACK_FAMILY]
	end
	local isItalic = italic and family.italic ~= nil
	local styleData: { [string]: { number } } = if isItalic then family.italic :: any else family.normal
	local actualWeight = nearestWeight(styleData, weight)
	local perSize = 1 / (family.ascent + family.descent)
	local advances: { [number]: number } = {}
	for index, width in styleData[tostring(actualWeight)] do
		advances[characterCodes[index]] = width * perSize
	end
	return {
		family = familyName,
		weight = actualWeight,
		italic = italic,
		wanted = name,
		known = known,
		advances = advances,
		em = 1000 * perSize,
		ascent = family.ascent * perSize,
	}
end

local faces: { [string]: Face } = {}

-- family: "rbxasset://fonts/families/Montserrat.json" or just "Montserrat".
function Fonts.face(family: string, weight: number, italic: boolean): Face
	local key = `{family}|{weight}|{italic}`
	local face = faces[key]
	if not face then
		face = buildFace(string.match(family, "([%w_%-]+)%.json$") or family, weight, italic)
		faces[key] = face
	end
	return face
end

-- The family name, weight and italic flag behind an Enum.Font name, or nil when there is no such font.
function Fonts.fromEnumName(enumName: string): (string?, number?, boolean?)
	local entry = ENUM_FACES[enumName]
	if entry then
		return entry[1], entry[2], entry[3] == true
	elseif families[enumName] then
		return enumName, 400, false
	end
	return nil
end

-- Characters outside the table: wide scripts and emoji fill the em square, combining marks take no room.
local function unlistedAdvance(face: Face, code: number): number
	if
		(code >= 0x300 and code <= 0x36F)
		or (code >= 0x200B and code <= 0x200F)
		or (code >= 0xFE00 and code <= 0xFE0F)
	then
		return 0
	elseif code < 0x20 then
		return face.advances[32]
	elseif code >= 0x2190 and code < 0x2E80 then
		return face.em * 0.9 -- arrows, stars, check marks and other symbols
	elseif code >= 0x2E80 then
		return face.em
	end
	return face.em * 0.6
end

function Fonts.advance(face: Face, code: number): number
	return face.advances[code] or unlistedAdvance(face, code)
end

-- Width of a single line of text at TextSize 1.
function Fonts.width(face: Face, text: string): number
	local advances = face.advances
	local total = 0
	local index, length = 1, #text
	while index <= length do
		local byte = string.byte(text, index)
		if byte < 128 then
			total += advances[byte] or unlistedAdvance(face, byte)
			index += 1
		else
			local ok, code = pcall(utf8.codepoint, text, index)
			total += Fonts.advance(face, if ok then code else 0xFFFD)
			index += if not ok or byte < 0xC0 then 1 elseif byte < 0xE0 then 2 elseif byte < 0xF0 then 3 else 4
		end
	end
	return total
end

return Fonts
