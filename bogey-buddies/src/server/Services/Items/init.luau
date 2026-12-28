--!strict
--[[
	Party items (mode Party): who has which one, and what they do. Shared/Items describes them.

	Everybody has one pocket and starts each hole with something in it; boxes above the lane hold more. Items only ever push
	balls around through Balls.act, so all clients agree about every ball. House rules, so that nobody's hole is ruined:
	they never cost a stroke, never touch somebody who has not hit the first ball yet, leave the last studs before the cup
	alone, and after one has hit you, you have a few seconds of peace.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local BallSim = require(Shared.Physics.BallSim)
local Balls = require(script.Parent.Balls)
local Channel = require(script.Parent.Channel)
local Content = require(Shared.Content)
local Field = require(script.Field)
local ItemList = require(Shared.Items)
local Loans = require(script.Loans)
local Match = require(script.Parent.Match)
local PhysicsConfig = require(Shared.Physics.PhysicsConfig)
local Racers = require(script.Parent.Racers)
local Rescue = require(script.Rescue)
local Signal = require(Shared.Signal)
local Spots = require(script.Spots)

type Racer = Racers.Racer

local Items = {
	used = Signal.new(), -- (racer, id): it worked
}

local RATE = PhysicsConfig.TICK_RATE
local COOLDOWN = 0.6 * RATE
-- Around the cup nobody is teased.
local CUP_PEACE = 5
-- Seconds without another prank after one has hit.
local PEACE = 5

local HOP, HOP_FORWARD = 28, 13 -- studs/s; clears every rail
local MAGNET_REACH = 13
local WOBBLE = 24
local GOO_COUNT, GOO_GAP, GOO_FROM_TEE = 5, 4.5, 4
local GOO_GRIP, GOO_SECONDS = 2.2, 0.5
local GUST_PUSH, GUST_TIMES, GUST_PAUSE = 3.2, 3, 0.35 * RATE
local SPARE_PAUSE = 5 * RATE
local FAR = 3 -- strokes behind the best: from there on the last one only finds what helps

type Trail = { left: number, last: Vector3, moved: boolean, strokes: number }
type Gust = { by: Racer, yaw: number, ends: number, blown: { [Racer]: { count: number, next: number } } }

local random = Random.new()
local given: { [Racer]: number } = {} -- serial of the last hole they got an item for
local spare: { [Racer]: boolean } = {} -- gets a second one on this hole
local lastGift: { [Racer]: string } = {}
local lastUse: { [Racer]: number } = {}
local before: { [Racer]: Vector3 } = {} -- where the balls were at the last look
local peace: { [Racer]: number } = {} -- until this clock nobody plays a prank on them
local trails: { [Racer]: Trail } = {}
local swaps: { [Racer]: boolean } = {} -- get another shape as soon as they lie still
local bubbles: { [Racer]: number } = {} -- the clock at which they got a bubble
local gusts: { Gust } = {}

local function now(): number
	return if Balls.hole then Balls.hole.server.sim.clock else 0
end

local function pocket(racer: Racer): string
	return racer.record:GetAttribute("Item") :: string? or ""
end

local function cupDistance(pos: Vector3): number
	return if Balls.hole then (Balls.hole.world.cupPos - pos).Magnitude else 0
end

-- Pockets -------------------------------------------------------------------

-- How far behind somebody is: 0 leads, 1 is last.
local function behind(racer: Racer): number
	local place, count = racer.record:GetAttribute("Place") :: number? or 0, #Racers.list
	return if place > 0 and count > 1 then (place - 1) / (count - 1) else 0.5
end

-- Whether no other person stands worse, and somebody stands better.
local function isLast(racer: Racer): boolean
	local place = racer.record:GetAttribute("Place") :: number? or 0
	for _, other in Racers.list do
		if other.player and (other.record:GetAttribute("Place") :: number? or 0) > place then
			return false
		end
	end
	return place > 1
end

local function isFar(racer: Racer): boolean
	local best = math.huge
	for _, other in Racers.list do
		if (other.record:GetAttribute("Place") :: number? or 0) > 0 then
			best = math.min(best, other.record:GetAttribute("ToPar") :: number? or 0)
		end
	end
	return isLast(racer) and (racer.record:GetAttribute("ToPar") :: number? or 0) - best >= FAR
end

local function gift(racer: Racer): string
	local others, far = #Racers.list > 1, isFar(racer)
	if far and lastGift[racer] ~= "magnet" then
		return "magnet"
	end
	local ids, weights, total = {}, {}, 0
	for _, id in ItemList.ORDER do
		local item = ItemList.get(id) :: ItemList.Item
		if id ~= lastGift[racer] and (item.helpful or others and not far) then
			local weight = if item.helpful then 1 + 2 * behind(racer) else 1.1
			table.insert(ids, id)
			table.insert(weights, weight)
			total += weight
		end
	end
	local pick = random:NextNumber() * total
	for index, id in ids do
		pick -= weights[index]
		if pick <= 0 or index == #ids then
			return id
		end
	end
	return ItemList.ORDER[1]
end

local function fill(racer: Racer)
	if pocket(racer) == "" then
		local id = gift(racer)
		lastGift[racer] = id
		Racers.set(racer, "Item", id)
	end
end

local function emptyAll()
	for _, racer in Racers.list do
		if pocket(racer) ~= "" then
			Racers.set(racer, "Item", "")
		end
	end
end

-- What each item does ---------------------------------------------------------
-- Every one returns nil when it worked, or a friendly reason why not. Then the item stays in the pocket.

type Use = (racer: Racer, ball: BallSim.Ball, yaw: number, target: Racer?) -> string?

-- Somebody else who may be teased right now.
local function open(racer: Racer, by: Racer): boolean
	return racer ~= by
		and racer.status == "Playing"
		and racer.strokes > 0
		and now() >= (peace[racer] or 0)
		and Balls.of(racer) ~= nil
end

local function victim(by: Racer): Racer?
	local candidates: { Racer } = {}
	local leader: Racer?, best = nil, math.huge
	for _, racer in Racers.list do
		if open(racer, by) and not swaps[racer] and not Loans.has(racer, "wobble") then
			table.insert(candidates, racer)
			local place = racer.record:GetAttribute("Place") :: number? or 0
			if place > 0 and place < best then
				leader, best = racer, place
			end
		end
	end
	if #candidates == 0 then
		return nil
	end
	return if leader and random:NextNumber() < 0.6
		then leader
		else candidates[random:NextInteger(1, #candidates)]
end

local USES: { [string]: Use } = {
	spring = function(racer, ball, yaw)
		if racer.strokes == 0 then
			return "Hit your ball first, then hop!"
		elseif ball.state ~= BallSim.REST and ball.state ~= BallSim.MOVING then
			return "Your ball cannot hop right now"
		end
		-- A ball that lies still would only hop on the spot, so it hops to where its owner looks.
		local still = ball.ready
		Balls.act(racer, "Hop", { power = HOP })
		if still then
			Balls.act(racer, "Push", { yaw = yaw, power = HOP_FORWARD })
		end
		return nil
	end,

	ice = function(racer, ball)
		if ball.state ~= BallSim.MOVING or ball.ready or ball.overCup then
			return "Use Ice Lock while your ball rolls"
		end
		Balls.act(racer, "Freeze")
		return nil
	end,

	magnet = function(racer)
		Loans.lend(racer, "cupPull", MAGNET_REACH, 0, true)
		return nil
	end,

	bubble = function(racer, ball)
		if ball.bubble > 0 then
			return "Your ball already has a bubble"
		end
		Loans.lend(racer, "bubble", 1, 0, false)
		bubbles[racer] = now()
		return nil
	end,

	goo = function(racer, ball)
		trails[racer] = { left = GOO_COUNT, last = ball.pos, moved = false, strokes = racer.strokes }
		return nil
	end,

	shape = function(_, _, _, target)
		if not target then
			return "Nobody to swap right now"
		end
		swaps[target] = true
		return nil
	end,

	gust = function(racer, _, yaw)
		local item = ItemList.get("gust") :: ItemList.Item
		local wind: Gust = { by = racer, yaw = yaw, ends = now() + item.seconds * RATE, blown = {} }
		table.insert(gusts, wind)
		return nil
	end,
}

--[[
	Uses what a racer has in the pocket; `yaw` is where they look, as in HoleSim.packYaw. Returns whether it worked, and
	otherwise a reason to show, if there is one.
]]
function Items.use(racer: Racer, yaw: number): (boolean, string?)
	local item, ball = ItemList.get(pocket(racer)), Balls.of(racer)
	if
		not item
		or not ball
		or Match.phase() ~= "Play"
		or racer.status ~= "Playing"
		or not Match.mode().items
	then
		return false, nil
	elseif ball.state == BallSim.SUNK or now() < (lastUse[racer] or 0) + COOLDOWN then
		return false, nil
	end
	local pos = ball.pos
	local target = if item.target == "Leader" then victim(racer) else nil
	local reason = USES[item.id](racer, ball, yaw, target)
	if reason then
		return false, reason
	end
	lastUse[racer] = now()
	Racers.set(racer, "Item", "")
	Items.used:fire(racer, item.id)
	Channel.tellAll(
		"Item",
		{ item = item.id, by = racer.id, target = target and target.id, pos = pos, yaw = yaw }
	)
	return true, nil
end

-- What goes on while balls roll -----------------------------------------------

local function dropGoo(racer: Racer, ball: BallSim.Ball, clock: number)
	local trail = trails[racer]
	if ball.ready then
		if trail.moved or racer.strokes > trail.strokes then
			trails[racer] = nil
		else
			trail.last = ball.pos
		end
		return
	end
	trail.moved = true
	local hole = Balls.hole :: Balls.Hole
	if
		ball.state == BallSim.MOVING
		and ball.airTicks == 0
		and not ball.riding
		and (ball.pos - trail.last).Magnitude >= GOO_GAP
		and (ball.pos - hole.data.tee).Magnitude > GOO_FROM_TEE
		and cupDistance(ball.pos) > CUP_PEACE + 1.5
	then
		local item = ItemList.get("goo") :: ItemList.Item
		trail.last = ball.pos
		trail.left -= 1
		local floor = ball.pos - ball.groundNormal * ball.radius
		Field.addGoo(floor, ball.groundNormal, racer.id, clock + item.seconds * RATE)
		if trail.left == 0 then
			trails[racer] = nil
		end
	end
end

local function rollThroughGoo(racer: Racer, ball: BallSim.Ball, from: Vector3, clock: number)
	if ball.airTicks > 0 or clock < (peace[racer] or 0) then
		return
	end
	local goo = Field.inGoo(from, ball.pos, racer.id)
	if goo then
		peace[racer] = clock + PEACE * RATE
		Loans.lend(racer, "grip", GOO_GRIP, GOO_SECONDS, false)
		Channel.tellAll("Item", { item = "stuck", by = goo.by, target = racer.id, pos = goo.pos })
	end
end

local function blow(gust: Gust, clock: number)
	for _, racer in Racers.list do
		local ball, blown = Balls.of(racer), gust.blown[racer]
		if not ball or ball.state ~= BallSim.MOVING or ball.ready or cupDistance(ball.pos) <= CUP_PEACE then
			continue
		end
		if not blown and open(racer, gust.by) then
			blown = { count = 0, next = clock }
			gust.blown[racer] = blown
			peace[racer] = clock + PEACE * RATE
		end
		if blown and blown.count < GUST_TIMES and clock >= blown.next then
			blown.count += 1
			blown.next = clock + GUST_PAUSE
			Balls.act(racer, "Push", { yaw = gust.yaw, power = GUST_PUSH })
		end
	end
end

local function swapShape(racer: Racer, ball: BallSim.Ball, clock: number)
	if ball.ready then
		local item = ItemList.get("shape") :: ItemList.Item
		swaps[racer] = nil
		peace[racer] = clock + PEACE * RATE
		Loans.lend(racer, "wobble", WOBBLE, item.seconds, true)
	end
end

local function forget(racer: Racer)
	before[racer], trails[racer], swaps[racer], bubbles[racer] = nil, nil, nil, nil
	peace[racer], lastUse[racer], spare[racer] = nil, nil, nil
end

local function watch(racer: Racer, serial: number, clock: number)
	local ball = Balls.of(racer)
	if racer.status ~= "Playing" or not ball then
		trails[racer], swaps[racer], before[racer], bubbles[racer] = nil, nil, nil, nil
		return
	end
	if given[racer] ~= serial then
		given[racer] = serial
		fill(racer)
		-- Whoever is last gets a second one a while after the first.
		spare[racer] = if racer.player and isLast(racer) then true else nil
	elseif spare[racer] and pocket(racer) == "" and clock >= (lastUse[racer] or 0) + SPARE_PAUSE then
		spare[racer] = nil
		fill(racer)
		Channel.tellAll("Item", { item = "box", by = racer.id, pos = ball.pos })
	end
	local pos = ball.pos
	local from = before[racer] or pos
	before[racer] = pos
	if (pos - from).Magnitude > 12 then
		from = pos -- a portal, a cannon, or back to the last place
	end
	if ball.state == BallSim.MOVING and not ball.ready then
		if pocket(racer) == "" then
			local box = Field.boxTouched(from, pos)
			if box then
				Field.take(box, clock)
				fill(racer)
				Channel.tellAll("Item", { item = "box", by = racer.id, pos = box.pos })
			end
		end
		rollThroughGoo(racer, ball, from, clock)
	end
	if trails[racer] then
		dropGoo(racer, ball, clock)
	end
	if swaps[racer] then
		swapShape(racer, ball, clock)
	end
	if bubbles[racer] and clock > bubbles[racer] and ball.bubble == 0 then
		bubbles[racer] = nil
		Rescue.start(racer, ball, Content.hole((Balls.hole :: Balls.Hole).id).path)
	end
end

local function step(clock: number)
	local hole = Balls.hole
	if not hole or not Match.mode().items or Match.phase() ~= "Play" then
		return
	end
	for _, racer in Racers.list do
		watch(racer, hole.serial, clock)
	end
	for index = #gusts, 1, -1 do
		if clock >= gusts[index].ends then
			table.remove(gusts, index)
		else
			blow(gusts[index], clock)
		end
	end
	Field.step(clock)
	Loans.step(clock)
	Rescue.step()
end

local function openHole(hole: Balls.Hole)
	Loans.clear()
	Rescue.clear()
	Field.clear(hole.serial)
	table.clear(gusts)
	for _, list in { before, trails, swaps, bubbles, peace, lastUse } :: { any } do
		table.clear(list)
	end
	local path = Content.hole(hole.id).path
	if Match.mode().items and path then
		for _, pos in
			Spots.find(hole.world, path, function()
				return random:NextNumber()
			end)
		do
			Field.addBox(pos)
		end
	end
end

local function useItem(player: Player, yaw: unknown)
	local racer = Racers.of(player)
	if not racer or type(yaw) ~= "number" or yaw ~= yaw or yaw < 0 or yaw > 65535 then
		return
	end
	Racers.touch(racer)
	local _, reason = Items.use(racer, math.floor(yaw))
	if reason then
		local item = ItemList.get(pocket(racer))
		Channel.tell(player, "Toast", { text = reason, icon = item and item.icon, tone = "info" })
	end
end

function Items.init()
	Field.init()
	Channel.onAction("UseItem", useItem)
	Match.matchStarted:connect(emptyAll)
	Match.holeStarted:connect(function(_, hole: Balls.Hole)
		openHole(hole)
	end)
	Racers.removed:connect(function(racer: Racer)
		forget(racer)
		given[racer], lastGift[racer] = nil, nil
	end)
	Balls.stepped:connect(step)
end

return Items
