--!strict
--[[
	Plays bursts of particles. Emitters are expensive to make and cheap to use, so every effect keeps a few rigs (an
	attachment with one emitter per layer) and a burst only moves one of them and calls Emit.

	Changing an emitter also changes the particles it has already given off. Therefore a rig that is still in the air is
	not painted in another colour while there is a free one.
]]

local Emitters = require(script.Parent.Emitters)
local Quality = require(script.Parent.Parent.Quality)

type Rig = {
	at: Attachment,
	emitters: { ParticleEmitter },
	tint: Color3,
	scale: number,
	born: number, -- the frame it was made in: the engine may lose particles of an emitter it has not seen yet
	frame: number, -- when it was used the last time; one rig cannot be in two places in the same frame
	due: number, -- how many of its bursts are still to come: until then it stays where it is
	busyUntil: number,
}
type Set = { recipe: Emitters.Recipe, tinted: boolean, life: number, rigs: { Rig } }

local RIGS = 10 -- per effect; when all are in the air, the one that was used first is taken
local SCALES = { 0.6, 1, 1.6, 2.4 } -- built sizes: an emitter that is resized would resize its old particles, too
local SHARE = { 0.34, 0.7, 1 } -- of the particles, by quality level
local MOST = { 260, 600, 1200 } -- bursts get thin when there are more particles than this
local FRESH = 1 / 30 -- a new rig waits this long, and at least until the next frame, however slow the device is
local WHITE = Color3.new(1, 1, 1)
local UP = Vector3.yAxis

local Bursts = {
	calm = false, -- fewer particles, no flashes
}

local recipes: { [string]: Emitters.Recipe } = {}
local sets: { [string]: Set } = {}

-- Bursts that are due later, in no order.
local waitingRig: { Rig } = {}
local waitingEmitter: { ParticleEmitter } = {}
local waitingCount: { number } = {}
local waitingTime: { number } = {}

-- How many particles are in the air, about: groups of them with the time when they are gone.
local groupCount: { number } = {}
local groupEnd: { number } = {}
local alive = 0
local frame = 1

function Bursts.add(list: { [string]: Emitters.Recipe })
	for name, recipe in list do
		recipes[name] = recipe
	end
end

function Bursts.has(name: string): boolean
	return recipes[name] ~= nil
end

local function setOf(name: string, step: number): Set?
	local recipe = recipes[name]
	if not recipe then
		return nil
	end
	local key = `{name} {step}`
	local set = sets[key]
	if not set then
		local tinted, life = false, 0
		for _, layer in recipe do
			tinted = tinted or Emitters.tinted(layer)
			local last = (layer.delay or 0) + (layer.gap or 0) * (layer.count or 0)
			life = math.max(life, layer.life[2] + last)
		end
		set = { recipe = recipe, tinted = tinted, life = life, rigs = {} }
		sets[key] = set
	end
	return set
end

local function newRig(set: Set, scale: number, tint: Color3): Rig
	local at = Instance.new("Attachment")
	at.Name = "Burst"
	local emitters = {}
	for index, layer in set.recipe do
		local emitter = Emitters.new(layer, scale, tint)
		emitter.Parent = at
		emitters[index] = emitter
	end
	-- Attachments of the terrain are the cheapest place for something that has no part of its own.
	at.Parent = workspace.Terrain
	local rig: Rig = {
		at = at,
		emitters = emitters,
		tint = tint,
		scale = scale,
		born = frame,
		frame = 0,
		due = 0,
		busyUntil = 0,
	}
	table.insert(set.rigs, rig)
	return rig
end

local function rigFor(set: Set, scale: number, tint: Color3, now: number): Rig
	local free: Rig?, oldest: Rig? = nil, nil
	for _, rig in set.rigs do
		if rig.frame ~= frame and rig.due == 0 then
			if rig.busyUntil <= now or rig.tint == tint then
				if rig.tint == tint then
					return rig
				end
				free = free or rig
			end
			if not oldest or rig.frame < oldest.frame then
				oldest = rig
			end
		end
	end
	local chosen = free or if #set.rigs >= RIGS then oldest else nil
	if not chosen then
		return newRig(set, scale, tint)
	end
	chosen.tint = tint
	for index, layer in set.recipe do
		if Emitters.tinted(layer) then
			Emitters.paint(chosen.emitters[index], layer, tint)
		end
	end
	return chosen
end

