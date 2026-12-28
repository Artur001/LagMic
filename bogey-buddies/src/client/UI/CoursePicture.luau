--!strict
--[[
	A picture of a course for vote cards and lists: its embroidered emblem in front of a small paper
	landscape. Before the emblem was uploaded, the landscape shows something typical instead.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(script.Parent.Parent.Art)
local Content = require(ReplicatedStorage.Shared.Content)
local Kit = require(script.Parent.Kit)

local make = Kit.make

-- x, y (middle), width, height, corner radius, rotation, colour; the picture is 100 x 60.
type Piece = { any }
type Scene = {
	sky: { string }, -- top, bottom
	back: string, -- the hill behind
	front: string, -- the hill in front
	things: { Piece }, -- between the two hills
	lane: string,
}

local SCENES: { [string]: Scene } = {
	clover = {
		sky = { "6EC5FF", "D9F0F5" },
		back = "8FD06A",
		front = "6DBE4F",
		lane = "4E9A3B",
		things = {
			{ 84, 14, 14, 14, 7, 0, "FFCA3A" },
			{ 24, 16, 20, 6, 3, 0, "F4EBD9" },
			{ 30, 12, 11, 8, 4, 0, "F4EBD9" },
			{ 58, 32, 9, 24, 2, 0, "E4572E" },
			{ 58, 19, 11, 7, 3, 0, "B27C48" },
			{ 58, 19, 34, 3.4, 1.4, 30, "F4EBD9" },
			{ 58, 19, 34, 3.4, 1.4, 120, "F4EBD9" },
			{ 58, 19, 5, 5, 2.5, 0, "FFCA3A" },
		},
	},
	frost = {
		sky = { "27496D", "A9DDF5" },
		back = "DCE8F6",
		front = "F4F8FF",
		lane = "2E8296",
		things = {
			{ 20, 10, 2, 2, 1, 0, "FFFFFF" },
			{ 42, 18, 2, 2, 1, 0, "FFFFFF" },
			{ 66, 8, 2, 2, 1, 0, "FFFFFF" },
			{ 88, 20, 2, 2, 1, 0, "FFFFFF" },
			{ 30, 30, 15, 15, 2, 45, "2F6B4F" },
			{ 30, 21, 12, 12, 2, 45, "2F6B4F" },
			{ 30, 14, 8, 8, 1.6, 45, "F4F8FF" },
			{ 70, 34, 18, 18, 9, 0, "FFFFFF" },
			{ 70, 22, 12, 12, 6, 0, "FFFFFF" },
			{ 70, 27.6, 13, 3.4, 1.7, 0, "E8465A" },
			{ 73, 22.4, 6, 2, 1, 8, "FF9A3D" },
			{ 70, 15.4, 9, 5, 1, 0, "27496D" },
		},
	},
	cove = {
		sky = { "FF9A6B", "FFE3A3" },
		back = "1FA6A0",
		front = "F2D49B",
		lane = "2E8F74",
		things = {
			{ 22, 18, 15, 15, 7.5, 0, "FFC83D" },
			{ 60, 22, 2.6, 34, 1, 0, "7A4B26" },
			{ 66, 16, 15, 16, 2, 0, "F4EBD9" },
			{ 53, 20, 9, 11, 2, 0, "FF6B5A" },
			{ 60, 38, 34, 10, 4, 0, "B5793E" },
			{ 60, 34.4, 38, 3.4, 1.4, 0, "1E3A5F" },
		},
	},
	manor = {
		sky = { "2B2350", "7A56AE" },
		back = "3E5F4A",
		front = "4F7D5C",
		lane = "2B2350",
		things = {
			{ 78, 15, 18, 18, 9, 0, "E9E2CF" },
			{ 38, 30, 24, 26, 2, 0, "3A2A63" },
			{ 38, 17, 19, 19, 2, 45, "3A2A63" },
			{ 33, 28, 5, 8, 2.4, 0, "FF8B3D" },
			{ 43, 28, 5, 8, 2.4, 0, "FF8B3D" },
			{ 66, 32, 13, 17, 6.4, 0, "9FFFD0" },
			{ 63.4, 29, 2.4, 3.4, 1.2, 0, "2B2350" },
			{ 68.6, 29, 2.4, 3.4, 1.2, 0, "2B2350" },
		},
	},
	nebula = {
		sky = { "0E1030", "3E3A86" },
		back = "2C3168",
		front = "4850A8",
		lane = "22E3FF",
		things = {
			{ 14, 12, 2.4, 2.4, 1.2, 0, "FFFFFF" },
			{ 36, 8, 1.8, 1.8, 0.9, 0, "22E3FF" },
			{ 88, 26, 2.4, 2.4, 1.2, 0, "FFFFFF" },
			{ 54, 20, 1.8, 1.8, 0.9, 0, "B6FF4A" },
			{ 74, 16, 19, 19, 9.5, 0, "FF4FD8" },
			{ 74, 16, 34, 3.4, 1.7, -18, "FF9A3D" },
			{ 32, 26, 11, 24, 5.5, 14, "C9D2F0" },
			{ 33.4, 21, 5, 5, 2.5, 0, "22E3FF" },
			{ 27.6, 38, 4, 7, 2, 14, "FF9A3D" },
		},
	},
}

local function sceneOf(course: Content.Course): Scene
	local known = SCENES[course.id]
	if known then
		return known
	end
	-- A course that was added later: its own colours.
	return {
		sky = { "6EC5FF", "D9F0F5" },
		back = course.accent,
		front = course.flag,
		lane = "4E9A3B",
		things = {},
	}
end

local function draw(piece: Piece, order: number): Frame
	local x, y, w, h, round, turn, colour = table.unpack(piece :: any)
	return make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x / 100, y / 60),
		Size = UDim2.fromScale(w / 100, h / 60),
		Rotation = turn,
		BackgroundColor3 = Color3.fromHex(colour),
		ZIndex = order,
	}, { make("UICorner", { CornerRadius = UDim.new(math.min(round / math.min(w, h), 0.5), 0) }) })
