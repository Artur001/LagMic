--!strict
--[[
	The buttons under the thumb: put the ball back, look around, react, use the party item; and, for
	somebody who plays alone, restart and skip. For left-handed players everything changes sides.
	What cannot be undone (the ball goes back, the hole starts again or is over) wants to be held, whatever the hand holds.
]]

local Kit = require(script.Parent.Parent.Kit)

local make = Kit.make

local BUTTON, GAP = 56, 10
local EDGE, BOTTOM = 12, 20
local ITEM = 78
local REACTION = 50
local REACTIONS = { "confetti", "horn", "clap", "wave", "dance", "aww" }
local ITEM_NEWS_SECONDS = 4
local NEWS = 196 -- width of the message about an item
local HOLD_BALL, HOLD_HOLE = 0.4, 0.5 -- seconds; the first one as with the key in Controls
local Code = Enum.KeyCode

export type Item = { name: string, icon: string, text: string }

export type Shown = {
	putBack: boolean,
	canPutBack: boolean,
	look: boolean,
	looking: boolean, -- the free camera is on
	react: boolean,
	alone: boolean, -- restart and skip
}

export type Actions = {
	show: (shown: Shown) -> (),
	mirror: (left: boolean) -> (),
	setItem: (item: Item?) -> (),
	itemUsed: () -> (), -- the button gives way
	restItem: (resting: boolean) -> (), -- it cannot be used now: the button stays, but no longer calls for a thumb
	toggleReactions: (open: boolean?) -> (),
	restReactions: (seconds: number) -> (), -- none is left, the next one grows back
	reactions: { string },
	putBack: Kit.Button,
	restart: Kit.Button,
	skip: Kit.Button,
}

local Actions = {}