-- Bursts.update moves on to the next number while the frame goes on, so a new rig is seen from the second number on.
local function isSeen(rig: Rig): boolean
	return frame >= rig.born + 2
end

local function later(rig: Rig, emitter: ParticleEmitter, count: number, time: number)
	rig.due += 1
	table.insert(waitingRig, rig)
	table.insert(waitingEmitter, emitter)
	table.insert(waitingCount, count)
	table.insert(waitingTime, time)
end

local function nearestScale(scale: number): number
	local best = 1
	for step, size in SCALES do
		if math.abs(size - scale) < math.abs(SCALES[best] - scale) then
			best = step
		end
	end
	return best
end

-- The frame at `position` whose up is `up`.
function Bursts.frame(position: Vector3, up: Vector3): CFrame
	local right = (if math.abs(up.Y) > 0.99 then Vector3.zAxis else Vector3.yAxis):Cross(up).Unit
	return CFrame.fromMatrix(position, right, up)
end

--[[
	up: the way it blows (default: up). amount 0 to 1: how many of the particles; single pictures such as rings always
	come. scale: how big, rounded to the sizes that exist.
]]
function Bursts.play(
	name: string,
	position: Vector3,
	up: Vector3?,
	tint: Color3?,
	amount: number?,
	scale: number?
)
	local step = nearestScale(scale or 1)
	local set = setOf(name, step)
	if not set then
		return
	end
	local now = os.clock()
	local size = SCALES[step]
	local rig = rigFor(set, size, if set.tinted then tint or WHITE else WHITE, now)
	rig.frame, rig.busyUntil = frame, now + set.life
	local direction = if up and up.Magnitude > 0.001 then up.Unit else UP
	rig.at.WorldCFrame = Bursts.frame(position, direction)
	local start = if isSeen(rig) then 0 else FRESH

	local level = Quality.level
	local share = SHARE[level] * (amount or 1) * (if Bursts.calm then 0.5 else 1)
	if alive > MOST[level] then
		share *= 0.4
	end
	local sent = 0
	for index, layer in set.recipe do
		if layer.flash and Bursts.calm then
			continue
		end
		local wanted = layer.count or 1
		local count = if wanted > 2 then math.max(math.round(wanted * share), 1) else wanted
		local delay, gap = start + (layer.delay or 0), layer.gap
		if gap then
			for number = 0, count - 1 do
				later(rig, rig.emitters[index], 1, now + delay + number * gap)
			end
		elseif delay > 0 then
			later(rig, rig.emitters[index], count, now + delay)
		else
			rig.emitters[index]:Emit(count)
		end
		sent += count
	end
	alive += sent
	table.insert(groupCount, sent)
	table.insert(groupEnd, now + set.life * 0.8)
end

-- Builds a rig ahead of time, so that the first bounce of a hole does not cost more than the others.
function Bursts.prepare(name: string)
	local set = setOf(name, nearestScale(1))
	if set and #set.rigs == 0 then
		newRig(set, 1, WHITE)
	end
end

-- Emitters keep the picture they were made with. When others are to be used, new ones are made; what is in the air may come
-- down first.
function Bursts.changePictures()
	for _, set in sets do
		task.delay(set.life + 1, function()
			for _, rig in set.rigs do
				rig.at:Destroy()
			end
		end)
	end
	table.clear(sets)
end

local function removeAt(list: { any }, index: number)
	list[index] = list[#list]
	list[#list] = nil
end

-- Once per frame.
function Bursts.update()
	frame += 1
	local now = os.clock()
	for index = #waitingTime, 1, -1 do
		local rig = waitingRig[index]
		if waitingTime[index] <= now and isSeen(rig) then
			waitingEmitter[index]:Emit(waitingCount[index])
			rig.due -= 1
			removeAt(waitingRig, index)
			removeAt(waitingEmitter, index)
			removeAt(waitingCount, index)
			removeAt(waitingTime, index)
		end
	end
	for index = #groupEnd, 1, -1 do
		if groupEnd[index] <= now then
			alive -= groupCount[index]
			removeAt(groupCount, index)
			removeAt(groupEnd, index)
		end
	end
end

-- About how many particles are in the air.
function Bursts.alive(): number
	return alive
end

-- Forgets what was still to come, for example when the hole closes.
function Bursts.clear()
	for _, rig in waitingRig do
		rig.due = 0
	end
	table.clear(waitingRig)
	table.clear(waitingEmitter)
	table.clear(waitingCount)
	table.clear(waitingTime)
end

return Bursts
