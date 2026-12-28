--!strict
--[[
	Colours, fonts and sizes of the interface: a paper and felt toy box. Every course has one accent
	colour; whatever shows it follows when the course changes.
]]

export type Accent = {
	base: Color3, -- buttons, header patches
	dark: Color3, -- the thick lower edge
	light: Color3, -- soft backgrounds
	on: Color3, -- text on top of `base`
}

local hex = Color3.fromHex

local Theme = {
	paper = hex("FFF8E9"),
	shade = hex("F5E9D2"), -- cards lying on paper
	edge = hex("CBB48B"), -- lower edge of paper
	thread = hex("DCC69B"), -- stitches on paper
	ink = hex("3B2C3F"), -- text
	muted = hex("6E5C6A"), -- less important text
	white = hex("FFFFFF"),
	good = hex("2F8F4E"),
	bad = hex("CF3E3B"),
	info = hex("2B78C2"),
	gold = hex("FFC83D"),
	silver = hex("C4CFDC"),
	bronze = hex("DB9150"),

	-- Corner radius in units.
	round = 18,
	roundCard = 13,
	roundSmall = 9,

	-- Text sizes in units (a phone is about 390 units high).
	huge = 44,
	title = 26,
	heading = 20,
	body = 16,
	small = 14,
	tiny = 12,

	fonts = {
		title = Font.new("rbxasset://fonts/families/FredokaOne.json"),
		body = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium),
		strong = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold),
		clock = Font.fromEnum(Enum.Font.RobotoMono), -- every digit is as wide as the others, so a clock stands still
	},
}

-- The part of the light a colour gives off, 0 to 1 (WCAG).
function Theme.luminance(colour: Color3): number
	local function linear(channel: number): number
		return if channel <= 0.03928 then channel / 12.92 else ((channel + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * linear(colour.R) + 0.7152 * linear(colour.G) + 0.0722 * linear(colour.B)
end

function Theme.darker(colour: Color3, amount: number): Color3
	return colour:Lerp(Theme.ink, amount)
end

function Theme.lighter(colour: Color3, amount: number): Color3
	return colour:Lerp(Theme.paper, amount)
end

-- Ink or white, whichever reads better on this colour.
function Theme.on(colour: Color3): Color3
	return if Theme.luminance(colour) > 0.3 then Theme.ink else Theme.white
end

local function accentFrom(base: Color3): Accent
	return {
		base = base,
		dark = Theme.darker(base, 0.42),
		light = Theme.lighter(base, 0.72),
		on = Theme.on(base),
	}
end

Theme.accent = accentFrom(hex("FFCA3A"))

local followers: { [Instance]: (Accent) -> () } = {}

-- Calls the function now and whenever the accent changes, as long as the instance exists.
function Theme.follow(instance: Instance, callback: (accent: Accent) -> ())
	callback(Theme.accent)
	if not followers[instance] then
		instance.Destroying:Once(function()
			followers[instance] = nil
		end)
	end
	followers[instance] = callback
end

function Theme.setAccent(base: Color3)
	if base ~= Theme.accent.base then
		Theme.accent = accentFrom(base)
		for _, callback in followers do
			callback(Theme.accent)
		end
	end
end

return Theme
