--!strict
--[[
	Plays the recipes of TrailRecipes behind a ball.

	Everything hangs on the ball's carrier: an invisible part that follows the ball without rolling and looks where the
	ball goes. Call Trails.step in every frame in which the ball moves or Trails.busy says that there is something to do.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Quality = require(script.Parent.Parent.Quality)
local Recipes = require(script.Parent.TrailRecipes)
local Sprites = require(script.Parent.Sprites)
local Values = require(script.Parent.Parent.World.Values)

type Band = { recipe: Recipes.Band, trail: Trail, left: Attachment, right: Attachment }
type Flock = { emitters: { ParticleEmitter }, perStud: number, due: number, turn: number }
type Print = { parts: { BasePart }, frames: { CFrame }, base: CFrame, age: number, used: boolean }

export type BallTrail = {
	bands: { Band },
	flocks: { Flock },
	holders: { Attachment },
	stamp: Recipes.Stamp?,
	prints: { Print },
	nextPrint: number,
	due: number, -- studs until the next stamp
	busy: boolean, -- stamps are still on the ground
	pause: number, -- frames until the bands are on again after the ball jumped
	lastJump: number,
	palette: { Color3 },
}

-- What a trail has to know about its ball. The caller fills the same table for every ball.
export type Step = {
	dt: number,
	time: number,
	travelled: number, -- studs since the last frame
	grounded: boolean,
	floor: Vector3, -- where the ball touches the ground
	normal: Vector3,
	heading: Vector3,
	scale: number, -- 1 for a ball of the usual size
}

local TAU = 2 * math.pi
local AMOUNT = { 0.35, 0.7, 1 } -- of particles, by quality
local MOST_AT_ONCE = 5
local SINK_TIME, SINK_DEPTH = 0.35, 0.12
local JUMP_EVERY = 0.15 -- seconds; faster would flicker
local PARKED = CFrame.new(0, 3000, 0) -- out of everybody's sight

local FLUTTER = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.2, 1.2),
	NumberSequenceKeypoint.new(0.4, -0.4),
	NumberSequenceKeypoint.new(0.6, 1.3),
	NumberSequenceKeypoint.new(0.8, -0.4),
	NumberSequenceKeypoint.new(1, 0.6),
})

local Trails = {}

