--!strict
--[[
	A round sign with a small flag at the edge of the screen. It points to the cup while the cup is not in the picture,
	and says how far it is.
]]

local Draw = require(script.Parent.Draw)
local Overlay = require(script.Parent.Overlay)
local Room = require(script.Parent.Room)
local Tint = require(script.Parent.Tint)

type Data = {
	overlay: Overlay.Overlay,
	holder: Frame,
	scale: UIScale,
	nose: Frame,
	cloth: Frame,
	label: TextLabel,
	visible: number,
	x: number,
	y: number,
	studs: number,
}

local CupArrow = {}
CupArrow.__index = CupArrow

export type CupArrow = typeof(setmetatable({} :: Data, CupArrow))

local SIZE = 46
-- Free space towards the edges of the screen, for the buttons that live there.
local SIDE, TOP, BOTTOM = 0.13, 0.24, 0.24
-- What the sign covers from its middle: the plate with its nose, below it the number.
local AROUND, BELOW = SIZE / 2 + 13, 50
local NEARER = 0.08 -- how far it moves towards the middle at a time until nothing lies over it

function CupArrow.new(overlay: Overlay.Overlay): CupArrow
	local holder = Draw.frame(overlay.root, { clear = true, size = UDim2.fromOffset(SIZE, SIZE), layer = 1 })
	holder.Name = "CupArrow"
	holder.Visible = false
	local scale = Instance.new("UIScale")
	scale.Parent = holder
	local nose = Draw.frame(holder, { size = UDim2.fromOffset(20, 20), round = 5, rotation = 45, layer = 1 })
	Draw.stroke(nose, Tint.EDGE, 3)
	local plate = Draw.frame(holder, { round = math.huge, layer = 2 })
	Draw.stroke(plate, Tint.EDGE, 3)
	-- Covers the edge of the nose where it leaves the plate.
	local pole = Draw.frame(plate, {
		size = UDim2.fromOffset(4, 26),
		at = UDim2.new(0.5, -6, 0.5, 0),
		color = Tint.EDGE,
		round = 2,
		layer = 3,
	})
	pole.Name = "Pole"
	local cloth = Draw.frame(plate, {
		size = UDim2.fromOffset(17, 13),
		at = UDim2.new(0.5, 4, 0.5, -6),
		color = Color3.fromHex("E4572E"),
		round = 3,
		layer = 3,
	})
	local label = Draw.text(holder, "", 20, { at = UDim2.new(0.5, 0, 1, 15), layer = 3 })
	Draw.outline(label, 2.5)
	return setmetatable(
		{
			overlay = overlay,
			holder = holder,
			scale = scale,
			nose = nose,
			cloth = cloth,
			label = label,
			visible = 0,
			x = 0,
			y = 0,
			studs = -1,
		} :: Data,
		CupArrow
	)
end

function CupArrow.paint(self: CupArrow, color: Color3)
	self.cloth.BackgroundColor3 = color
end

-- Whether a point of the screen is in the picture, and not just at its edge.
function CupArrow.sees(x: number, y: number, depth: number, size: Vector2): boolean
	return depth > 0 and x > 0.03 * size.X and x < 0.97 * size.X and y > 0.06 * size.Y and y < 0.95 * size.Y
end

--[[
	Call every frame. `x, y, depth` is where the cup is on the screen (depth negative: behind the camera), `size` the
	screen, `studs` the distance.
]]
function CupArrow.update(
	self: CupArrow,
	dt: number,
	wanted: boolean,
	x: number,
	y: number,
	depth: number,
	size: Vector2,
	studs: number
)
	local middleX, middleY = size.X / 2, size.Y / 2
	if depth < 0 then
		x, y = size.X - x, size.Y + math.abs(y - middleY) -- behind us: point down to the near side
	end
	local visible = wanted and not CupArrow.sees(x, y, depth, size)
	self.visible = math.clamp(self.visible + (if visible then dt else -dt) * 6, 0, 1)
	local shown = self.visible > 0
	if self.holder.Visible ~= shown then
		self.holder.Visible = shown
	end
	if not shown then
		return
	end
	if self.scale.Scale ~= self.visible then
		self.scale.Scale = math.max(self.visible, 0.01)
	end
	if not visible then
		return -- shrinks away where it is
	end
	-- From the middle towards the cup until the edge of the free area.
	local dx, dy = x - middleX, y - middleY
	local reachX = middleX - size.X * SIDE
	local reachY = middleY - size.Y * (if dy < 0 then TOP else BOTTOM)
	local over = math.max(math.abs(dx) / reachX, math.abs(dy) / reachY, 1e-3)
	dx, dy = dx / over, dy / over
	Room.look(self.overlay)
	for step = 0, 10 do
		local share = 1 - step * NEARER
		local atX, atY = middleX + dx * share, middleY + dy * share
		if Room.free(atX - AROUND, atY - AROUND, atX + AROUND, atY + BELOW) then
			dx, dy = dx * share, dy * share
			break
		end
	end
	local atX, atY = math.floor(middleX + dx + 0.5), math.floor(middleY + dy + 0.5)
	if atX ~= self.x or atY ~= self.y then
		self.x, self.y = atX, atY
		self.holder.Position = UDim2.fromOffset(atX, atY)
		local length = math.max(math.sqrt(dx * dx + dy * dy), 1e-3)
		self.nose.Position = UDim2.new(0.5, dx / length * 21, 0.5, dy / length * 21)
		self.nose.Rotation = math.deg(math.atan2(dy, dx)) + 45
	end
	local rounded = math.floor(studs + 0.5)
	if rounded ~= self.studs then
		self.studs = rounded
		self.label.Text = `{rounded} m`
	end
end

return CupArrow
