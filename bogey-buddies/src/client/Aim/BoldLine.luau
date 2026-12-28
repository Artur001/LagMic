--!strict
--[[
	Where the bold line of a hole begins: a short double seam of golden stitches on the tee, wide enough for the aim line
	to lie in it. Together with the golden notch on the power ring it turns a riddle into a goal.

	Only for those who care: somebody who has finished the hole before, has no stamp for it yet, plays without a lot of
	help and not in Party. Holes whose bold line has no direction (docs/CONTENT_FORMAT.md) show nothing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent
local Holes = require(Client.Controllers.Holes)
local Mastery = require(ReplicatedStorage.Shared.Mastery)
local Modes = require(ReplicatedStorage.Shared.Modes)
local Preview = require(script.Parent.Preview)
local PreviewLevel = require(script.Parent.PreviewLevel)
local State = require(Client.Controllers.State)
local Store = require(Client.UI.Pages.Store)
local Tint = require(script.Parent.Tint)

export type Line = { yaw: number, power: number }

type Stitch = { thread: Part, edge: Part }

type Data = {
	folder: Folder,
	stitches: { Stitch }, -- left, right, left, right ...
	line: Line?, -- of the hole that is played, for this player
	path: Preview.Preview,
	laid: boolean, -- the stitches lie on the ground
	pairs: number, -- how many of them, the way may be short
	shown: number, -- 0 to 1
	step: number,
	time: number,
	lit: number, -- the pair that gleams
}

local BoldLine = {}
BoldLine.__index = BoldLine

export type BoldLine = typeof(setmetatable({} :: Data, BoldLine))

local PAIRS = 5
local FIRST, GAP = 1.75, 1.3 -- studs from the middle of the ball, and from pair to pair
local REACH = FIRST + (PAIRS - 1) * GAP + 0.6
local APART = 0.52 -- from the middle of the way to each side
local LENGTH, WIDTH = 0.92, 0.2
local GOLD, GLEAM = Tint.GOLD, Color3.fromHex("FFF1B8")
local STEPS = 12
local FADE = 3.5
local WAVE, WAVE_EVERY = 0.12, 2.6 -- a gleam runs along the seam: seconds per pair, and from one to the next
local HIDDEN = CFrame.new(0, 9000, 0)

local function piece(size: Vector3, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = "BoldStitch"
	part.Size = size
	part.Color = color
	part.Material = material
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
	part.CFrame = HIDDEN
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	part.Parent = parent
	return part
end

-- The bold line this player may see on a hole.
local function lineOf(hole: Holes.Hole?): Line?
	local bold = if hole and hole.doc.solver then hole.doc.solver.bold else nil
	local profile, mode = Store.profile, Modes[State.get("Mode")]
	if not hole or not profile or not bold or not bold.heading then
		return nil
	elseif PreviewLevel.current == "big" or (mode and mode.items) then
		return nil
	elseif not Mastery.knows(profile, hole.id) or Mastery.has(profile, hole.id) then
		return nil
	end
	return { yaw = -math.rad(bold.heading), power = bold.power }
end

function BoldLine.new(): BoldLine
	local folder = Instance.new("Folder")
	folder.Name = "BoldLine"
	local stitches: { Stitch } = {}
	for index = 1, PAIRS * 2 do
		stitches[index] = {
			thread = piece(Vector3.new(WIDTH, 0.13, LENGTH), GOLD, Enum.Material.Neon, folder),
			edge = piece(
				Vector3.new(WIDTH + 0.17, 0.09, LENGTH + 0.19),
				Tint.EDGE,
				Enum.Material.SmoothPlastic,
				folder
			),
		}
	end
	folder.Parent = workspace
	local self: BoldLine = setmetatable(
		{
			folder = folder,
			stitches = stitches,
			line = nil,
			path = Preview.new(),
			laid = false,
			pairs = 0,
			shown = 0,
			step = 0,
			time = 0,
			lit = 0,
		} :: Data,
		BoldLine
	)
	local function read()
		self.line = lineOf(Holes.current)
	end
	Holes.opened:connect(function()
		self.laid = false
		self.path:clear()
		read()
	end)
	Holes.closed:connect(function()
		self.line, self.laid = nil, false
		self.path:clear()
	end)
	Store.changed:connect(read)
	PreviewLevel.changed:connect(read)
	return self
end

local function lay(self: BoldLine, path: Preview.Path, origin: Vector3)
	local segment = 1
	self.pairs = 0
	for pair = 1, PAIRS do
		local at = FIRST + (pair - 1) * GAP
		local fits = at + LENGTH / 2 <= path.total
		local frame = HIDDEN
		if fits then
			self.pairs = pair
			while segment < path.count - 1 and path.lengths[segment + 1] < at do
				segment += 1
			end
			local from, to = path.points[segment], path.points[segment + 1]
			local step = path.lengths[segment + 1] - path.lengths[segment]
			local t = if step > 1e-6 then (at - path.lengths[segment]) / step else 0
			local way, up = to - from, path.normals[segment + 1]
			local right = vector.normalize(vector.cross(way, up))
			frame = CFrame.fromMatrix(origin + from + way * t, right, up, vector.cross(right, up))
		end
		for side = -1, 0 do
			local stitch = self.stitches[pair * 2 + side]
			local place = frame * CFrame.new(APART * (side * 2 + 1), 0, 0)
			stitch.thread.CFrame = place
			stitch.edge.CFrame = place * CFrame.new(0, -0.03, 0)
		end
	end
	self.laid = true
end

local function gleam(self: BoldLine, lit: number)
	if lit == self.lit then
		return
	end
	for pair = 1, PAIRS do
		if pair == lit or pair == self.lit then
			local color = if pair == lit then GLEAM else GOLD
			self.stitches[pair * 2 - 1].thread.Color = color
			self.stitches[pair * 2].thread.Color = color
		end
	end
	self.lit = lit
end

--[[
	Call every frame. `start`: the ball lies on the tee, waits for the first stroke, and this is its tick of the hole's
	clock; nil otherwise. Returns the power of the bold line while it is shown.
]]
function BoldLine.update(
	self: BoldLine,
	dt: number,
	hole: Holes.Hole?,
	ball: any,
	start: number?,
	budget: number,
	calm: boolean
): number?
	local line = self.line
	local wanted = if start then line else nil
	if wanted and hole and start and not self.laid then
		-- Half a tenth more than the last stitch needs, because the path ends with the point before.
		local share = (REACH + 0.5) / Preview.reach(wanted.power)
		self.path:update(hole.world, ball, start, wanted.yaw, wanted.power, share, budget)
		if self.path.path.count > 1 then
			lay(self, self.path.path, hole.origin)
		end
	end
	local visible = wanted ~= nil and self.laid
	self.shown = math.clamp(self.shown + (if visible then dt else -dt) * FADE, 0, 1)
	local step = math.floor(self.shown * STEPS + 0.5)
	if step ~= self.step then
		self.step = step
		for index, stitch in self.stitches do
			-- The seam runs out softly.
			local solid = step / STEPS * (1 - 0.14 * ((index - 1) // 2))
			stitch.thread.Transparency = 1 - solid
			stitch.edge.Transparency = 1 - solid * 0.6
		end
	end
	if visible and not calm then
		self.time = (self.time + dt) % WAVE_EVERY
		local lit = self.time // WAVE + 1
		gleam(self, if lit <= PAIRS then lit else 0)
	else
		gleam(self, 0)
	end
	return if visible and line then line.power else nil
end

return BoldLine
