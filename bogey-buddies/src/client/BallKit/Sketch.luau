--!strict
--[[
	Small moving drawings of trails and celebrations for the shop. A ViewportFrame shows neither trails nor particles, so
	they are drawn flat, from the same recipes, on a square stage. All places and sizes are shares of the stage.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(script.Parent.Parent.Art)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Recipes = require(script.Parent.TrailRecipes)

type Bit = {
	gui: GuiObject,
	lane: number, -- a number from 0 to 1 that makes this bit different from the others
	draw: (Bit, number) -> (), -- time in seconds
}

export type Sketch = { bits: { Bit } }

local TAU = 2 * math.pi

local Sketch = {
	BALL = Vector2.new(0.7, 0.56), -- where the ball of a trail stands
	STUD = 0.34, -- the ball is one stud wide
}

local BALL, STUD = Sketch.BALL, Sketch.STUD
local GROUND = BALL.Y + STUD / 2
local ROLL = 0.62 -- the ground passes at this speed

-- Shapes -----------------------------------------------------------------------------------------------------------

type Look = {
	x: number,
	y: number,
	w: number,
	h: number,
	turn: number?,
	round: number?,
	cut: number?, -- only the half in this direction is there, which makes a triangle
	dim: number?, -- darker by this share
}

-- Everything is made of rounded boxes. The numbers are shares of the picture.
local SHAPES: { [string]: { Look } } = {
	dot = { { x = 0.5, y = 0.5, w = 0.8, h = 0.8, round = 0.5 } },
	star = {
		{ x = 0.5, y = 0.5, w = 0.62, h = 0.62, round = 0.1 },
		{ x = 0.5, y = 0.5, w = 0.62, h = 0.62, turn = 45, round = 0.1 },
	},
	spark = {
		{ x = 0.5, y = 0.5, w = 0.2, h = 1, round = 0.5 },
		{ x = 0.5, y = 0.5, w = 1, h = 0.2, round = 0.5 },
	},
	flake = {
		{ x = 0.5, y = 0.5, w = 0.24, h = 1, round = 0.5 },
		{ x = 0.5, y = 0.5, w = 0.24, h = 1, turn = 60, round = 0.5 },
		{ x = 0.5, y = 0.5, w = 0.24, h = 1, turn = 120, round = 0.5 },
	},
	confetti = { { x = 0.5, y = 0.5, w = 0.9, h = 0.6, round = 0.1 } },
	petal = { { x = 0.5, y = 0.5, w = 0.9, h = 0.5, round = 0.5 } },
	heart = {
		{ x = 0.32, y = 0.36, w = 0.5, h = 0.5, round = 0.5 },
		{ x = 0.68, y = 0.36, w = 0.5, h = 0.5, round = 0.5 },
		{ x = 0.5, y = 0.52, w = 0.5, h = 0.5, turn = 45, round = 0.12 },
	},
	note = {
		{ x = 0.36, y = 0.76, w = 0.44, h = 0.34, turn = -20, round = 0.5 },
		{ x = 0.53, y = 0.42, w = 0.1, h = 0.72, round = 0.3 },
		{ x = 0.66, y = 0.18, w = 0.34, h = 0.14, turn = 25, round = 0.4 },
	},
	balloon = {
		{ x = 0.5, y = 0.32, w = 0.56, h = 0.64, round = 0.5 },
		{ x = 0.5, y = 0.8, w = 0.04, h = 0.4 },
	},
	plane = {
		{ x = 0.44, y = 0.62, w = 0.42, h = 0.42, turn = -10, cut = 45, dim = 0.25 },
		{ x = 0.52, y = 0.42, w = 0.72, h = 0.5, turn = -14, cut = 215 },
	},
	butterfly = {
		{ x = 0.28, y = 0.4, w = 0.5, h = 0.6, turn = -25, round = 0.5 },
		{ x = 0.72, y = 0.4, w = 0.5, h = 0.6, turn = 25, round = 0.5 },
		{ x = 0.5, y = 0.5, w = 0.1, h = 0.7, round = 0.5 },
	},
}
SHAPES.lightning = SHAPES.spark

local HALF = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.49, 0),
	NumberSequenceKeypoint.new(0.51, 1),
	NumberSequenceKeypoint.new(1, 1),
})

