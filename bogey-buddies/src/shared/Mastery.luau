--!strict
--[[
	Things to master, for those who find a round too easy: the bold line of every hole, and the best round of one's own.

	A hole's bold line is a score for people who know the hole: one stroke where a fair ace exists, otherwise the fewest
	we know it can be done in, but at least two (tools/solver/Bold.luau). Whoever equals it gets the hole's stamp. A run is
	everything somebody hit on a hole; the ball simulation is exact, so the hits are enough to show all of it again.
]]

export type Hit = {
	tick: number, -- of the hole's clock: obstacles stood as they stood then
	yaw: number, -- as in HoleSim.Op
	power: number,
	pos: Vector3, -- where the ball lay
	stance: number,
}

export type Run = {
	pull: number, -- of the cup, for players with a lot of help
	hits: { Hit },
}

-- What a hole file says (docs/CONTENT_FORMAT.md).
type Hole = { par: number, solver: any? }
-- By course, one bit for every hole.
type Bits = { [string]: number }
-- The part of a profile this is about.
type Holder = { stamps: Bits, known: Bits }

local Mastery = {
	HOLES = 9, -- of a course
}

-- Strokes of the bold line. Holes the solver has not seen yet ask for one below par.
function Mastery.target(hole: Hole): number
	local bold = if hole.solver then hole.solver.bold else nil
	return if bold then bold.strokes else math.max(hole.par - 1, 1)
end

local function split(id: string): (string?, number)
	local course, index = string.match(id, "^(.+)_(%d+)$")
	return course, tonumber(index) or 0
end

local function isSet(bits: Bits, id: string): boolean
	local course, index = split(id)
	local mine = if course then bits[course] else nil
	return mine ~= nil and bit32.btest(mine, bit32.lshift(1, index - 1))
end

-- Returns false when it was set already.
local function set(bits: Bits, id: string): boolean
	local course, index = split(id)
	if not course or index < 1 or index > Mastery.HOLES or isSet(bits, id) then
		return false
	end
	bits[course] = bit32.bor(bits[course] or 0, bit32.lshift(1, index - 1))
	return true
end

-- Whether somebody has the stamp of a hole.
function Mastery.has(profile: Holder, id: string): boolean
	return isSet(profile.stamps, id)
end

-- Whether somebody has finished a hole before. Then they may see where its bold line begins.
function Mastery.knows(profile: Holder, id: string): boolean
	return isSet(profile.known, id)
end

function Mastery.learn(profile: Holder, id: string)
	set(profile.known, id)
end

-- How many holes of a course have their stamp.
function Mastery.count(profile: Holder, course: string): number
	local count = 0
	for index = 1, Mastery.HOLES do
		count += if Mastery.has(profile, `{course}_{index}`) then 1 else 0
	end
	return count
end

-- Gives the stamp of a hole. Returns false when it was there already.
function Mastery.stamp(profile: Holder, id: string): boolean
	return set(profile.stamps, id)
end

-- Whether the first run is worth keeping instead of the second: fewer hits, then less time from the first to the last.
function Mastery.better(run: Run, best: Run?): boolean
	if not best or #run.hits ~= #best.hits then
		return best == nil or #run.hits < #best.hits
	end
	local function time(of: Run): number
		return of.hits[#of.hits].tick - of.hits[1].tick
	end
	return time(run) < time(best)
end

return Mastery
