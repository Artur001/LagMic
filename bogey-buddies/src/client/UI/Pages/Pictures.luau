--!strict
--[[
	Small drawings for somebody who cannot read yet: how much help one wants, and how the game is controlled with the device
	in use. Drawn from frames like the pictures of the courses, 100 x 60 units; the scenes move.
]]

local Art = require(script.Parent.Parent.Parent.Art)
local Kit = require(script.Parent.Parent.Kit)

local make = Kit.make
local theme = Kit.theme

export type Device = "Touch" | "Mouse" | "Gamepad"
export type Lesson = "Pull" | "Power" | "Look" | "Back"

local Pictures = {}

local MIDDLE = Vector2.new(0.5, 0.5)

local function piece(
	x: number,
	y: number,
	w: number,
	h: number,
	round: number,
	turn: number,
	colour: string,
	order: number?
): Frame
	return make("Frame", {
		AnchorPoint = MIDDLE,
		Position = UDim2.fromScale(x / 100, y / 60),
		Size = UDim2.fromScale(w / 100, h / 60),
		Rotation = turn,
		BackgroundColor3 = Color3.fromHex(colour),
		ZIndex = order or 1,
	}, { make("UICorner", { CornerRadius = UDim.new(math.min(round / math.min(w, h), 0.5), 0) }) })
end

local function canvas(props: Kit.Props?): Frame
	local gui = make("Frame", {
		Name = "Picture",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, { make("UIAspectRatioConstraint", { AspectRatio = 100 / 60 }) })
	for name, value in props or {} do
		gui[name] = value
	end
	return gui
end

-- How much help: a thick mitten that holds the ball, a hand, a feather --------------------------

local HELP: { [string]: { { any } } } = {
	big = {
		{ 67, 28, 13, 25, 6.5, 40, "D9403C" },
		{ 46, 23, 29, 40, 14, 0, "FF5D5D" },
		{ 66, 27, 11, 22, 5.5, 40, "FF5D5D" },
		{ 46, 47, 33, 13, 5, 0, "FFD629" },
		{ 36.5, 47, 2, 9, 1, 0, "E0A800" },
		{ 42.8, 47, 2, 9, 1, 0, "E0A800" },
		{ 49.2, 47, 2, 9, 1, 0, "E0A800" },
		{ 55.5, 47, 2, 9, 1, 0, "E0A800" },
		{ 42.6, 21, 8, 8, 4, 0, "FFFFFF" },
		{ 49.4, 21, 8, 8, 4, 0, "FFFFFF" },
		{ 46, 25, 9, 9, 1.6, 45, "FFFFFF" },
	},
	none = {
		{ 50, 30, 15, 46, 7.5, 34, "BFE6FF" },
		{ 57, 19, 11, 24, 5.5, 34, "DDF3FF" },
		{ 48, 34, 1.8, 52, 0.9, 34, "6E9DB8" },
		{ 43, 34, 9, 1.4, 0.7, 72, "6E9DB8" },
		{ 53, 29, 9, 1.4, 0.7, -4, "6E9DB8" },
	},
}

function Pictures.help(level: string, props: Kit.Props?): Frame
	local gui = canvas(props)
	if level == "some" then
		Kit.icon("hand", { size = 46, colour = Color3.fromHex("FF9A3D"), cut = theme.white }, {
			AnchorPoint = MIDDLE,
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = gui,
		})
		return gui
	end
	for index, item in HELP[level] or {} do
		local x, y, w, h, round, turn, colour = table.unpack(item :: any)
		piece(x, y, w, h, round, turn, colour, index).Parent = gui
	end
	if level == "none" then
		task.spawn(function()
			local image = Art.get():image("sprite_feather")
			if image and gui.Parent then
				for _, child in gui:GetChildren() do
					if child:IsA("Frame") then
						child:Destroy()
					end
				end
				make("ImageLabel", {
					AnchorPoint = MIDDLE,
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.95, 0.95),
					Image = image,
					ImageColor3 = Color3.fromHex("5FB4DE"),
					ScaleType = Enum.ScaleType.Fit,
					Parent = gui,
				})
			end
		end)
	end
	return gui
end

-- The four lessons ------------------------------------------------------------------------------