local function box(look: Look, colour: Color3, parent: GuiObject): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(look.x, look.y)
	frame.Size = UDim2.fromScale(look.w, look.h)
	frame.Rotation = look.turn or 0
	frame.BackgroundColor3 = colour:Lerp(Color3.new(0, 0, 0), look.dim or 0)
	frame.BorderSizePixel = 0
	if look.cut then
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = look.cut
		gradient.Transparency = HALF
		gradient.Parent = frame
	end
	if look.round then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(look.round, 0)
		corner.Parent = frame
	end
	frame.Parent = parent
	return frame
end

local function picture(sprite: string, colour: Color3, parent: GuiObject): GuiObject
	local own = Art.get():image(`sprite_{sprite}`)
	if own then
		local image = Instance.new("ImageLabel")
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.BackgroundTransparency = 1
		image.Image = own
		image.ImageColor3 = colour
		image.Parent = parent
		return image
	end
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.BackgroundTransparency = 1
	holder.Parent = parent
	if sprite == "bubble" then
		local ring = box(SHAPES.dot[1], colour, holder)
		ring.BackgroundTransparency = 0.75
		local edge = Instance.new("UIStroke")
		edge.Color = colour
		edge.Thickness = 1.5
		edge.Parent = ring
	else
		for _, look in SHAPES[sprite] or SHAPES.dot do
			box(look, colour, holder)
		end
	end
	return holder
end

local function put(gui: GuiObject, x: number, y: number, size: number)
	gui.Position = UDim2.fromScale(x, y)
	gui.Size = UDim2.fromScale(size, size)
end

