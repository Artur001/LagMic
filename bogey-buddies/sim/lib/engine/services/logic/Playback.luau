--!strict
--[[
	Where a sound or animation is after some time has passed. Pure arithmetic on seconds, used for both,
	so that TimePosition, Looped, DidLoop and Ended behave the same everywhere.
]]

local Playback = {}

-- What is played: from "first" to "last"; repeats run from "loopFirst" to "loopLast".
export type Span = { first: number, last: number, loopFirst: number, loopLast: number }

local function overlap(min: number, max: number, first: number, last: number): (number, number)
	-- an empty range means "not used"
	if min == max then
		return first, last
	end
	return math.clamp(min, first, last), math.clamp(max, first, last)
end

function Playback.whole(length: number): Span
	return { first = 0, last = length, loopFirst = 0, loopLast = length }
end

-- PlaybackRegion trims the sound, LoopRegion chooses the repeated part inside of it.
function Playback.regions(
	length: number,
	playMin: number,
	playMax: number,
	loopMin: number,
	loopMax: number
): Span
	local first, last = overlap(playMin, playMax, 0, length)
	local loopFirst, loopLast = overlap(loopMin, loopMax, first, last)
	return { first = first, last = last, loopFirst = loopFirst, loopLast = loopLast }
end

--[[
	Moves a position on by dt seconds at the given speed.
	Returns the new position, how often it jumped back to the loop start, and whether it reached the
	end. Negative speed is only used by animations and runs back to the start.
]]
function Playback.advance(
	position: number,
	dt: number,
	speed: number,
	looped: boolean,
	span: Span
): (number, number, boolean)
	local moved = position + dt * speed
	if speed < 0 then
		if moved > span.first then
			return moved, 0, false
		elseif not looped then
			return span.first, 0, true
		end
		local length = span.last - span.first
		return span.last - (span.first - moved) % length, math.ceil((span.first - moved) / length), false
	end

	local finish = if looped then span.loopLast else span.last
	if moved < finish then
		return moved, 0, false
	elseif not looped then
		return finish, 0, true
	end
	local length = span.loopLast - span.loopFirst
	if length <= 0 then
		return finish, 0, true
	end
	local over = moved - finish
	return span.loopFirst + over % length, 1 + over // length, false
end

return Playback
