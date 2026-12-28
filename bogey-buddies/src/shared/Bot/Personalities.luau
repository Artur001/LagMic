--!strict
--[[
	The bots as data: how well they play and what kind of golfer they are.

	The three skill levels are also the ones the solver uses to judge a hole, so changing them changes every suggested par
	(run tools/solve_all.sh afterwards).
]]

export type Skill = {
	effort: number, -- 0 plays by eye, 1 tries a few shots in its head, 2 looks for banks and thinks one shot ahead
	aimError: number, -- degrees, standard deviation
	powerError: number, -- share of the power, standard deviation
	timingError: number, -- seconds, standard deviation; only matters for those who wait for a gap (effort 1 and 2)
}

export type Personality = {
	name: string,
	skill: Skill,
	patience: number, -- seconds it usually takes before a shot
	boldness: number, -- 0 plays soft and safe, 1 goes for everything
	mischief: number, -- chance that a shot is a joke
}

local skills = {
	new = { effort = 0, aimError = 3.5, powerError = 0.12, timingError = 0.4 },
	casual = { effort = 1, aimError = 1.6, powerError = 0.06, timingError = 0.18 },
	good = { effort = 2, aimError = 0.7, powerError = 0.03, timingError = 0.07 },
} :: { [string]: Skill }

local list: { Personality } = {
	{ name = "Captain Sock", skill = skills.casual, patience = 2.6, boldness = 0.8, mischief = 0.06 },
	{ name = "Granny Turbo", skill = skills.good, patience = 1.4, boldness = 1, mischief = 0.05 },
	{ name = "Professor Puddle", skill = skills.good, patience = 4.8, boldness = 0.15, mischief = 0 },
	{ name = "Duchess Wobble", skill = skills.casual, patience = 3.6, boldness = 0.3, mischief = 0.02 },
	{ name = "Biscuit", skill = skills.new, patience = 1.8, boldness = 0.6, mischief = 0.1 },
	{ name = "Moss", skill = skills.new, patience = 5, boldness = 0.1, mischief = 0 },
	{ name = "Disco Turnip", skill = skills.new, patience = 1.3, boldness = 1, mischief = 0.14 },
	{ name = "Button", skill = skills.casual, patience = 2, boldness = 0.5, mischief = 0.03 },
}

return {
	skills = skills,
	list = list,
}