local function gradient(palette: { Color3 }, numbers: { number }): ColorSequence
	if #numbers == 1 then
		return ColorSequence.new(palette[numbers[1]])
	end
	local keys = {}
	for index, number in numbers do
		keys[index] = ColorSequenceKeypoint.new((index - 1) / (#numbers - 1), palette[number])
	end
	return ColorSequence.new(keys)
end

local function holder(self: BallTrail, carrier: BasePart, position: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Position = position
	attachment.Parent = carrier
	table.insert(self.holders, attachment)
	return attachment
end

local function addBand(self: BallTrail, recipe: Recipes.Band, carrier: BasePart)
	local middle = Vector3.new(recipe.x or 0, recipe.y or 0, 0)
	local half = if recipe.stands
		then Vector3.new(0, recipe.width / 2, 0)
		else Vector3.new(recipe.width / 2, 0, 0)
	local left, right = holder(self, carrier, middle - half), holder(self, carrier, middle + half)
	local trail = Instance.new("Trail")
	trail.Attachment0 = left
	trail.Attachment1 = right
	trail.Color = gradient(self.palette, recipe.colours)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, recipe.clear or 0),
		NumberSequenceKeypoint.new(0.4, (recipe.clear or 0) * 0.8 + 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new(1, recipe.taper or 1)
	trail.Lifetime = recipe.life
	trail.MaxLength = recipe.longest or 0
	trail.MinLength = 0.1
	trail.FaceCamera = not recipe.flat and not recipe.stands
	trail.LightEmission = recipe.glow or 0
	trail.LightInfluence = if recipe.glow then 0 else 0.4
	trail.Parent = carrier
	table.insert(self.bands, { recipe = recipe, trail = trail, left = left, right = right })
end

local function addFlock(self: BallTrail, recipe: Recipes.Flock, carrier: BasePart)
	local texture, factor, emission = Sprites.get(recipe.sprite)
	local spread = recipe.spread or 180
	local turn = recipe.turn or 0
	local flock: Flock = { emitters = {}, perStud = recipe.perStud, due = 0, turn = 0 }
	local place = holder(self, carrier, Vector3.new(0, recipe.y or 0, 0))
	for index, colour in recipe.colours do
		local emitter = Instance.new("ParticleEmitter")
		emitter.Enabled = false -- only Emit
		emitter.Texture = texture
		emitter.Color = ColorSequence.new(self.palette[colour])
		emitter.Lifetime = NumberRange.new(recipe.life[1], recipe.life[2])
		emitter.Speed = NumberRange.new(recipe.speed[1], recipe.speed[2])
		emitter.Size = NumberSequence.new(recipe.size[1] * factor, recipe.size[2] * factor)
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, recipe.clear or 0),
			NumberSequenceKeypoint.new(0.65, recipe.clear or 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.SpreadAngle = Vector2.new(spread, spread)
		emitter.Acceleration = Vector3.new(0, recipe.up, 0)
		emitter.Drag = recipe.drag or 0
		emitter.Rotation = if recipe.upright then NumberRange.new(-15, 15) else NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-turn, turn)
		emitter.LightEmission = math.max(recipe.glow or 0, emission)
		emitter.LightInfluence = if recipe.glow then 0 else 0.4
		if recipe.flutter then
			emitter.Squash = FLUTTER
		end
		emitter.Parent = place
		flock.emitters[index] = emitter
	end
	table.insert(self.flocks, flock)
end

local function stampPart(row: { any }, colour: Color3, gloss: number): (BasePart, CFrame)
	local shape, x, y, z, length, height, width = table.unpack(row, 1, 7)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.SmoothPlastic
	part.Color = colour
	part.Reflectance = gloss
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	-- A cylinder's axis is its X: discs stand upright, threads lie along the way.
	if shape == "D" then
		part.Size = Vector3.new(height, length, width)
		return part, CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.pi / 2)
	end
	part.Size = Vector3.new(length, height, width)
	return part, CFrame.new(x, y, z) * CFrame.Angles(0, math.pi / 2, 0)
end

local function addStamps(self: BallTrail, recipe: Recipes.Stamp, folder: Instance)
	self.stamp = recipe
	local count = if Quality.level == 1 then math.ceil(recipe.count / 2) else recipe.count
	for index = 1, count do
		local print: Print = { parts = {}, frames = {}, base = PARKED, age = 0, used = false }
		for number, row in recipe.parts do
			local colour = if row[8] == 0 then (index - 1) % #self.palette + 1 else row[8]
			local part, frame = stampPart(row, self.palette[colour], recipe.gloss or 0)
			part.CFrame = PARKED
			part.Parent = folder
			print.parts[number], print.frames[number] = part, frame
		end
		self.prints[index] = print
	end
end

-- Builds a trail. `colour` is the racer's, `folder` holds what stays behind on the ground. Nil when there is no such trail.
function Trails.new(id: string, colour: Color3, carrier: BasePart, folder: Instance): BallTrail?
	local entry, recipe = Catalog.get("Trail", id), Recipes[id]
	if not entry or not recipe then
		return nil
	end
	local self: BallTrail = {
		bands = {},
		flocks = {},
		holders = {},
		stamp = nil,
		prints = {},
		nextPrint = 1,
		due = 0,
		busy = false,
		pause = 0,
		lastJump = 0,
		palette = {},
	}
	for index, hex in entry.colours do
		self.palette[index] = if index == 1 and entry.tint then colour else Color3.fromHex(hex)
	end
	for _, band in recipe.bands or {} do
		addBand(self, band, carrier)
	end
	for _, flock in recipe.flocks or {} do
		addFlock(self, flock, carrier)
	end
	if recipe.stamp then
		addStamps(self, recipe.stamp, folder)
	end
	return self
end

function Trails.destroy(self: BallTrail)
	for _, band in self.bands do
		band.trail:Destroy()
	end
	for _, attachment in self.holders do
		attachment:Destroy()
	end
	for _, print in self.prints do
		for _, part in print.parts do
			part:Destroy()
		end
	end
end

-- The ball is somewhere else all of a sudden: call this before it is moved, so that no band is drawn across the course.
function Trails.jump(self: BallTrail)
	self.pause = 2
	for _, band in self.bands do
		band.trail.Enabled = false
	end
end

function Trails.busy(self: BallTrail): boolean
	return self.busy or self.pause > 0
end

-- Takes all stamps off the ground, for a new hole.
function Trails.wipe(self: BallTrail)
	for _, print in self.prints do
		print.age = math.huge
	end
end

local function moveBand(band: Band, time: number)
	local recipe = band.recipe
	local angle = (recipe.phase or 0) * TAU
	local x, y = recipe.x or 0, recipe.y or 0
	if recipe.move == "Wave" then
		x += math.sin(time * 9 + angle) * 0.4 + math.sin(time * 3.7) * 0.35
	elseif recipe.move == "Twist" then
		x += math.cos(time * 8 + angle) * 0.38
		y += math.sin(time * 8 + angle) * 0.38
	else
		x += (math.random() - 0.5) * 1.1
		y += (math.random() - 0.5) * 0.9
	end
	local half = recipe.width / 2
	local across, along = if recipe.stands then 0 else half, if recipe.stands then half else 0
	band.left.Position = Vector3.new(x - across, y - along, 0)
	band.right.Position = Vector3.new(x + across, y + along, 0)
end

-- `past`: how far the ball has rolled beyond the place where the stamp belongs.
local function leavePrint(self: BallTrail, recipe: Recipes.Stamp, step: Step, past: number)
	local print = self.prints[self.nextPrint]
	local side = (recipe.side or 0) * (if self.nextPrint % 2 == 0 then 1 else -1)
	self.nextPrint = self.nextPrint % #self.prints + 1
	-- Neighbours lie a hair above each other, so that blots which overlap do not flicker.
	local lift = (self.nextPrint % 5) * 0.004
	local place = step.floor + step.normal * lift - step.heading * past
	local base = Values.standing(place, step.normal, step.heading) * CFrame.new(side, 0, 0)
	if recipe.loose then
		base *= CFrame.Angles(0, math.random() * TAU, 0) + Vector3.new(math.random() * 0.4 - 0.2, 0, 0)
	end
	print.base, print.age, print.used = base, 0, true
end

local function moveStamps(
	self: BallTrail,
	recipe: Recipes.Stamp,
	dt: number,
	parts: { BasePart },
	frames: { CFrame },
	count: number
): number
	local busy = false
	for _, print in self.prints do
		if not print.used then
			continue
		end
		local fresh = print.age == 0
		print.age += dt
		local sinking = print.age - recipe.life
		if not fresh and sinking <= 0 then
			busy = true
			continue
		end
		local base = print.base
		if sinking >= SINK_TIME then
			base = PARKED
			print.used = false
		else
			busy = true
			if sinking > 0 then
				base *= CFrame.new(0, -SINK_DEPTH * sinking / SINK_TIME, 0)
			end
		end
		for number, part in print.parts do
			count += 1
			parts[count] = part
			frames[count] = base * print.frames[number]
		end
	end
	self.busy = busy
	return count
end

--[[
	One frame. Particles and stamps come by the way rolled. Adds the stamps that move to the lists for BulkMoveTo and
	returns the new number of entries.
]]
function Trails.step(
	self: BallTrail,
	step: Step,
	parts: { BasePart },
	frames: { CFrame },
	count: number
): number
	if self.pause > 0 then
		self.pause -= 1
		if self.pause == 0 then
			for _, band in self.bands do
				band.trail.Enabled = true
			end
		end
	end
	if step.travelled > 0 then
		local time = step.time
		local jumps = time - self.lastJump > JUMP_EVERY
		if jumps then
			self.lastJump = time
		end
		for _, band in self.bands do
			local move = band.recipe.move
			if move and (move ~= "Jump" or jumps) then
				moveBand(band, time)
			end
		end
		local amount = AMOUNT[Quality.level]
		for _, flock in self.flocks do
			flock.due = math.min(flock.due + step.travelled * flock.perStud * amount, MOST_AT_ONCE)
			while flock.due >= 1 do
				flock.due -= 1
				flock.turn = flock.turn % #flock.emitters + 1
				flock.emitters[flock.turn]:Emit(1)
			end
		end
	end
	local stamp = self.stamp
	if stamp then
		if step.grounded and step.travelled > 0 then
			self.due -= step.travelled
			if self.due <= 0 then
				leavePrint(self, stamp, step, -self.due)
				self.due = math.max(self.due + stamp.every * step.scale, 0)
				self.busy = true
			end
		end
		if self.busy then
			count = moveStamps(self, stamp, step.dt, parts, frames, count)
		end
	end
	return count
end

return Trails
