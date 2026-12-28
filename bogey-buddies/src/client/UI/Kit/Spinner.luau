--!strict
-- A ring that turns while something loads. It stops when it is destroyed.

local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local make = require(script.Parent.Make)

local function spinner(size: number, colour: Color3?, props: make.Props?): Frame
	local ring = make("Frame", {
		Name = "Spinner",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
	}, {
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		make("UIStroke", {
			Color = colour or Theme.ink,
			Thickness = math.max(size * 0.13, 2),
			BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		}, { make("UIGradient", { Transparency = NumberSequence.new(0, 1) }) }),
	})
	for name, value in props or {} do
		ring[name] = value
	end
	Motion.run(ring, math.huge, function()
		ring.Rotation = os.clock() * 360 % 360
	end)
	ring.Destroying:Once(function()
		Motion.stop(ring)
	end)
	return ring
end

return spinner