end

-- Give it a size of about 5 : 3. `radius`: of the two upper corners, in units.
local function picture(course: Content.Course, props: Kit.Props?, radius: number?): Frame
	local scene = sceneOf(course)
	local corner = make("UICorner", { CornerRadius = UDim.new(0, 0) })
	corner.TopLeftRadius = UDim.new(0, radius or 0)
	corner.TopRightRadius = UDim.new(0, radius or 0)
	local gui = make("Frame", {
		Name = "Picture",
		BackgroundColor3 = Color3.new(1, 1, 1),
		ClipsDescendants = true,
	}, {
		corner,
		make("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.fromHex(scene.sky[1]), Color3.fromHex(scene.sky[2])),
		}),
		draw({ 22, 62, 90, 56, 28, 0, scene.back }, 1),
	})
	for index, piece in scene.things do
		draw(piece, index + 1).Parent = gui
	end
	local front = #scene.things + 2
	draw({ 74, 72, 130, 60, 30, 0, scene.front }, front).Parent = gui
	draw({ 58, 54, 46, 7, 3.5, -7, scene.lane }, front + 1).Parent = gui
	draw({ 76, 51.6, 5, 2, 1, -7, "1C1626" }, front + 2).Parent = gui
	draw({ 76, 43, 1.6, 17, 0.8, 0, "FFF8E9" }, front + 2).Parent = gui
	draw({ 80.6, 37.6, 9, 6, 1.2, 0, course.flag }, front + 2).Parent = gui
	draw({ 42, 53.4, 4, 4, 2, 0, "FFFFFF" }, front + 2).Parent = gui
	for name, value in props or {} do
		gui[name] = value
	end

	task.spawn(function()
		local image = Art.get():image(`emblem_{course.id}`)
		if image and gui.Parent then
			make("ImageLabel", {
				Name = "Emblem",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.92, 0.92),
				Image = image,
				ScaleType = Enum.ScaleType.Fit,
				ZIndex = front + 5,
				Parent = gui,
			})
		end
	end)
	return gui
end

return picture