local GRASS, LANE, BALL, SHADOW = "5DAE45", "86D160", "FFFFFF", "4A9136"
local SECONDS = 3.2

local function smooth(value: number): number
	local x = math.clamp(value, 0, 1)
	return x * x * (3 - 2 * x)
end

local function place(gui: GuiObject, x: number, y: number)
	gui.Position = UDim2.fromScale(x / 100, y / 60)
end

-- What the player's hand does: a finger, a mouse, or a stick with a button beside it.
type Pointer = {
	move: (x: number, y: number, fromX: number, fromY: number) -> (),
	press: (down: boolean) -> (),
}

local function pointer(parent: Frame, device: Device, look: boolean): Pointer
	if device == "Gamepad" then
		local x = if look then 74 else 17
		piece(x, 45, 24, 24, 12, 0, "3B2C3F", 20).Parent = parent
		local knob = piece(x, 45, 15, 15, 7.5, 0, "F5E9D2", 21)
		knob.Parent = parent
		local button = piece(83, 45, 17, 17, 8.5, 0, "2F8F4E", 20)
		button.Visible = not look
		button.Parent = parent
		return {
			move = function(toX, toY, fromX, fromY)
				place(
					knob,
					x + math.clamp((toX - fromX) * 0.3, -7, 7),
					45 + math.clamp((toY - fromY) * 0.3, -7, 7)
				)
			end,
			press = function(down)
				button.BackgroundColor3 = Color3.fromHex(if down then "7BE08F" else "2F8F4E")
			end,
		}
	end
	local name = if device == "Touch" then "hand" elseif look then "mouse_right" else "mouse_left"
	local icon = Kit.icon(name, { size = 30, colour = theme.ink, cut = theme.white }, {
		AnchorPoint = if device == "Touch" then Vector2.new(0.4, 0.1) else Vector2.new(0.5, 0.2),
		ZIndex = 21,
		Parent = parent,
	})
	local spot = piece(0, 0, 13, 13, 6.5, 0, "FFFFFF", 19)
	spot.BackgroundTransparency = 0.45
	spot.Parent = parent
	return {
		move = function(x, y)
			place(icon.gui, x, y)
			place(spot, x, y)
		end,
		press = function(down)
			spot.Visible = down
		end,
	}
end

local function field(parent: Frame)
	piece(50, 26, 30, 80, 3, 0, LANE, 1).Parent = parent
end

local function dots(parent: Frame): (length: number, colour: Color3?) -> ()
	local list = {}
	for index = 1, 6 do
		list[index] = piece(50, 0, 3.4, 3.4, 1.7, 0, "FFFFFF", 6)
		list[index].Parent = parent
	end
	return function(length: number, colour: Color3?)
		for index, dot in list do
			dot.Visible = length * 6 >= index
			dot.BackgroundColor3 = colour or theme.white
			place(dot, 50, 26 - index * 4)
		end
	end
end

type Scene = (parent: Frame, device: Device) -> (time: number) -> ()

local function newBall(parent: Frame): (x: number, y: number) -> ()
	local shadow = piece(50, 32, 10, 5, 2.5, 0, SHADOW, 4)
	local ball = piece(50, 30, 9, 9, 4.5, 0, BALL, 10)
	shadow.Parent, ball.Parent = parent, parent
	return function(x: number, y: number)
		place(ball, x, y)
		place(shadow, x + 1, y + 4)
	end
end

