--!strict
--[[
	The line at the bottom for people who have nothing to do on this hole any more: whom they are watching, with arrows to
	switch, the big button for a practice ball, and for late joiners when they can start. The button takes the place of
	that after a while; there is no room for both on a phone, the ball we watch lies right above. While the practice ball
	rolls the line says that it is just for fun and for whom we wait, and has the way back to watching.
]]

local Device = require(script.Parent.Parent.Parent.Device)
local Kit = require(script.Parent.Parent.Kit)
local Racer = require(script.Parent.Parent.Racer)
local State = require(script.Parent.Parent.Parent.Controllers.State)

local make = Kit.make

local BUTTON = 48
local WIDTH = 280
local ASIDE = 28 -- on a phone there are three buttons on the right while a ball is played
-- The picture in a headset is narrow, and the buttons on the right need their place. While a ball is played they are three.
local VR_ASIDE, VR_PLAY_ASIDE = 60, 100
local EDGE, ABOVE = 20, 76 -- from the lower edge of the screen, without and with the line below it

export type Shown = {
	seen: State.Record?, -- whom we watch
	arrows: boolean,
	waiting: boolean, -- came too late for this hole
	offered: boolean, -- a practice ball can be had
	practising: boolean,
	waitFor: number, -- how many people still play
	last: State.Record?, -- one of them
}

export type Watching = {
	show: (shown: Shown) -> (),
	mirror: (left: boolean) -> (), -- the buttons are on the left
}

local Watching = {}

local function line(name: string, parent: Instance): Frame
	return make("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -EDGE),
		Size = UDim2.fromOffset(WIDTH, 50),
		Visible = false,
		Parent = parent,
	})
end

-- Two short lines on paper, with room for a picture on the left.
local function plate(parent: Instance, from: number, width: UDim2): (Frame, TextLabel, TextLabel)
	local gui = Kit.panel({
		stitched = false,
		padding = 0,
		props = {
			Name = "Plate",
			Active = false,
			Position = UDim2.fromOffset(from, 2),
			Size = width,
			Parent = parent,
		},
	}).gui
	local small = Kit.text("strong", "", {
		TextSize = 12,
		TextColor3 = Kit.theme.muted,
		Position = UDim2.fromOffset(46, 5),
		Size = UDim2.new(1, -54, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 2,
		Parent = gui,
	})
	local large = Kit.text("title", "", {
		TextSize = 16,
		Position = UDim2.fromOffset(46, 18),
		Size = UDim2.new(1, -54, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 2,
		Parent = gui,
	})
	return gui, small, large
end

-- A ball inside a turning arrow: once more. Says it without words.
local function ballAgain(symbol: Instance, size: number)
	Kit.icon("ball", { size = size }, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 3,
		Parent = symbol,
	})
end

local function waitingFor(shown: Shown): string
	if shown.waitFor == 0 then
		return "Everybody is in!"
	elseif shown.waitFor == 1 and shown.last then
		return `{Racer.name(shown.last)} is still playing`
	end
	return `{shown.waitFor} are still playing`
end

function Watching.new(
	parent: Instance,
	on: { step: (step: number) -> (), practise: () -> (), stop: () -> () }
): Watching
	local gui = line("Watching", parent)
	local function arrow(icon: string, side: number, step: number): Kit.Button
		return Kit.button({
			icon = icon,
			round = true,
			onClick = function()
				on.step(step)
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
	local who, title, name = plate(gui, BUTTON + 6, UDim2.new(1, -2 * BUTTON - 12, 0, 44))
	title.Text = "Watching"
	local avatar = Kit.avatar(nil, 28, {
		Position = UDim2.fromOffset(9, 8),
		ZIndex = 2,
		Parent = who,
	})

	local practise = Kit.button({
		text = "Play on for fun",
		icon = "restart",
		kind = "main",
		size = if Kit.display.isCompact() then "normal" else "large", -- a phone needs the room for the ball we watch
		onClick = on.practise,
		props = { Name = "Practise", AnchorPoint = Vector2.new(0.5, 1), Visible = false, Parent = parent },
	})
	if practise.icon then
		ballAgain(practise.icon.gui, 11)
	end
	Kit.hint(practise.gui, Enum.KeyCode.ButtonA, "Space")

	local fun = line("Practice", parent)
	local paper, headline, news = plate(fun, 0, UDim2.new(1, -BUTTON - 6, 0, 44))
	ballAgain(
		Kit.icon("restart", { size = 30 }, { Position = UDim2.fromOffset(8, 7), ZIndex = 2, Parent = paper }).gui,
		12
	)
	local back = Kit.button({
		icon = "eye",
		round = true,
		onClick = on.stop,
		props = {
			Name = "Watch",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromOffset(BUTTON, BUTTON + 2),
			Parent = fun,
		},
	})
	Kit.tooltip(back.gui, "Watch the others (Q)")
	Kit.hint(back.gui, Enum.KeyCode.ButtonB, "Q")

	local note = Kit.chip({
		text = "You start with the next hole",
		icon = "clock",
		colour = Kit.theme.info,
		size = 16,
		props = {
			Name = "Waiting",
			AnchorPoint = Vector2.new(0.5, 1),
			Visible = false,
			Parent = parent,
		},
	}).gui

	local offered, waitedFor = false, 0
	local mirrored = false
	local function dodge()
		local aside = if Device.vr then VR_PLAY_ASIDE elseif Kit.display.isCompact() then ASIDE else 0
		fun.Position = UDim2.new(0.5, if mirrored then aside else -aside, 1, -EDGE)
	end
	Kit.display.changed:connect(dodge)
	dodge()
	if Device.vr then
		gui.Position -= UDim2.fromOffset(VR_ASIDE, 0)
	end

	return {
		mirror = function(left)
			mirrored = left
			dodge()
		end,
		show = function(shown)
			local seen = if shown.practising then nil else shown.seen
			gui.Visible = seen ~= nil
			if seen then
				avatar.set(Racer.who(seen))
				name.Text = Racer.name(seen)
				previous.gui.Visible = shown.arrows
				following.gui.Visible = shown.arrows
			end

			local below = if seen or shown.practising then ABOVE else EDGE
			practise.gui.Position = UDim2.new(0.5, 0, 1, -below)
			if shown.offered ~= offered then
				offered = shown.offered
				practise.gui.Visible = offered
				if offered then
					practise.setText(if shown.waiting then "Play for fun" else "Play on for fun")
					Kit.appear(practise.gui)
				end
			end

			fun.Visible = shown.practising
			if shown.practising then
				headline.Text = if shown.waiting then "The next hole counts" else "Just for fun"
				news.Text = waitingFor(shown)
				if shown.waitFor < waitedFor then
					Kit.pop(paper, 1.12) -- somebody is in, and soon the hole goes on
				end
			end
			waitedFor = shown.waitFor

			note.Visible = shown.waiting and not offered and not shown.practising
			note.Position = UDim2.new(0.5, 0, 1, -below)
		end,
	}
end

return Watching