function Actions.new(
	parent: Instance,
	on: {
		putBack: () -> (),
		look: () -> (),
		react: (kind: string) -> (),
		restart: () -> (),
		skip: () -> (),
		useItem: () -> (),
		tooShort: () -> (), -- something was only tapped that wants to be held
	}
): Actions
	local onLeft = false
	local open = false
	local item: Item? = nil

	local function big(
		name: string,
		icon: string,
		tip: string,
		pad: Enum.KeyCode,
		key: string,
		onClick: () -> (),
		hold: number?
	): Kit.Button
		local button = Kit.button({
			icon = icon,
			round = true,
			hold = hold,
			onTap = on.tooShort,
			onClick = onClick,
			props = { Name = name, Size = UDim2.fromOffset(BUTTON, BUTTON + 2), Parent = parent },
		})
		Kit.tooltip(button.gui, tip)
		Kit.hint(button.gui, pad, key)
		return button
	end
	local putBack =
		big("PutBack", "reset", "Put the ball back (hold R)", Code.ButtonX, "R", on.putBack, HOLD_BALL)
	local look = big("Look", "camera", "Look around (F)", Code.ButtonY, "F", on.look)
	local toggleReactions: (boolean?) -> ()
	local resting = false -- all reactions are used up, the button grows back with the next one
	local react = big("React", "emote", "Cheer (G)", Code.DPadUp, "G", function()
		toggleReactions()
	end)

	-- The party item ---------------------------------------------------------------
	local itemRests = false
	local use = Kit.button({
		icon = "mystery",
		round = true,
		kind = "main",
		onClick = on.useItem,
		props = {
			Name = "UseItem",
			Size = UDim2.fromOffset(ITEM, ITEM + 3),
			Visible = false,
			Parent = parent,
		},
	})
	Kit.tooltip(use.gui, "Use it (E)")
	Kit.hint(use.gui, Code.ButtonR2, "E")
	local news = Kit.panel({
		stitched = false,
		padding = 0,
		props = {
			Name = "ItemNews",
			Size = UDim2.fromOffset(NEWS, 58),
			AutomaticSize = Enum.AutomaticSize.Y, -- for those who read large letters
			Visible = false,
			Active = false,
			Parent = parent,
		},
	}).gui
	local newsWords = make("Frame", {
		Name = "Words",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(NEWS, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 2,
		Parent = news,
	}, {
		make("UIPadding", {
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 12),
			PaddingTop = UDim.new(0, 6),
			PaddingBottom = UDim.new(0, 6),
		}),
		make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local newsTitle = Kit.text("title", "", {
		TextSize = 16,
		LayoutOrder = 1,
		Parent = newsWords,
	})
	local newsText = Kit.text("body", "", {
		TextSize = 13,
		TextColor3 = Kit.theme.muted,
		Size = UDim2.fromOffset(NEWS - 24, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 2,
		Parent = newsWords,
	})

	-- Reactions ------------------------------------------------------------------
	local tray = Kit.panel({
		stitched = false,
		padding = 0,
		props = {
			Name = "Reactions",
			Size = UDim2.fromOffset(#REACTIONS * (REACTION + 6) + 14, REACTION + 18),
			Visible = false,
			ZIndex = 5,
			Parent = parent,
		},
	}).gui
	for index, kind in REACTIONS do
		local button = Kit.button({
			icon = kind,
			round = true,
			sound = "",
			onClick = function()
				toggleReactions(false)
				on.react(kind)
			end,
			props = {
				Name = kind,
				Position = UDim2.fromOffset(10 + (index - 1) * (REACTION + 6), 8),
				Size = UDim2.fromOffset(REACTION, REACTION + 2),
				ZIndex = 2,
				Parent = tray,
			},
		})
		Kit.hint(button.gui, nil, tostring(index))
	end
	local leaveTray: (() -> ())? = nil
	function toggleReactions(wanted: boolean?)
		local new = if wanted == nil then not open else wanted
		if new == open then
			return
		elseif new and resting then
			Kit.sound("item_denied")
			return
		end
		open = new
		-- They take the place of the party item for that moment.
		use.gui.Visible = item ~= nil and not open
		news.Visible = false
		if open then
			Kit.sound("ui_open")
			Kit.appear(tray, 0.25)
			if Kit.focus.usesGamepad() then
				leaveTray = Kit.focus.enter(tray, function()
					toggleReactions(false)
				end)
			end
		else
			tray.Visible = false
			if leaveTray then
				leaveTray()
				leaveTray = nil
			end
		end
	end

	-- Alone ----------------------------------------------------------------------
	local function small(
		name: string,
		icon: string,
		pad: Enum.KeyCode,
		key: string,
		onClick: () -> ()
	): Kit.Button
		local button = Kit.button({
			text = name,
			icon = icon,
			size = "small",
			hold = HOLD_HOLE,
			onTap = on.tooShort,
			onClick = onClick,
			props = { Name = name },
		})
		Kit.hint(button.gui, pad, key)
		return button
	end
	local restart = small("Restart", "restart", Code.DPadLeft, "T", on.restart)
	local skip = small("Skip", "skip", Code.DPadRight, "N", on.skip)
	local solo = make("Frame", {
		Name = "Alone",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		Parent = parent,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, GAP),
		}),
		restart.gui,
		skip.gui,
	})

	-- Places -----------------------------------------------------------------------
	local function at(gui: GuiObject, x: number, y: number)
		-- x and y: distance from the lower corner of the hand's side
		local side = if onLeft then 0 else 1
		gui.AnchorPoint = Vector2.new(side, 1)
		gui.Position = UDim2.new(side, if onLeft then EDGE + x else -EDGE - x, 1, -BOTTOM - y)
	end
	local function arrange()
		local x = 0
		for _, button in { putBack, look, react } do
			at(button.gui, x, 0)
			if button.gui.Visible then
				x += BUTTON + GAP
			end
		end
		at(tray, 0, BUTTON + GAP + 4)
		at(use.gui, 0, BUTTON + GAP + 4)
		at(news, ITEM + GAP, BUTTON + GAP + 14)
		solo.AnchorPoint = Vector2.new(if onLeft then 1 else 0, 1)
		solo.Position = UDim2.new(if onLeft then 1 else 0, if onLeft then -EDGE else EDGE, 1, -BOTTOM)
	end
	arrange()

	return {
		reactions = REACTIONS,
		putBack = putBack,
		restart = restart,
		skip = skip,
		show = function(shown)
			putBack.gui.Visible = shown.putBack
			putBack.setEnabled(shown.canPutBack)
			look.gui.Visible = shown.look
			look.setKind(if shown.looking then "main" else "plain")
			react.gui.Visible = shown.react
			solo.Visible = shown.alone
			if not shown.react then
				toggleReactions(false)
			end
			arrange()
		end,
		mirror = function(left: boolean)
			onLeft = left
			arrange()
		end,
		setItem = function(new: Item?)
			item = new
			use.gui.Visible = new ~= nil and not open
			news.Visible = false
			if new then
				use.setIcon(if Kit.hasIcon(new.icon) then new.icon else "mystery")
				newsTitle.Text = new.name
				newsText.Text = new.text
				if not open then
					Kit.appear(use.gui)
					Kit.appear(news)
				end
				task.delay(ITEM_NEWS_SECONDS, function()
					if item == new then
						news.Visible = false
					end
				end)
			end
		end,
		itemUsed = function()
			news.Visible = false
			Kit.pop(use.gui, 0.8)
		end,
		restItem = function(rests: boolean)
			if rests ~= itemRests then
				itemRests = rests
				use.setKind(if rests then "plain" else "main")
				Kit.fade(use.gui, if rests then 0.5 else 1, 0)
			end
		end,
		toggleReactions = toggleReactions,
		restReactions = function(seconds: number)
			if not resting then
				resting = true
				Kit.regrow(react.gui, seconds, function()
					resting = false
				end)
			end
		end,
	}
end

return Actions
