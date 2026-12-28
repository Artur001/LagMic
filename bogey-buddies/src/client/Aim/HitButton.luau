--!strict
--[[
	For players who do not want to let go at the right moment (setting "buttonMode"): dragging sets the aim, this big
	button shoots, the small one takes the aim back.
]]

local Draw = require(script.Parent.Draw)
local Tint = require(script.Parent.Tint)

type Data = { holder: Frame, shown: boolean, leftHanded: boolean }

local HitButton = {}
HitButton.__index = HitButton

export type HitButton = typeof(setmetatable({} :: Data, HitButton))

local FACE, SIDE = Color3.fromHex("FF7A3D"), Color3.fromHex("B8441B")

local function button(
	parent: Instance,
	name: string,
	text: string,
	size: number,
	at: UDim2,
	colors: { Color3 },
	press: () -> ()
)
	local below = Draw.frame(parent, {
		size = UDim2.fromOffset(size, size),
		at = at + UDim2.fromOffset(0, 7),
		round = math.huge,
		color = colors[2],
	})
	Draw.stroke(below, Tint.EDGE, 3)
	local face = Instance.new("TextButton")
	face.Name = name
	face.AutoButtonColor = false
	face.Size = UDim2.fromOffset(size, size)
	face.Position = at
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.BackgroundColor3 = colors[1]
	face.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
	face.Text = text
	face.TextSize = size * 0.36
	face.TextColor3 = colors[3]
	face.ZIndex = 2
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = face
	Draw.stroke(face, Tint.EDGE, 3)
	local function sink(down: boolean)
		face.Position = at + UDim2.fromOffset(0, if down then 5 else 0)
	end
	face.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			sink(true)
		end
	end)
	face.InputEnded:Connect(function()
		sink(false)
	end)
	face.Activated:Connect(function()
		press()
	end)
	face.Parent = parent
end

function HitButton.new(parent: Instance, hit: () -> (), cancel: () -> ()): HitButton
	local holder = Draw.frame(parent, { clear = true, size = UDim2.fromOffset(190, 130) })
	holder.Name = "HitButton"
	holder.Visible = false
	button(holder, "Hit", "Hit!", 104, UDim2.new(1, -60, 1, -64), { FACE, SIDE, Color3.new(1, 1, 1) }, hit)
	button(
		holder,
		"Cancel",
		"X",
		48,
		UDim2.new(0, 34, 1, -36),
		{ Tint.PAPER, Color3.fromHex("C9BFA8"), Tint.EDGE },
		cancel
	)
	local self = setmetatable({ holder = holder, shown = false, leftHanded = true } :: Data, HitButton)
	self:side(false)
	return self
end

function HitButton.side(self: HitButton, leftHanded: boolean)
	if self.leftHanded ~= leftHanded then
		self.leftHanded = leftHanded
		self.holder.AnchorPoint = Vector2.new(if leftHanded then 0 else 1, 1)
		self.holder.Position = UDim2.new(if leftHanded then 0 else 1, if leftHanded then 24 else -24, 1, -28)
	end
end

function HitButton.show(self: HitButton, shown: boolean)
	if self.shown ~= shown then
		self.shown = shown
		self.holder.Visible = shown
	end
end

return HitButton
