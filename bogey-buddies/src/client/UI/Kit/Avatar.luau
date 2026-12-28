--!strict
--[[
	The face of a player on their colour. Until the picture has loaded, or if it never does, the first
	letter of the name is there. Bots get a robot.
]]

local Icon = require(script.Parent.Icon)
local Theme = require(script.Parent.Theme)
local make = require(script.Parent.Make)
local text = require(script.Parent.Text)

export type Who = {
	userId: number, -- 0 for bots
	name: string,
	colour: Color3,
}
export type Avatar = { gui: Frame, set: (who: Who) -> () }

local function new(who: Who?, size: number?, props: make.Props?): Avatar
	local width = size or 32
	local corner = UDim.new(0.5, 0)
	local letter = text("title", "", {
		Size = UDim2.fromScale(1, 1),
		TextSize = math.round(width * 0.56),
		ZIndex = 1,
	})
	local picture = make("ImageLabel", { Size = UDim2.fromScale(1, 1), ZIndex = 2 }, {
		make("UICorner", { CornerRadius = corner }),
	})
	local robot = Icon.new("bot", { size = math.round(width * 0.66) }, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
	})
	local rim = make("UIStroke", { Thickness = if width >= 40 then 3 else 2, Color = Theme.white })
	local gui = make("Frame", { Name = "Avatar", Size = UDim2.fromOffset(width, width) }, {
		make("UICorner", { CornerRadius = corner }),
		rim,
		letter,
		picture,
		robot.gui,
	})
	for name, value in props or {} do
		gui[name] = value
	end
	local current: Who? = nil
	local function set(shown: Who)
		if
			current
			and current.userId == shown.userId
			and current.name == shown.name
			and current.colour == shown.colour
		then
			return
		end
		current = shown
		local isBot = shown.userId == 0
		gui.BackgroundColor3 = shown.colour
		robot.gui.Visible = isBot
		if isBot then
			robot.colour(Theme.on(shown.colour), shown.colour)
		end
		letter.Text = if isBot then "" else string.upper(utf8.char(utf8.codepoint(shown.name .. "?", 1)))
		letter.TextColor3 = Theme.on(shown.colour)
		-- Guests of a test server have negative ids and no picture.
		picture.Image = if shown.userId > 0
			then `rbxthumb://type=AvatarHeadShot&id={shown.userId}&w={if width > 60 then 150 else 100}&h={if width
					> 60
				then 150
				else 100}`
			else ""
	end
	if who then
		set(who)
	end
	return { gui = gui, set = set }
end

return new
