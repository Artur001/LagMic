--!strict
--[[
	A scrolling list for any number of rows. Only the rows that can be seen exist; they are used again
	for others while the list scrolls. With `columns` it becomes a grid.
]]

local Screen = require(script.Parent.Screen)
local make = require(script.Parent.Make)

export type List = {
	gui: ScrollingFrame,
	set: (items: { any }) -> (), -- shows these items
	refresh: () -> (), -- the items are the same, but something in them changed
	reveal: (index: number) -> (), -- scrolls there
}

-- `create` makes an empty row; `fill` shows an item in it. A row is any table with its instance in `gui`.
local function new<Row>(options: {
	rowHeight: number,
	gap: number?,
	columns: number?,
	create: () -> Row & { gui: GuiObject },
	fill: (row: Row, item: any, index: number) -> (),
	props: make.Props?,
}): List
	local gap = options.gap or 6
	local pitch = options.rowHeight + gap
	local columns = options.columns or 1
	local items: { any } = {}
	local rows: { [number]: any } = {} -- by index of the item they show
	local spare: { any } = {}

	local gui: ScrollingFrame = make("ScrollingFrame", { Name = "List", Size = UDim2.fromScale(1, 1) })
	for name, value in options.props or {} do
		(gui :: any)[name] = value
	end

	local function update()
		local top = gui.CanvasPosition.Y / Screen.factor
		local height = gui.AbsoluteWindowSize.Y / Screen.factor
		local first = math.max(math.floor(top / pitch), 0) * columns + 1
		local last = math.min((math.floor((top + height) / pitch) + 1) * columns, #items)
		for index, row in rows do
			if index < first or index > last then
				rows[index] = nil
				row.gui.Visible = false
				table.insert(spare, row)
			end
		end
		for index = first, last do
			if not rows[index] then
				local row = table.remove(spare)
				if not row then
					row = options.create()
					row.gui.Parent = gui
				end
				local column, line = (index - 1) % columns, (index - 1) // columns
				row.gui.Position =
					UDim2.new(column / columns, if column > 0 then gap / 2 else 0, 0, line * pitch)
				row.gui.Size =
					UDim2.new(1 / columns, if columns > 1 then -gap / 2 else 0, 0, options.rowHeight)
				row.gui.LayoutOrder = index
				row.gui.Visible = true
				rows[index] = row
				options.fill(row, items[index], index)
			end
		end
	end

	gui:GetPropertyChangedSignal("CanvasPosition"):Connect(update)
	gui:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(update)

	local function refresh()
		for index, row in rows do
			if items[index] ~= nil then
				options.fill(row, items[index], index)
			end
		end
	end
	return {
		gui = gui,
		refresh = refresh,
		set = function(newItems: { any })
			items = newItems
			gui.CanvasSize = UDim2.fromOffset(0, math.max(math.ceil(#items / columns) * pitch - gap, 0))
			update()
			refresh()
		end,
		reveal = function(index: number)
			local line = (index - 1) // columns
			local height = gui.AbsoluteWindowSize.Y / Screen.factor
			local top = math.max(line * pitch - (height - options.rowHeight) / 2, 0)
			gui.CanvasPosition = Vector2.new(0, top * Screen.factor)
		end,
	}
end

return new
