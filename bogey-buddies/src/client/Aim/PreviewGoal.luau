--!strict
--[[
	"There it goes": a round sign with a flag that hops above the cup and points down at it. For newcomers and for players
	with a lot of help, so that nobody has to read or ask where the ball belongs.
]]

local Draw = require(script.Parent.Draw)
local Tint = require(script.Parent.Tint)

type Data = {
	carrier: Part,
	sign: BillboardGui,
	shown: boolean,
	time: number,
}

local PreviewGoal = {}
PreviewGoal.__index = PreviewGoal

export type PreviewGoal = typeof(setmetatable({} :: Data, PreviewGoal))

local WIDTH, HEIGHT, PLATE = 50, 62, 42
local ABOVE = 3.2 -- studs above the cup
local HOP, HOP_TIME = 0.9, 0.9

function PreviewGoal.new(parent: Instance): PreviewGoal
	local carrier = Instance.new("Part")
	carrier.Name = "Goal"
	carrier.Anchored = true
	carrier.CanCollide, carrier.CanTouch, carrier.CanQuery, carrier.CastShadow = false, false, false, false
	carrier.Transparency = 1
	carrier.Size = Vector3.one
	local sign = Instance.new("BillboardGui")
	sign.Name = "Sign"
	sign.AlwaysOnTop = true
	sign.LightInfluence = 0
	sign.Enabled = false
	local middle = UDim2.new(0.5, 0, 0, PLATE / 2 + 2)
	local nose = Draw.frame(sign, {
		size = UDim2.fromOffset(22, 22),
		at = UDim2.new(0.5, 0, 0, PLATE - 2),
		round = 5,
		rotation = 45,
		layer = 1,
	})
	Draw.stroke(nose, Tint.EDGE, 3)
	local plate = Draw.frame(sign, {
		size = UDim2.fromOffset(PLATE, PLATE),
		at = middle,
		round = math.huge,
		layer = 2,
	})
	Draw.stroke(plate, Tint.EDGE, 3)
	Draw.frame(plate, {
		size = UDim2.fromOffset(4, 24),
		at = UDim2.new(0.5, -6, 0.5, 0),
		color = Tint.EDGE,
		round = 2,
		layer = 3,
	})
	Draw.frame(plate, {
		size = UDim2.fromOffset(17, 12),
		at = UDim2.new(0.5, 3, 0.5, -6),
		color = Color3.fromHex("E4572E"),
		round = 3,
		layer = 3,
	})
	sign.Adornee = carrier
	sign.Parent = carrier
	carrier.Parent = parent
	return setmetatable({ carrier = carrier, sign = sign, shown = false, time = 0 } :: Data, PreviewGoal)
end

-- Call every frame; `cup` is nil while the sign is not wanted. `scale` as in Aim/Overlay.
function PreviewGoal.update(self: PreviewGoal, dt: number, cup: Vector3?, scale: number, calm: boolean)
	if not cup then
		if self.shown then
			self.shown = false
			self.sign.Enabled = false
		end
		return
	end
	if not self.shown then
		self.shown, self.time = true, 0
		self.sign.Enabled = true
		self.sign.Size = UDim2.fromOffset(WIDTH * scale, HEIGHT * scale)
		self.carrier.CFrame = CFrame.new(cup + Vector3.new(0, ABOVE, 0))
	elseif not calm then
		self.time += dt
		local hop = HOP * math.abs(math.sin(math.pi * self.time / HOP_TIME))
		self.carrier.CFrame = CFrame.new(cup + Vector3.new(0, ABOVE + hop, 0))
	end
end

return PreviewGoal
