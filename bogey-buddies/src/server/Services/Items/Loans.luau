--!strict
--[[
	Party items change a ball only for a while. Whatever they set on a ball is written down here as a loan and is given
	back by itself: after some time, when the ball lies still again, or when its racer has finished the hole.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Balls = require(script.Parent.Parent.Balls)
local PhysicsConfig = require(Shared.Physics.PhysicsConfig)
local Racers = require(script.Parent.Parent.Racers)

type Racer = Racers.Racer

type Loan = {
	racer: Racer,
	field: string, -- of the ball
	ends: number, -- clock at which it is over at the latest
	untilRest: boolean, -- over when the ball lies still again after it has moved
	moved: boolean,
	strokes: number, -- of the racer when it began
	slow: number, -- ticks spent rolling on the spot
	clock: number, -- of the last look
}

-- A pulled ball that leans against a wall never lies still by itself. After this long on the spot it may rest.
local STUCK_SPEED, STUCK_TICKS = 1.2, 0.7 * PhysicsConfig.TICK_RATE

local Loans = {}

local loans: { Loan } = {}

local function usual(racer: Racer, field: string): number
	if field == "cupPull" then
		return Balls.usualPull(racer)
	end
	return if field == "grip" then 1 else 0
end

local function find(racer: Racer, field: string): number?
	for index, loan in loans do
		if loan.racer == racer and loan.field == field then
			return index
		end
	end
	return nil
end

-- Sets a field of a ball. `seconds`: 0 = no time limit.
function Loans.lend(racer: Racer, field: string, value: number, seconds: number, untilRest: boolean)
	local hole = Balls.hole
	if not hole then
		return
	end
	local index = find(racer, field)
	if index then
		table.remove(loans, index)
	end
	local clock = hole.server.sim.clock
	table.insert(loans, {
		racer = racer,
		field = field,
		ends = if seconds > 0 then clock + seconds * PhysicsConfig.TICK_RATE else math.huge,
		untilRest = untilRest,
		moved = false,
		strokes = racer.strokes,
		slow = 0,
		clock = clock,
	})
	Balls.act(racer, "Set", { field = field, value = value })
end

function Loans.has(racer: Racer, field: string): boolean
	return find(racer, field) ~= nil
end

-- All loans end with the hole, and so do its balls.
function Loans.clear()
	table.clear(loans)
end

local function over(loan: Loan, ball: any, clock: number): boolean
	local racer = loan.racer
	if clock == loan.clock then
		return false -- the ball gets its new property with the next tick
	elseif
		racer.status ~= "Playing"
		or clock >= loan.ends
		or ball[loan.field] == usual(racer, loan.field)
	then
		return true
	elseif not loan.untilRest then
		return false
	elseif ball.ready then
		-- A tiny shot of somebody far away can be over before the server has heard of it, so the strokes count, too.
		return loan.moved or racer.strokes > loan.strokes
	end
	loan.moved = true
	loan.slow = if ball.airTicks == 0 and ball.vel.Magnitude < STUCK_SPEED
		then loan.slow + clock - loan.clock
		else 0
	return loan.slow > STUCK_TICKS
end

-- Gives back what is over. Call it after every step of the simulation.
function Loans.step(clock: number)
	for index = #loans, 1, -1 do
		local loan = loans[index]
		local ball: any = Balls.of(loan.racer)
		if not ball then
			table.remove(loans, index)
		elseif over(loan, ball, clock) then
			table.remove(loans, index)
			local value = usual(loan.racer, loan.field)
			if ball[loan.field] ~= value then
				Balls.act(loan.racer, "Set", { field = loan.field, value = value })
			end
		else
			loan.clock = clock
		end
	end
end

return Loans
