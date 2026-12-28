--!strict
--[[
	Icons by name. They come from our icon sheet when it was uploaded, otherwise they are put together
	from boxes (Shapes.luau). Icons that were made before it was certain whether the sheet can be had change by themselves.
]]

local Art = require(script.Parent.Parent.Parent.Art)
local Shapes = require(script.Parent.Shapes)
local Theme = require(script.Parent.Theme)
local make = require(script.Parent.Make)

export type Look = {
	size: number?, -- units, 24 by default
	colour: Color3?,
	plain: boolean?, -- use `colour` even for a coin or a star, which are golden otherwise
	cut: Color3?, -- colour of what is behind it, for the holes in a picture made of boxes
}
export type Icon = {
	gui: Frame,
	set: (name: string) -> (),
	colour: (colour: Color3, cut: Color3?) -> (),
}

-- Things that have a colour of their own.
local COLOURS: { [string]: Color3 } = {
	coin = Theme.gold,
	star = Theme.gold,
	crown = Theme.gold,
	trophy = Theme.gold,
	medal_gold = Theme.gold,
	medal_silver = Theme.darker(Theme.silver, 0.32), -- must be seen on paper, too
	medal_bronze = Theme.bronze,
}

local library: any = nil
local early: { () -> () }? = {}
task.spawn(function()
	local own = Art.get()
	library = own
	local sheet: string? = nil
	local function redraw()
		local now = own:image("icons")
		if now ~= sheet then
			sheet = now
			for _, callback in early or {} do
				callback()
			end
		end
	end
	redraw()
	-- On a slow connection the answer about the sheet comes later than anybody should wait for.
	own.changed:connect(redraw)
	Art.settle()
	early = nil
end)

local function drawPiece(piece: Shapes.Piece, colour: Color3, cut: Color3): Instance
	local faded = if piece.tone == 2 then 0.45 else 0
	local shown = if piece.tone == 3 then cut else colour
	local place = {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(piece.x / 24, piece.y / 24),
		Size = UDim2.fromScale(piece.w / 24, piece.h / 24),
		Rotation = piece.turn,
	}
	if piece.text then
		return make("TextLabel", {
			AnchorPoint = place.AnchorPoint,
			Position = place.Position,
			Size = place.Size,
			Text = piece.text,
			TextScaled = true,
			FontFace = Theme.fonts.title,
			TextColor3 = shown,
			TextTransparency = faded,
		})
	end
	local shorter = math.min(piece.w, piece.h)
	local corner = make("UICorner", { CornerRadius = UDim.new(math.min(piece.round / shorter, 0.5), 0) })
	local frame = make("Frame", place, { corner })
	if piece.line > 0 then
		-- The outline lies inside the piece. Its thickness follows the size of the icon.
		frame.BackgroundTransparency = 1
		make("UIStroke", {
			Color = shown,
			Transparency = faded,
			BorderStrokePosition = Enum.BorderStrokePosition.Inner,
			StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize,
			Thickness = piece.line / shorter,
			Parent = frame,
		})
	else
		frame.BackgroundColor3 = shown
		frame.BackgroundTransparency = faded
	end
	return frame
end

local function draw(field: Frame, name: string, colour: Color3, cut: Color3)
	field:ClearAllChildren()
	local picture = library and library:icon(name)
	if picture then
		make("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			Image = picture.image,
			ImageRectOffset = picture.offset,
			ImageRectSize = picture.size,
			ImageColor3 = colour,
			Parent = field,
		})
		return
	end
	for index, piece in Shapes[name] or {} do
		local drawn: any = drawPiece(piece, colour, cut)
		drawn.ZIndex = index
		drawn.Parent = field
	end
end

local Icon = {}

function Icon.exists(name: string): boolean
	return Shapes[name] ~= nil or (library ~= nil and library:icon(name) ~= nil)
end

-- `props` go to the frame that holds the picture.
function Icon.new(name: string, look: Look?, props: make.Props?): Icon
	local size = look and look.size or 24
	local colour = look and look.colour
	local cut = look and look.cut or Theme.paper
	local field: Frame = make("Frame", { Name = "Icon", BackgroundTransparency = 1 })
	field.Size = UDim2.fromOffset(size, size)
	for key, value in props or {} do
		(field :: any)[key] = value
	end
	local current = name
	local function redraw()
		local own = if look and look.plain then nil else COLOURS[current]
		if own == cut then
			own = nil -- gold on gold would not be seen
		end
		draw(field, current, own or colour or Theme.ink, cut)
	end
	redraw()
	if early then
		table.insert(early, redraw)
	end
	return {
		gui = field,
		set = function(new: string)
			if new ~= current then
				current = new
				redraw()
			end
		end,
		colour = function(newColour: Color3, newCut: Color3?)
			colour = newColour
			cut = newCut or cut
			redraw()
		end,
	}
end

return Icon
