--!strict
-- What the others just did, in a corner: "Ana · Eagle". At most three lines, each for a few seconds.

local Kit = require(script.Parent.Parent.Kit)
local Racer = require(script.Parent.Parent.Racer)
local State = require(script.Parent.Parent.Parent.Controllers.State)

local make = Kit.make

local SECONDS = 4.5
local LINES = 3
local ROW = 30

export type Feed = {
	gui: Frame,
	add: (record: State.Record, words: string, icon: string?) -> (),
	clear: () -> (),
	mirror: (right: boolean) -> (), -- which side it is on
	lift: (units: number) -> (), -- room for something below it
}

local Feed = {}

function Feed.new(parent: Instance): Feed
	local lines: { Frame } = {} -- newest last
	local right = false
	local raised = 0
	local gui = make("Frame", {
		Name = "Feed",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(250, LINES * ROW),
		Parent = parent,
	})

	local function arrange()
		for index, line in lines do
			local side = if right then 1 else 0
			line.AnchorPoint = Vector2.new(side, 1)
			Kit.tween(line, 0.18, { Position = UDim2.new(side, 0, 1, -(#lines - index) * ROW) })
		end
	end
	local function place()
		local side = if right then 1 else 0
		gui.AnchorPoint = Vector2.new(side, 1)
		gui.Position = UDim2.new(side, if right then -12 else 12, 1, -22 - raised)
	end
	place()

	local function remove(line: Frame)
		local index = table.find(lines, line)
		if index then
			table.remove(lines, index)
			line:Destroy()
			arrange()
		end
	end

	return {
		gui = gui,
		add = function(record, words, icon)
			while #lines >= LINES do
				remove(lines[1])
			end
			local name = Kit.text("strong", Racer.name(record), {
				AutoLocalize = false,
				TextSize = 14,
				TextColor3 = Kit.theme.muted,
				LayoutOrder = 2,
			})
			-- Nobody may push the news out of the picture with a long name.
			if utf8.len(name.Text) and (utf8.len(name.Text) :: number) > 14 then
				name.AutomaticSize = Enum.AutomaticSize.None
				name.Size = UDim2.fromOffset(104, 18)
				name.TextTruncate = Enum.TextTruncate.AtEnd
				name.TextXAlignment = Enum.TextXAlignment.Left
			end
			local line = make("Frame", {
				Name = "News",
				BackgroundTransparency = 0.06,
				Size = UDim2.fromOffset(0, ROW - 4),
				AutomaticSize = Enum.AutomaticSize.X,
				Position = UDim2.new(if right then 1 else 0, if right then 60 else -60, 1, 0),
				Parent = gui,
			}, {
				make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 12) }),
				make("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 6),
				}),
				Kit.avatar(Racer.who(record), 18, { LayoutOrder = 1 }).gui,
				name,
				Kit.text("title", words, { TextSize = 15, LayoutOrder = 3 }),
				icon and Kit.icon(icon, { size = 16 }, { LayoutOrder = 4 }).gui,
			})
			table.insert(lines, line)
			arrange()
			task.delay(SECONDS, remove, line)
		end,
		clear = function()
			while lines[1] do
				remove(lines[1])
			end
		end,
		mirror = function(toRight: boolean)
			right = toRight
			place()
			arrange()
		end,
		lift = function(units: number)
			if units ~= raised then
				raised = units
				place()
			end
		end,
	}
end

return Feed
