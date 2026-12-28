--!strict
--[[
	The ways to play a course. A mode is plain data; Rules turns it into scores.
]]

export type Mode = {
	id: string,
	name: string,
	tagline: string, -- one line for the vote card
	icon: string,
	scoring: "Strokes" | "Time",
	collisions: boolean, -- balls bump into each other
	items: boolean, -- party items
	golden: boolean, -- the last hole counts double
	baseSeconds: number, -- a hole's clock: this ...
	parSeconds: number, -- ... plus this for every stroke of par
	strokeLimit: number,
	strokeSeconds: number, -- Time scoring: every stroke costs this
}

local Modes: { [string]: Mode } = {
	Classic = {
		id = "Classic",
		name = "Classic",
		tagline = "Fewest strokes wins",
		icon = "classic",
		scoring = "Strokes",
		collisions = false,
		items = false,
		golden = false,
		baseSeconds = 45,
		parSeconds = 15,
		strokeLimit = 10,
		strokeSeconds = 0,
	},
	Party = {
		id = "Party",
		name = "Party",
		tagline = "Items, bumps and bad manners",
		icon = "party",
		scoring = "Strokes",
		collisions = true,
		items = true,
		golden = true,
		baseSeconds = 60,
		parSeconds = 15,
		strokeLimit = 12,
		strokeSeconds = 0,
	},
	Rush = {
		id = "Rush",
		name = "Rush",
		tagline = "Beat the clock, strokes cost time",
		icon = "rush",
		scoring = "Time",
		collisions = false,
		items = false,
		golden = false,
		baseSeconds = 30,
		parSeconds = 10,
		strokeLimit = 15,
		strokeSeconds = 1.5,
	},
}

return Modes
