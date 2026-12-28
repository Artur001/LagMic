--!strict
--[[
	Party items as one sees and hears them: boxes and puddles on the lane, springs, wind, magnetic cups, and small bursts
	when a ball changes. ItemKit draws them. What sits on a ball itself (ice, bubble, odd shapes) belongs to Balls.

	The server's `Item` messages tell what somebody did just now: `item` is the id from Shared/Items, or "box" (picked one
	up) or "stuck" (rolled into goo). Everything that lasts is read from the balls and from Match.Field instead, so that
	somebody who joins in the middle sees the same as the others.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Art = require(script.Parent.Parent.Art)
local Balls = require(script.Parent.Balls)
local BallSim = require(Shared.Physics.BallSim)
local Chips = require(script.Parent.Parent.ItemKit.Chips)
local Config = require(Shared.Config)
local Frame = require(script.Parent.Parent.Frame)
local Holes = require(script.Parent.Holes)
local HoleSim = require(Shared.Netcode.HoleSim)
local ItemList = require(Shared.Items)
local Magnet = require(script.Parent.Parent.ItemKit.Magnet)
local Settings = require(script.Parent.Settings)
local Springs = require(script.Parent.Parent.ItemKit.Springs)
local State = require(script.Parent.State)
local Things = require(script.Parent.Parent.ItemKit.Things)
local Toy = require(script.Parent.Parent.ItemKit.Toy)
local Wind = require(script.Parent.Parent.ItemKit.Wind)

local Items = {}

local function colours(list: { string }): { Color3 }
	local result = {}
	for index, hex in list do
		result[index] = Color3.fromHex(hex)
	end
	return result
end

local BOX_CHIPS = colours({ "FFCA3A", "2E8296", "C8446C", "F4EBD9" })
local ICE_CHIPS = colours({ "BFE6FF", "F4F8FF", "8CCBEF" })
local SHAPE_CHIPS = colours({ "8CE05A", "FFD629", "FF8A5C", "C8A0FF" })
local BUBBLE_CHIPS = colours({ "D7F3FF", "F8F8F8" })
local GOO_CHIPS = colours({ "FF86CB", "E0559F", "FFD3EC" })

-- What is special about a ball, as a sum.
local FROZEN, SWAPPED, BUBBLED = 1, 2, 4

-- Controllers that may not be there. The items work without them.
local Sounds: any = nil
local Toasts: any = nil
local Camera: any = nil

local seen: { [number]: number } = {} -- by ball: what was special about it in the last frame
local pulled: { Vector3 } = {} -- balls that roll towards a magnetic cup
local guessed = 0 -- when we opened a box ourselves, before the server said so

local function sibling(name: string): any
	local module = script.Parent:FindFirstChild(name)
	if not module then
		return nil
	end
	local ok, result = pcall(require :: any, module)
	return if ok then result else nil -- the client's starter has already said why
end

local function sound(name: string, at: Vector3)
	if Sounds then
		Sounds.play(name, { at = at })
	end
end

local function toast(text: string, icon: string)
	if Toasts then
		Toasts.show(text, icon, "info")
	end
end

local function calm(): boolean
	return GuiService.ReducedMotionEnabled or Settings.get("reduceMotion") == true
end

-- What the balls tell --------------------------------------------------------

local function marksOf(ball: BallSim.Ball): number
	return (if ball.state == BallSim.FROZEN then FROZEN else 0)
		+ (if ball.wobble > 0 then SWAPPED else 0)
		+ (if ball.bubble > 0 then BUBBLED else 0)
end

local function onMarks(old: number, new: number, pos: Vector3)
	local changed = bit32.bxor(old, new)
	if bit32.btest(changed, FROZEN) then
		local frozen = bit32.btest(new, FROZEN)
		sound(if frozen then "freeze" else "unfreeze", pos)
		Chips.burst(pos, ICE_CHIPS, if frozen then 0.5 else 0.8)
	end
	if bit32.btest(changed, SWAPPED) then
		sound("shape_swap", pos)
		Chips.burst(pos, SHAPE_CHIPS, 0.7)
	end
	if bit32.btest(changed, BUBBLED) then
		if bit32.btest(new, BUBBLED) then
			sound("bubble_on", pos)
		else
			Chips.burst(pos, BUBBLE_CHIPS, 0.6)
		end
	end
end

local function openBox(pos: Vector3)
	sound("item_pick", pos)
	Chips.burst(pos + Vector3.new(0, 1.4, 0), BOX_CHIPS, 1)
end

-- Our own ball reached a box. The server will say the same in a moment, so why wait.
local function touchBoxes(ball: BallSim.Ball, pos: Vector3)
	if ball.state == BallSim.MOVING and not ball.ready and State.mine("Item") == "" then
		local box = Things.boxAt(pos)
		if box and State.mine("Status") == "Playing" then
			guessed = os.clock()
			Things.hide(box)
			openBox(box.pos)
		end
	end
end

local function watchBalls(hole: Holes.Hole): (boolean, number)
	local magnet, reach = false, 0
	table.clear(pulled)
	for id, track in hole.sim.tracks do
		local ball = track.ball
		if ball then
			local pos = hole.origin + track.pos
			local old, new = seen[id], marksOf(ball)
			if old ~= new then
				seen[id] = new
				if old then
					onMarks(old, new, pos)
				end
			end
			if ball.cupPull > Config.BIG_HELP_PULL and ball.state ~= BallSim.SUNK then
				magnet = true
				reach = math.max(reach, ball.cupPull)
				if ball.state == BallSim.MOVING then
					table.insert(pulled, pos - Vector3.new(0, ball.radius, 0))
				end
			end
			if id == hole.sim.me then
				touchBoxes(ball, pos)
			end
		end
	end
	return magnet, reach
end

local cup = CFrame.identity

local function update(dt: number)
	local hole = Holes.current
	if not hole then
		return
	end
	local time, still = os.clock(), calm()
	local magnet, reach = watchBalls(hole)
	Things.update(dt, time, still)
	Magnet.update(dt, time, cup, magnet, pulled, reach, still)
	Springs.update(dt)
	Chips.update(dt)
	Wind.update(dt, still)
	Toy.flush()
end

-- What the server tells --------------------------------------------------------

local function nameOf(id: unknown): string
	local record = if type(id) == "number" then State.record(id) else nil
	return record and record:GetAttribute("DisplayName") :: string? or "Somebody"
end

local function focus(hole: Holes.Hole): Vector3
	local id = hole.sim.me
	local pos = if id then Balls.position(id) else nil
	if not pos and Camera and Camera.watching then
		pos = Balls.position(Camera.watching)
	end
	return pos or cup.Position
end

local function blow(hole: Holes.Hole, payload: any)
	local item = ItemList.get("gust") :: ItemList.Item
	local centre = focus(hole)
	Wind.blow(centre, HoleSim.direction(payload.yaw or 0), item.seconds, calm())
	sound("gust", centre)
	local me = hole.sim.me
	local track = if me then hole.sim.tracks[me] else nil
	local ball = track and track.ball
	if ball and ball.state == BallSim.MOVING and payload.by ~= me then
		toast(`{nameOf(payload.by)} makes wind!`, "gust")
	end
end

local function onItem(payload: any)
	local hole = Holes.current
	if not hole or type(payload) ~= "table" then
		return
	end
	local me, kind = hole.sim.me, payload.item
	local place: Vector3 = hole.origin + (payload.pos or Vector3.zero)
	if kind == "box" then
		if payload.by ~= me or os.clock() - guessed > 1.5 then
			openBox(place)
		end
	elseif kind == "stuck" then
		Things.shake(place)
		sound("goo", place)
		Chips.burst(place, GOO_CHIPS, 0.6)
		if payload.target == me then
			toast(`You rolled into goo from {nameOf(payload.by)}`, "goo")
		end
	elseif kind == "spring" then
		Springs.jump(place - Vector3.new(0, 0.5, 0))
		sound("spring", place)
	elseif kind == "gust" then
		blow(hole, payload)
	elseif kind == "shape" and payload.target == me then
		toast(`{nameOf(payload.by)} swapped your ball for a wobbly shape!`, "shape")
	elseif kind == "magnet" or kind == "goo" then
		sound(kind, place)
	end
end

local function clear()
	Things.clear()
	Magnet.clear()
	Springs.clear()
	Chips.clear()
	Wind.clear()
	table.clear(seen)
end

local function open(hole: Holes.Hole)
	local up = hole.world.cupUp
	local side = up:Cross(Vector3.zAxis).Unit
	cup = CFrame.fromMatrix(hole.origin + hole.data.cupPos, side, up)
	Things.open(hole.serial, hole.origin)
end

function Items.start()
	Art.get() -- waits until the game has arrived; after that nothing here waits any more
	Sounds, Toasts, Camera = sibling("Sounds"), sibling("Toasts"), sibling("Camera")
	Toy.start()

	Holes.opened:connect(open)
	Holes.closed:connect(clear)
	State.racerRemoved:connect(function(record: State.Record)
		seen[State.idOf(record)] = nil
	end)
	State.told:connect(function(name: string, payload: any)
		if name == "Item" then
			onItem(payload)
		end
	end)
	Things.start(function()
		local hole = Holes.current
		if hole then
			Things.open(hole.serial, hole.origin)
		end
	end, function()
		local hole = Holes.current
		return hole and hole.serial, if hole then hole.origin else Vector3.zero
	end)
	if Holes.current then
		open(Holes.current)
	end
	Frame.on("Balls", update)
end

return Items
