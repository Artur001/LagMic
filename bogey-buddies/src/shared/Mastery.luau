--!strict
--[[
	Things to master, for those who find a round too easy: the bold line of every hole, and the best round of one's own.

	A hole's bold line is the fewest strokes we know it can be done in. Whoever equals it gets the hole's stamp. A run is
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
-- The part of a profile this is about: a number per course with one bit for every hole.
type Holder = { stamps: { [string]: number }? }

local Mastery = {
	HOLES = 9, -- of a course
}

-- Strokes of the bold line. Holes the solver has not seen yet ask for one below par.
function Mastery.target(hole: Hole): number
	local solver = hole.solver
	if solver and solver.ace then
		return 1
	elseif solver and type(solver.best) == "number" then
		return math.max(solver.best, 1)
	end
	return math.max(hole.par - 1, 1)
end

local function split(id: string): (string?, number)
	local course, index = string.match(id, "^(.+)_(%d+)$")
	return course, tonumber(index) or 0
end

function Mastery.has(profile: Holder, id: string): boolean
	local course, index = split(id)
	local bits = if course and profile.stamps then profile.stamps[course] else nil
	return bits ~= nil and bit32.btest(bits, bit32.lshift(1, index - 1))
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
	local course, index = split(id)
	if not course or index < 1 or index > Mastery.HOLES or Mastery.has(profile, id) then
		return false
	end
	local stamps = profile.stamps or {}
	stamps[course] = bit32.bor(stamps[course] or 0, bit32.lshift(1, index - 1))
	profile.stamps = stamps
	return true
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

-- A run as one short text, about 40 characters for every hit.
function Mastery.pack(run: Run): string
	local fields = { tostring(run.pull) }
	for _, hit in run.hits do
		local pos = hit.pos
		table.insert(
			fields,
			string.format(
				"%d,%d,%d,%.3f,%.3f,%.3f,%d",
				hit.tick,
				hit.yaw,
				hit.power,
				pos.X,
				pos.Y,
				pos.Z,
				hit.stance
			)
		)
	end
	return table.concat(fields, "|")
end

-- Nil for anything that is not a run.
function Mastery.unpack(text: unknown): Run?
	if type(text) ~= "string" then
		return nil
	end
	local fields = string.split(text, "|")
	local pull = tonumber(table.remove(fields, 1))
	local hits: { Hit } = {}
	for _, field in fields do
		local n: { number } = {}
		for index, part in string.split(field, ",") do
			n[index] = tonumber(part) or 0 / 0
		end
		for index = 1, 7 do
			if not n[index] or n[index] ~= n[index] then
				return nil
			end
		end
		table.insert(hits, {
			tick = n[1],
			yaw = n[2],
			power = n[3],
			pos = Vector3.new(n[4], n[5], n[6]),
			stance = n[7],
		})
	end
	return if pull and #hits > 0 then { pull = pull, hits = hits } else nil
end

return Mastery
