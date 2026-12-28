--!strict
--[[
	The three best and the player, small, at the right edge. A tap opens the score card.
]]

local Kit = require(script.Parent.Parent.Kit)
local Racer = require(script.Parent.Parent.Racer)
local State = require(script.Parent.Parent.Parent.Controllers.State)

local make = Kit.make

local WIDTH, WIDE = 176, 252 -- on a phone, and where there is room for whole names
local ROW, HEADER = 25, 26
local NAME = 44 -- where names begin
local EDGE, GAP = 5, 3 -- right of the score, and between it, the tick and the name
local TOP = 3

export type Ranking = {
	gui: TextButton,
	update: () -> (),
}

type Row = {
	gui: Frame,
	place: TextLabel,
	avatar: any,
	name: TextLabel,
	score: TextLabel,
	done: Kit.Icon,
	nap: TextLabel, -- somebody who has left the device alone
	mine: Frame,
}

local function newRow(index: number, parent: Instance): Row
	local place = Kit.text("title", "", {
		TextSize = 14,
		TextColor3 = Kit.theme.muted,
		Size = UDim2.new(0, 18, 1, 0),
	})
	local avatar = Kit.avatar(nil, 19, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 21, 0.5, 0),
	})
	local name = Kit.text("strong", "", {
		TextSize = 14,
		Position = UDim2.fromOffset(NAME, 0),
		Size = UDim2.fromScale(0.5, 1), -- the real one comes with the name
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local score = Kit.text("title", "", {
		Name = "Score",
		TextSize = 15,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 2,
	})
	local done = Kit.icon("check", { size = 12, colour = Kit.theme.good }, { LayoutOrder = 1 })
	local nap = Kit.text("title", "Zzz", {
		Name = "Nap",
		TextSize = 12,
		TextColor3 = Kit.theme.info,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 1,
		Rotation = -10,
		Visible = false,
	})
	-- A time or a large letter needs more room than "+2": the name gets what is left.
	local layout = make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, GAP),
	})
	local right = make("Frame", {
		Name = "Right",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -EDGE, 1, 0),
	}, { layout, score, done.gui, nap })
	local function fit()
		local used = layout.AbsoluteContentSize.X / Kit.display.factor
		name.Size = UDim2.new(1, -NAME - GAP - EDGE - used, 1, 0)
	end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
	fit()
	local mine = make("Frame", {
		Name = "Mine",
		BackgroundColor3 = Kit.theme.shade,
		Position = UDim2.fromOffset(-2, 1),
		Size = UDim2.new(1, 4, 1, -2),
		ZIndex = 0,
	}, { make("UICorner", { CornerRadius = UDim.new(0, 8) }) })
	local gui = make("Frame", {
		Name = `Row{index}`,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(9, HEADER + (index - 1) * ROW),
		Size = UDim2.new(1, -18, 0, ROW),
		Visible = false,
		ZIndex = 2,
		Parent = parent,
	}, { mine, place, avatar.gui, name, right })
	return {
		gui = gui,
		place = place,
		avatar = avatar,
		name = name,
		score = score,
		done = done,
		nap = nap,
		mine = mine,
	}
end

local Ranking = {}

function Ranking.new(parent: Instance, onClick: () -> ()): Ranking
	local face = Kit.panel({
		stitched = false,
		padding = 0,
		props = { Size = UDim2.fromScale(1, 1), Active = false },
	}).gui
	local gui: TextButton = make("TextButton", {
		Name = "Ranking",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, Kit.display.top),
		Size = UDim2.fromOffset(WIDTH, 100),
		Activated = onClick,
		Parent = parent,
	}, { face })
	local mode = Kit.icon("classic", { size = 16 }, {
		Position = UDim2.fromOffset(10, 6),
		ZIndex = 2,
		Parent = face,
	})
	local title = Kit.text("strong", "", {
		TextSize = 14,
		TextColor3 = Kit.theme.muted,
		Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -60, 0, HEADER + 2),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 2,
		Parent = face,
	})
	Kit.icon("arrow_down", { size = 13, colour = Kit.theme.muted }, {
		Position = UDim2.new(1, -23, 0, 8),
		ZIndex = 2,
		Parent = face,
	})
	Kit.tooltip(gui, "Score card (hold Tab)")
	Kit.hint(gui, Enum.KeyCode.ButtonSelect, "Tab", UDim2.fromOffset(-10, 14))
	local rows: { Row } = {}
	for i = 1, TOP + 1 do
		rows[i] = newRow(i, face)
	end

	local function show(row: Row, record: State.Record)
		local place = record:GetAttribute("Place") :: number? or 0
		local status = record:GetAttribute("Status")
		row.place.Text = if place > 0 then tostring(place) else ""
		row.avatar.set(Racer.who(record))
		row.name.Text = Racer.name(record)
		row.score.Text = Racer.standing(record, Racer.mode())
		local done = status ~= "Playing" and status ~= "Waiting" and State.get("Phase") == "Play"
		local naps = not done and record:GetAttribute("Idle") == true
		row.done.gui.Visible = done
		row.nap.Visible = naps
		row.mine.Visible = Racer.isMe(record)
		row.gui.Visible = true
	end

	local ranking = {
		gui = gui,
		update = function()
			local current = Racer.mode()
			mode.set(current.icon)
			title.Text = `{current.name} · {State.get("HoleNumber") or 1}/{State.get("HoleCount") or 9}`
			local list = Racer.sorted()
			local shown = 0
			for index, record in list do
				if index <= TOP or Racer.isMe(record) or (index == TOP + 1 and #list == TOP + 1) then
					shown += 1
					show(rows[shown], record)
				end
				if shown == #rows then
					break
				end
			end
			for index = shown + 1, #rows do
				rows[index].gui.Visible = false
			end
			gui.Size =
				UDim2.fromOffset(if Kit.display.isCompact() then WIDTH else WIDE, HEADER + shown * ROW + 8)
		end,
	}
	Kit.display.changed:connect(function()
		gui.Position = UDim2.new(1, -10, 0, Kit.display.top)
		ranking.update()
	end)
	return ranking
end

return Ranking