local SCENES: { [Lesson]: Scene } = {
	-- Pull back from the ball: dots show the way.
	Pull = function(parent, device)
		field(parent)
		local ball, line = newBall(parent), dots(parent)
		local hand = pointer(parent, device, false)
		return function(time: number)
			local pull = smooth((time - 0.15) / 0.35)
			local gone = smooth((time - 0.72) / 0.18)
			local held = time > 0.1 and time < 0.7
			ball(50, 30 - gone * 50)
			line(if held then pull * 0.75 else 0)
			hand.press(held)
			hand.move(50, 30 + pull * 16, 50, 30)
		end
	end,
	-- The further, the stronger.
	Power = function(parent, device)
		field(parent)
		local ball, line = newBall(parent), dots(parent)
		piece(92, 27, 9, 42, 4, 0, "3B2C3F", 6).Parent = parent
		local fill = piece(92, 45, 5, 1, 2, 0, "8CE05A", 7)
		fill.AnchorPoint = Vector2.new(0.5, 1)
		fill.Parent = parent
		local hand = pointer(parent, device, false)
		return function(time: number)
			local pull = 0.5 - 0.5 * math.cos(time * 2 * math.pi)
			local colour =
				Color3.fromHex(if pull < 0.45 then "8CE05A" elseif pull < 0.8 then "FFD629" else "FF5D5D")
			ball(50, 30)
			line(pull, colour)
			fill.BackgroundColor3 = colour
			fill.Size = UDim2.fromScale(0.05, 38 * math.max(pull, 0.05) / 60)
			place(fill, 92, 46)
			hand.press(true)
			hand.move(50, 32 + pull * 22, 50, 30)
		end
	end,
	-- Beside the ball the view turns.
	Look = function(parent, device)
		local world = make("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Parent = parent,
		}, {
			piece(50, 8, 190, 26, 4, 0, "9BDCF5", 1),
			piece(20, 20, 60, 16, 8, 0, "78C657", 2),
			piece(84, 21, 70, 14, 7, 0, "6DBE4F", 2),
			piece(50, 12, 2, 18, 1, 0, "FFF8E9", 3),
			piece(57, 7, 14, 8, 1.5, 0, "E4572E", 3),
			piece(10, 13, 13, 13, 6.5, 0, "3F8F3A", 3),
			piece(92, 13, 11, 11, 5.5, 0, "3F8F3A", 3),
		})
		newBall(parent)(50, 34)
		local hand = pointer(parent, device, true)
		return function(time: number)
			local side = math.sin(time * 2 * math.pi)
			world.Position = UDim2.fromScale(side * 0.24, 0)
			hand.press(true)
			hand.move(if device == "Gamepad" then 74 + side * 24 else 50 + side * 28, 48, 74, 48)
		end
	end,
	-- The ball went into the water and comes back.
	Back = function(parent, _)
		field(parent)
		piece(50, 14, 42, 17, 8, 0, "4CB4E8", 2).Parent = parent
		piece(44, 11, 14, 2, 1, 0, "BFEFFF", 3).Parent = parent
		local ball = newBall(parent)
		local button = make("Frame", {
			AnchorPoint = MIDDLE,
			Position = UDim2.fromScale(0.84, 0.74),
			Size = UDim2.fromOffset(38, 38),
			BackgroundColor3 = theme.white,
			ZIndex = 12,
			Parent = parent,
		}, {
			make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			make("UIStroke", { Color = theme.edge, Thickness = 2 }),
			Kit.icon("reset", { size = 24, cut = theme.white }, {
				AnchorPoint = MIDDLE,
				Position = UDim2.fromScale(0.5, 0.5),
			}).gui,
		})
		return function(time: number)
			local out = smooth(time / 0.3)
			local back = smooth((time - 0.6) / 0.25)
			local up = math.sin(back * math.pi) * 10
			ball(50, 46 - out * 32 + back * 32 - up)
			button.BackgroundColor3 = if time > 0.48 and time < 0.64 then theme.gold else theme.white
		end
	end,
}

-- A moving picture. Call `play` with true while it can be seen.
function Pictures.lesson(lesson: Lesson, device: Device, props: Kit.Props?): (Frame, (on: boolean) -> ())
	local gui: Frame = make("Frame", {
		Name = lesson,
		BackgroundColor3 = Color3.fromHex(GRASS),
		ClipsDescendants = true,
	}, { make("UICorner", { CornerRadius = UDim.new(0, theme.roundSmall) }) })
	for name, value in props or {} do
		(gui :: any)[name] = value
	end
	local inner = canvas({ AnchorPoint = MIDDLE, Position = UDim2.fromScale(0.5, 0.5), Parent = gui })
	local draw = SCENES[lesson](inner, device)
	draw(0.5)
	local function play(on: boolean)
		if on and not Kit.calm() then
			Kit.run(gui, math.huge, function()
				draw(os.clock() % SECONDS / SECONDS)
			end)
		else
			Kit.stop(gui)
			draw(0.5)
		end
	end
	gui.Destroying:Once(function()
		Kit.stop(gui)
	end)
	return gui, play
end

return Pictures
