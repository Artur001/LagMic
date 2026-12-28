--!strict
--[[
	The line at the bottom for people who do not play right now: whom they are watching, with arrows to
	switch, and for late joiners when they can start.
]]

local Kit = require(script.Parent.Parent.Kit)
local Racer = require(script.Parent.Parent.Racer)
local State = require(script.Parent.Parent.Parent.Controllers.State)

local make = Kit.make

local BUTTON = 48

export type Watching = {
	show: (record: State.Record?, arrows: boolean, waiting: boolean) -> (),
}

local Watching = {}

function Watching.new(parent: Instance, onStep: (step: number) -> ()): Watching
	local gui = make("Frame", {
		Name = "Watching",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -20),
		Size = UDim2.fromOffset(280, 50),
		Visible = false,
		Parent = parent,
	})
	local function arrow(icon: string, side: number, step: number): Kit.Button
		return Kit.button({
			icon = icon,
			round = true,
			onClick = function()
				onStep(step)
			end,
			props = {
				Name = icon,
				AnchorPoint = Vector2.new(side, 0),
				Position = UDim2.fromScale(side, 0),
				Size = UDim2.fromOffset(BUTTON, BUTTON + 2),
				Parent = gui,
			},
		})
	end
	local previous = arrow("arrow_left", 0, -1)
	local following = arrow("arrow_right", 1, 1)
	Kit.hint(previous.gui, Enum.KeyCode.ButtonL1, "Q")
	Kit.hint(following.gui, Enum.KeyCode.ButtonR1, "E")
	local plate = Kit.panel({
		stitched = false,
		padding = 0,
		props = {
			Name = "Who",
			Active = false,
			Position = UDim2.fromOffset(BUTTON + 6, 2),
			Size = UDim2.new(1, -2 * BUTTON - 12, 0, 44),
			Parent = gui,
		},
	}).gui
	local avatar = Kit.avatar(nil, 28, {
		Position = UDim2.fromOffset(9, 8),
		ZIndex = 2,
		Parent = plate,
	})
	Kit.text("strong", "Watching", {
		TextSize = 12,
		TextColor3 = Kit.theme.muted,
		Position = UDim2.fromOffset(46, 5),
		ZIndex = 2,
		Parent = plate,
	})
	local name = Kit.text("title", "", {
		TextSize = 16,
		Position = UDim2.fromOffset(46, 18),
		Size = UDim2.new(1, -54, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 2,
		Parent = plate,
	})
	local note = Kit.chip({
		text = "You start with the next hole",
		icon = "clock",
		colour = Kit.theme.info,
		size = 16,
		props = {
			Name = "Waiting",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -20),
			Visible = false,
			Parent = parent,
		},
	}).gui

	return {
		show = function(record, arrows, waiting)
			gui.Visible = record ~= nil
			if record then
				avatar.set(Racer.who(record))
				name.Text = Racer.name(record)
				previous.gui.Visible = arrows
				following.gui.Visible = arrows
			end
			note.Visible = waiting
			note.Position = UDim2.new(0.5, 0, 1, if record then -78 else -20)
		end,
	}
end

return Watching
