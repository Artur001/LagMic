--[[
	Turns the result of a check into text for people. README.md explains how to read it.
]]

local Rounds = require(script.Parent.Rounds)

local MARKS = { error = "ERROR  ", warning = "warning", note = "note   " }

local Report = {}

local function place(pos)
	return string.format("(%.1f, %.1f, %.1f)", pos.X, pos.Y, pos.Z)
end

local function percent(share)
	return `{math.round(share * 100)} %`
end

local function plural(count, word)
	return if count == 1 then `1 {word}` else `{count} {word}s`
end

-- "12 deg right": seen from the tee, compared with the direction the camera looks in first.
local function turn(heading, look)
	local degrees = (heading - look + 180) % 360 - 180
	if math.abs(degrees) < 0.05 then
		return "straight ahead"
	end
	return string.format("%.1f deg %s", math.abs(degrees), if degrees > 0 then "right" else "left")
end

local function addSolution(out, result)
	if not result.best then
		return
	end
	local moving = #result.obstacles > 0
	out(`  best: {plural(result.best, "stroke")}{if result.ace then " (ace)" else ", no fair ace"}`)
	for i, shot in result.shots do
		out(
			string.format(
				"    %d. %s, %s power%s%s -> %s",
				i,
				turn(shot.heading, result.look),
				percent(shot.power),
				if shot.banks > 0 then `, {plural(shot.banks, "bank")}` else "",
				if moving then string.format(", hit at %.1f s", shot.second) else "",
				if i == #result.shots then "cup" else place(shot.to)
			)
		)
	end
	if result.ace then
		out(`  ways to ace it: {result.aces} found, luck included; the fairest ones:`)
		for _, line in result.lines do
			out(
				string.format(
					"    %s, %s power, %s | room: aim %.1f deg, power %.0f %%%s",
					turn(line.heading, result.look),
					percent(line.power),
					plural(line.banks, "bank"),
					line.aim,
					line.force,
					if moving then `, works at {percent(line.starts)} of all moments` else ""
				)
			)
		end
	end
end

-- What the game asks for as the bold line.
function Report.bold(bold)
	return if bold.heading
		then string.format(
			"%s, %.1f deg at %.1f %% power, %s for somebody who has been shown it",
			plural(bold.strokes, "stroke"),
			bold.heading,
			bold.power * 100,
			percent(bold.chance)
		)
		else `{plural(bold.strokes, "stroke")}, no fair ace`
end

local function addPlayers(out, result)
	if not result.levels then
		return
	end
	out("  players    strokes  finish  aces  ball lost  seconds  strokes wasted at")
	for _, name in Rounds.LEVELS do
		local level = result.levels[name]
		local stuck = {}
		for _, spot in level.stuck do
			if spot.share >= 0.03 then
				table.insert(stuck, `{place(spot.pos)} {percent(spot.share)}`)
			end
		end
		out(
			string.format(
				"    %-8s %7.2f  %6s  %4s  %9s  %7.0f  %s",
				name,
				level.average,
				percent(level.finished),
				percent(level.aces),
				percent(level.lost),
				level.seconds,
				if #stuck > 0 then table.concat(stuck, ", ") else "-"
			)
		)
	end
	out(`  par: {result.par} in the file, {result.suggestedPar} suggested`)
end

local function addObstacles(out, result)
	for _, obstacle in result.obstacles do
		out(
			string.format(
				"  mover %d (%s, %.1f s) at %s: %s",
				obstacle.mover,
				obstacle.kind,
				obstacle.period,
				place(obstacle.pos),
				if not obstacle.onLane
					then "beside the lane"
					else string.format(
						"%s %s of the time, %s of untimed shots get past, closed for up to %.1f s",
						if obstacle.needed then "carries balls across" else "lane open",
						percent(obstacle.passable),
						percent(obstacle.untimed),
						obstacle.closed
					)
			)
		)
	end
end

local function addSafety(out, result)
	local safety = result.safety
	out(
		string.format(
			"  safety: %d random shots, %s lost, %d resting places%s, %.0f studs of open edge",
			safety.shots,
			percent(safety.lost),
			safety.places,
			if result.best then `, {plural(safety.farthest, "good shot")} from the worst one` else "",
			safety.openStuds
		)
	)
	for _, verdict in result.verdicts do
		out(
			`  {MARKS[verdict.level]} {if verdict.pos then `at {place(verdict.pos)}: ` else ""}{verdict.text}`
		)
		local shot = verdict.shot
		if shot and verdict.level ~= "note" then
			out(
				string.format(
					"            try: from %s, heading %.1f, power %.3f, second %.2f",
					place(shot.from),
					shot.heading,
					shot.power,
					shot.second
				)
			)
		end
	end
end

local function count(result, level)
	local n = 0
	for _, verdict in result.verdicts do
		n += if verdict.level == level then 1 else 0
	end
	return n
end

local function status(result)
	if not result.ok then
		return "FAILED"
	end
	return if count(result, "warning") > 0 then "check" else "ok"
end

function Report.full(result, seconds)
	local lines = {}
	local function out(line)
		table.insert(lines, line)
	end
	out(
		string.format(
			'%s "%s", par %d, %.0f studs: %s%s (%.1f s)',
			result.id,
			result.name,
			result.par,
			result.length,
			status(result),
			if result.quick then ", quick check" else "",
			seconds
		)
	)
	addSolution(out, result)
	if result.bold then
		out(`  bold line: {Report.bold(result.bold)}`)
	end
	addPlayers(out, result)
	addObstacles(out, result)
	addSafety(out, result)
	return table.concat(lines, "\n") .. "\n"
end

-- One line, for a look at many holes at once.
function Report.brief(result)
	local levels = result.levels
	return string.format(
		"%-7s %-14s par %d%s  best %s%s  strokes %s  errors %d  warnings %d\n",
		status(result),
		result.id,
		result.par,
		if result.suggestedPar and result.suggestedPar ~= result.par
			then ` ({result.suggestedPar}?)`
			else "     ",
		if result.best then tostring(result.best) else "-",
		if result.ace then " ace" else "    ",
		if levels
			then string.format(
				"%.1f / %.1f / %.1f",
				levels.new.average,
				levels.casual.average,
				levels.good.average
			)
			else "-  ",
		count(result, "error"),
		count(result, "warning")
	)
end

return Report
