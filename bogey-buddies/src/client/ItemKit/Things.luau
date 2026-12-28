--!strict
--[[
	The boxes and goo puddles on the lane, as the server lists them in ReplicatedStorage.Match.Field (the server's
	Items/Field explains the attributes). A box that the own ball touches goes away at once; when the server sees it
	differently, it is back a moment later.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Toy = require(script.Parent.Toy)
local others = require(script.Parent.Parent.UI.Others)

export type Thing = {
	record: Configuration,
	kind: string,
	pos: Vector3, -- in the world, on the floor
	frame: CFrame, -- goo: how it lies
	toy: Toy.Toy?,
	open: boolean,
	hidden: number, -- a guess: gone until this time
	grown: number, -- 0 to 1
	shake: number, -- goo: 1 = somebody just rolled in, fades
	phase: number,
}

local BOX_HEIGHT, BOB = 1.35, 0.2
local BOX_REACH = 1.7
local GROW, SHRINK = 0.4, 0.14 -- seconds
local TRUST = 1.3

local Things = {}

local things: { Thing } = {}
local field: Instance? = nil

local function size(thing: Thing, dt: number): number
	local wanted = thing.open and os.clock() >= thing.hidden
	thing.grown = math.clamp(thing.grown + (if wanted then dt / GROW else -dt / SHRINK), 0, 1)
	return if wanted then Toy.pop(thing.grown) else thing.grown
end

local function drawBox(thing: Thing, toy: Toy.Toy, grown: number, time: number, calm: boolean)
	local wave = if calm then 0 else math.sin(time * 2.1 + thing.phase)
	local frame = CFrame.new(thing.pos + Vector3.new(0, BOX_HEIGHT + wave * BOB, 0))
		* CFrame.Angles(0, time * 0.9 + thing.phase, wave * 0.07)
	Toy.place(toy, frame, grown, grown)
end

local function drawGoo(thing: Thing, toy: Toy.Toy, grown: number, time: number, dt: number, calm: boolean)
	thing.shake = math.max(thing.shake - dt * 1.6, 0)
	local quiver = if calm then 0 else math.sin(time * 26) * thing.shake * 0.14
	Toy.place(toy, thing.frame, grown * (1 + quiver), grown * (1 - quiver * 2 + thing.shake * 0.8))
end

function Things.update(dt: number, time: number, calm: boolean)
	for index = #things, 1, -1 do
		local thing = things[index]
		local grown = size(thing, dt)
		if grown <= 0 then
			if thing.toy then
				Toy.give(thing.toy)
				thing.toy = nil
			end
			if not thing.record.Parent then
				table.remove(things, index)
			end
			continue
		end
		local toy = thing.toy
		if not toy then
			toy = Toy.take(if thing.kind == "Box" then "item_box" else "goo_puddle")
			thing.toy = toy
		end
		if thing.kind == "Box" then
			drawBox(thing, toy :: Toy.Toy, grown, time, calm)
		else
			drawGoo(thing, toy :: Toy.Toy, grown, time, dt, calm)
		end
	end
end

-- The box a ball at `pos` (in the world) touches now, if any.
function Things.boxAt(pos: Vector3): Thing?
	for _, thing in things do
		if thing.kind == "Box" and thing.open and os.clock() >= thing.hidden then
			local way = pos - thing.pos
			if way.X * way.X + way.Z * way.Z < BOX_REACH * BOX_REACH and math.abs(way.Y) < 2.4 then
				return thing
			end
		end
	end
	return nil
end

function Things.hide(thing: Thing)
	thing.hidden = os.clock() + TRUST
end

-- Somebody rolled into the puddle at `pos` (in the world).
function Things.shake(pos: Vector3)
	for _, thing in things do
		if thing.kind == "Goo" and (thing.pos - pos).Magnitude < 0.5 then
			thing.shake = 1
		end
	end
end

local function add(record: Configuration, origin: Vector3)
	local kind, pos = record:GetAttribute("Kind") :: string?, record:GetAttribute("Pos") :: Vector3?
	if not kind or not pos then
		return
	end
	local up = record:GetAttribute("Up") :: Vector3? or Vector3.yAxis
	local phase = (pos.X * 1.7 + pos.Z * 2.3) % 6.28
	local side = up:Cross(Vector3.new(math.sin(phase), 0, math.cos(phase))).Unit
	local thing: Thing = {
		record = record,
		kind = kind,
		pos = origin + pos,
		frame = CFrame.fromMatrix(origin + pos, side, up),
		toy = nil,
		open = record:GetAttribute("Open") ~= false,
		hidden = 0,
		grown = 0,
		shake = 0,
		phase = phase,
	}
	table.insert(things, thing)
	local source = record :: Instance
	source:GetAttributeChangedSignal("Open"):Connect(function()
		local back = not thing.open
		thing.open = record:GetAttribute("Open") ~= false
		thing.hidden = 0
		local sounds = others("Sounds")
		if sounds and back and thing.open then
			sounds.play("item_spawn", { at = thing.pos })
		end
	end)
	source.AncestryChanged:Connect(function()
		thing.open = record.Parent ~= nil
	end)
end

function Things.clear()
	for _, thing in things do
		if thing.toy then
			Toy.give(thing.toy)
		end
	end
	table.clear(things)
end

--[[
	Shows what lies on this hole and what will still come. Server and clients change holes at slightly different
	moments; a list that belongs to another hole is left alone until it is ours.
]]
function Things.open(serial: number, origin: Vector3)
	Things.clear()
	if field and field:GetAttribute("Serial") == serial then
		for _, record in field:GetChildren() do
			add(record :: Configuration, origin)
		end
	end
end

-- Calls `changed` when the list was made for another hole.
function Things.start(changed: () -> (), current: () -> (number?, Vector3))
	local list: Instance = ReplicatedStorage:WaitForChild("Match"):WaitForChild("Field")
	field = list
	list:GetAttributeChangedSignal("Serial"):Connect(changed)
	list.ChildAdded:Connect(function(record: Instance)
		local serial, origin = current()
		if serial and list:GetAttribute("Serial") == serial then
			for _, thing in things do
				if thing.record == record then
					return
				end
			end
			add(record :: Configuration, origin)
		end
	end)
end

return Things
