--!native
--!strict
--[[
	How moving obstacles move: a pure function of time, so nobody has to send positions.
	The server, every client's physics and every client's visuals ask the same question
	("where is this at time t?") and get the same answer.
]]

local HoleData = require(script.Parent.HoleData)

local SPIN = HoleData.MOVE_SPIN
local SWING = HoleData.MOVE_SWING
local FLOW = HoleData.MOVE_FLOW
local TAU = 2 * math.pi
local ZERO = Vector3.zero

local Motion = {}

-- Returns the offset from the rest position, the angle around the axis, and the linear and
-- angular velocity (radians per second) at that moment.
function Motion.sample(m: HoleData.MoverData, time: number): (Vector3, number, Vector3, Vector3)
	local rate = 1 / m.period
	local cycle = time * rate + m.phase
	cycle -= math.floor(cycle)

	if m.kind == SPIN then
		return ZERO, cycle * TAU, ZERO, m.axis * (TAU * rate)
	elseif m.kind == SWING then
		local angle = cycle * TAU
		return ZERO, m.amount * math.sin(angle), ZERO, m.axis * (m.amount * math.cos(angle) * TAU * rate)
	elseif m.kind == FLOW then
		-- Steady travel, then back to the start at once: belts, and trains that vanish in a tunnel.
		return m.axis * cycle, 0, m.axis * rate, ZERO
	end

	-- Slide: wait, glide to the far end, wait, glide back.
	local wait = m.dwell * 0.5
	local move = 0.5 - wait
	local position, slope
	if cycle < wait then
		position, slope = 0, 0
	elseif cycle < 0.5 then
		local u = (cycle - wait) / move
		position = 0.5 - 0.5 * math.cos(math.pi * u)
		slope = 0.5 * math.pi * math.sin(math.pi * u) / move
	elseif cycle < 0.5 + wait then
		position, slope = 1, 0
	else
		local u = (cycle - 0.5 - wait) / move
		position = 0.5 + 0.5 * math.cos(math.pi * u)
		slope = -0.5 * math.pi * math.sin(math.pi * u) / move
	end
	return m.axis * position, 0, m.axis * (slope * rate), ZERO
end

return Motion