local function add(sketch: Sketch, gui: GuiObject, draw: (Bit, number) -> ())
	local bit: Bit = { gui = gui, lane = (#sketch.bits * 0.618) % 1, draw = draw }
	table.insert(sketch.bits, bit)
end

-- Trails -----------------------------------------------------------------------------------------------------------

local LENGTH = 0.66 -- of a band, from the ball to the left
local SLICES = 20

local function gradientOf(colours: { Color3 }, numbers: { number }): ColorSequence
	local first, last = colours[numbers[1]], colours[numbers[#numbers]]
	return ColorSequence.new(last, first) -- the ball is on the right
end

local function addBand(sketch: Sketch, band: Recipes.Band, colours: { Color3 }, stage: GuiObject)
	local height = band.width * STUD
	local clear = band.clear or 0
	local y = BALL.Y - ((band.y or 0) - (band.x or 0)) * STUD
	local taper = band.taper or 1
	if not band.move and taper == 1 then
		local strip =
			box({ x = BALL.X - LENGTH / 2, y = y, w = LENGTH, h = height }, Color3.new(1, 1, 1), stage)
		local fade = Instance.new("UIGradient")
		fade.Color = gradientOf(colours, band.colours)
		fade.Transparency = NumberSequence.new(1, clear)
		fade.Parent = strip
		return
	end
	local width = LENGTH / SLICES
	local near, far = colours[band.colours[1]], colours[band.colours[#band.colours]]
	local phase = (band.phase or 0) * TAU
	for index = 1, SLICES do
		local along = (index - 0.5) / SLICES -- 0 at the ball
		local x = BALL.X - along * LENGTH
		local thick = height * (1 - (1 - taper) * along)
		local slice = box({ x = x, y = y, w = width * 1.08, h = thick }, near:Lerp(far, along), stage)
		slice.BackgroundTransparency = clear + (1 - clear) * along
		if band.move then
			add(sketch, slice, function(bit, time)
				local at = time * 5 - along * 6 + phase
				local shift = if band.move == "Jump"
					then math.sin(math.floor(time * 18) * 12.9 + index * 78.2 + phase) * 0.4
					elseif band.move == "Twist" then math.sin(at) * 0.36
					else math.sin(at) * 0.2
				bit.gui.Position = UDim2.fromScale(x, y + shift * STUD)
			end)
		end
	end
end

local function addFlock(sketch: Sketch, flock: Recipes.Flock, colours: { Color3 }, stage: GuiObject)
	local life = (flock.life[1] + flock.life[2]) / 2
	local count = math.clamp(math.round(flock.perStud * 9), 4, 10)
	for index = 1, count do
		local colour = colours[flock.colours[(index - 1) % #flock.colours + 1]]
		local gui = picture(flock.sprite, colour, stage)
		local spin = if flock.upright then 0 else (flock.turn or 0)
		add(sketch, gui, function(bit, time)
			local age = (time / (life * 1.3) + index / count) % 1
			local seconds = age * life
			local x = BALL.X - 0.06 - age * 0.62
			local spread = (bit.lane - 0.5) * 0.36 * (0.5 + age)
			local rise = flock.up * seconds * seconds / 2 * 0.1 + (flock.y or 0) * STUD
			local size = (flock.size[1] + (flock.size[2] - flock.size[1]) * age) * STUD * 0.75
			put(gui, x, BALL.Y + spread - rise, size * math.min((1 - age) * 5, 1))
			gui.Rotation = spin * seconds + bit.lane * (if flock.upright then 20 else 360)
		end)
	end
end

local function addStamps(sketch: Sketch, stamp: Recipes.Stamp, colours: { Color3 }, stage: GuiObject)
	local gap = stamp.every * STUD * 0.7
	local count = math.floor(LENGTH / gap)
	for index = 1, count do
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromScale(STUD, STUD)
		holder.Parent = stage
		for _, row in stamp.parts do
			local _, x, _, z, length, _, width, number = table.unpack(row, 1, 8)
			local colour = colours[if number == 0 then (index - 1) % #colours + 1 else number]
			-- The way runs from right to left here, and we look at the ground from the side.
			local side = x + (stamp.side or 0) * (if index % 2 == 0 then 1 else -1)
			box({ x = -z * 1.1, y = side * 0.55, w = length, h = width * 0.55, round = 0.5 }, colour, holder)
		end
		add(sketch, holder, function(_, time)
			local x = (index * gap - time * ROLL * 0.5) % (count * gap)
			holder.Position = UDim2.fromScale(BALL.X - LENGTH + x, GROUND)
		end)
	end
end

local function palette(entry: Catalog.Entry, tint: Color3): { Color3 }
	local colours = {}
	for index, hex in entry.colours do
		colours[index] = if index == 1 and entry.tint then tint else Color3.fromHex(hex)
	end
	return colours
end

function Sketch.trail(entry: Catalog.Entry, tint: Color3, stage: GuiObject): Sketch
	local sketch: Sketch = { bits = {} }
	local recipe, colours = Recipes[entry.id], palette(entry, tint)
	if recipe then
		for _, band in recipe.bands or {} do
			addBand(sketch, band, colours, stage)
		end
		if recipe.stamp then
			addStamps(sketch, recipe.stamp, colours, stage)
		end
		for _, flock in recipe.flocks or {} do
			addFlock(sketch, flock, colours, stage)
		end
	end
	return sketch
end

-- Celebrations -----------------------------------------------------------------------------------------------------

type Show = {
	sprite: string,
	count: number,
	size: number,
	up: number, -- stage heights per second at the start
	fall: number, -- and per second squared
	wide: number,
	sway: number?,
	spin: number?,
	spiral: boolean?, -- rises in a double spiral
	burst: boolean?, -- climbs first, then bursts into a flower
	loop: boolean?, -- one behind the other instead of all at once
}

local SHOWS: { [string]: Show } = {
	confetti = {
		sprite = "confetti",
		count = 18,
		size = 0.08,
		up = 1.5,
		fall = 1.5,
		wide = 0.7,
		sway = 0.03,
		spin = 400,
	},
	starburst = { sprite = "star", count = 9, size = 0.15, up = 1.25, fall = 1.4, wide = 0.75, spin = 200 },
	hearts = {
		sprite = "heart",
		count = 9,
		size = 0.17,
		up = 0.45,
		fall = 0,
		wide = 0.4,
		sway = 0.05,
		loop = true,
	},
	planes = {
		sprite = "plane",
		count = 6,
		size = 0.22,
		up = 0.5,
		fall = -0.1,
		wide = 0.7,
		sway = 0.08,
		loop = true,
	},
	balloons = {
		sprite = "balloon",
		count = 6,
		size = 0.26,
		up = 0.4,
		fall = 0,
		wide = 0.5,
		sway = 0.03,
		loop = true,
	},
	fountain = { sprite = "dot", count = 18, size = 0.075, up = 1.55, fall = 2.2, wide = 0.34, loop = true },
	coins = {
		sprite = "dot",
		count = 10,
		size = 0.12,
		up = 0.42,
		fall = 0,
		wide = 0.26,
		spiral = true,
		loop = true,
	},
	butterflies = {
		sprite = "butterfly",
		count = 6,
		size = 0.18,
		up = 0.4,
		fall = 0,
		wide = 0.6,
		sway = 0.1,
		loop = true,
	},
	fireworks = { sprite = "dot", count = 20, size = 0.07, up = 1, fall = 0, wide = 0.36, burst = true },
}

local CUP = Vector2.new(0.5, 0.88)
local PERIOD = 2

function Sketch.celebration(entry: Catalog.Entry, tint: Color3, stage: GuiObject): Sketch
	local sketch: Sketch = { bits = {} }
	local show, colours = SHOWS[entry.id] or SHOWS.confetti, palette(entry, tint)
	box({ x = CUP.X, y = CUP.Y, w = 0.42, h = 0.13, round = 0.5 }, Color3.fromHex("FFFDF5"), stage)
	box({ x = CUP.X, y = CUP.Y, w = 0.36, h = 0.1, round = 0.5 }, Color3.fromHex("2B2540"), stage)
	for index = 1, show.count do
		local gui = picture(show.sprite, colours[(index - 1) % #colours + 1], stage)
		local aside = (index - 0.5) / show.count * 2 - 1 -- -1 to 1
		add(sketch, gui, function(bit, time)
			local age = (time / PERIOD + (if show.loop then index / show.count else 0)) % 1
			local seconds = age * PERIOD
			local x, y
			if show.burst then
				local angle, open = index / show.count * TAU, math.clamp((age - 0.35) / 0.4, 0, 1)
				local ring = (1 - (1 - open) ^ 3) * show.wide * (if index % 2 == 0 then 1 else 0.6)
				x = CUP.X + math.cos(angle) * ring
				y = CUP.Y - math.min(age / 0.35, 1) * 0.5 + math.sin(angle) * ring + open * open * 0.06
			elseif show.spiral then
				local angle = age * 9 + (index % 2) * math.pi
				x = CUP.X + math.cos(angle) * show.wide * (0.4 + age * 0.6)
				y = CUP.Y - seconds * show.up
			else
				-- Every other bit flies lower, so that the crowd fills the picture.
				local lift = 0.7 + 0.3 * bit.lane
				x = CUP.X + aside * show.wide * age + (show.sway or 0) * math.sin(seconds * 5 + index)
				y = CUP.Y - lift * show.up * seconds + show.fall * seconds * seconds / 2
			end
			local size = show.size * math.min(age * 12, (1 - age) * 6, 1)
			put(gui, x, y, if y > CUP.Y then 0 else math.max(size, 0)) -- what falls back into the cup is gone
			gui.Rotation = if show.spin
				then seconds * show.spin + index * 40
				else math.sin(seconds * 4 + index) * 12
		end)
	end
	return sketch
end

function Sketch.draw(sketch: Sketch, time: number)
	for _, bit in sketch.bits do
		bit.draw(bit, time)
	end
end

return Sketch
