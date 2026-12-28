--!strict
--[[
	Notices when the game is too hard for somebody, or has become easy. It only watches the holes of one player and says when
	it is time to ask; the question itself is a Card.
]]

export type Advice = "more" | "less"

export type Judge = {
	asked: boolean, -- once per match is enough
	hard: number, -- holes in a row that took far too long
	good: number, -- holes in a row at par or better
}

local FAR_OVER, HARD_HOLES = 4, 2
local GOOD_HOLES = 3
local MOST_REFUSALS = 2

local Judge = {
	LONG_LOOK = 25, -- seconds on the very first hole without a shot
}

function Judge.new(): Judge
	return { asked = false, hard = 0, good = 0 }
end

function Judge.newMatch(judge: Judge)
	judge.asked, judge.hard, judge.good = false, 0, 0
end

-- Whether a question is welcome at all. `refusals`: how often somebody has said no so far.
function Judge.mayAsk(judge: Judge, refusals: number): boolean
	return not judge.asked and refusals < MOST_REFUSALS
end

-- Call it for every hole the player has finished. `status` as in the racer's record.
function Judge.hole(judge: Judge, level: string, status: string, strokes: number, par: number): Advice?
	if status == "Skipped" or status == "Cut" or status == "Waiting" or strokes == 0 then
		return nil -- was not really playing, or not until the end
	end
	local holed = status == "Holed"
	local far = not holed or strokes - par >= FAR_OVER
	judge.hard = if far then judge.hard + 1 else 0
	judge.good = if holed and strokes <= par then judge.good + 1 else 0
	if level ~= "big" and (status == "Limit" or judge.hard >= HARD_HOLES) then
		return "more"
	elseif level == "big" and judge.good >= GOOD_HOLES then
		return "less"
	end
	return nil
end

return Judge
