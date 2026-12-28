--!strict
--[[
	A friendly question with a picture and two big buttons. It does not stop the game: whoever starts to aim has answered
	"not now", and it makes room for the score card and the menu.
]]

local Client = script.Parent.Parent.Parent
local Kit = require(Client.UI.Kit)
local Pictures = require(Client.UI.Pages.Pictures)

local make = Kit.make

local ORDER = 16 -- above the HUD, below the score card and the menu
local WIDTH, PICTURE = 440, 96

export type Question = {
	level: string, -- the picture: "big", "some" or "none"
	text: string,
	yes: string,
	no: string,
	onAnswer: (yes: boolean) -> (),
}

export type Card = {
	show: (visible: boolean) -> (),
	close: () -> (),
}

local Card = {}

function Card.open(question: Question): Card
	local screen = Kit.screen("HelpCard", ORDER)
	screen.gui.Enabled = false
	local visible = false
	local leave: (() -> ())? = nil
	local closed = false

	local function letGo()
		if leave then
			leave()
			leave = nil
		end
	end
	local function close()
		if not closed then
			closed = true
			letGo()
			screen.gui:Destroy()
		end
	end
	local function answer(yes: boolean)
		if not closed then
			close()
			question.onAnswer(yes)
		end
	end

	local width = math.min(Kit.display.size.X - 24, WIDTH)
	local panel = Kit.panel({
		padding = 0,
		props = {
			Name = "Card",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, Kit.display.top + 6),
			Size = UDim2.fromOffset(width, 154),
			Parent = screen.root,
		},
	}).gui
	Pictures.help(question.level, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(16 + PICTURE / 2, 46),
		Size = UDim2.fromOffset(PICTURE, 62),
		ZIndex = 3,
		Parent = panel,
	})
	Kit.text("title", question.text, {
		Name = "Question",
		TextSize = 19,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.None,
		Position = UDim2.fromOffset(PICTURE + 28, 12),
		Size = UDim2.new(1, -PICTURE - 46, 0, 66),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = panel,
	})
	local function button(name: string, words: string, icon: string, kind: any, side: number): Kit.Button
		return Kit.button({
			text = words,
			icon = icon,
			kind = kind,
			onClick = function()
				answer(name == "Yes")
			end,
			props = {
				Name = name,
				AnchorPoint = Vector2.new(side, 1),
				Position = UDim2.new(side, if side == 0 then 14 else -14, 1, -12),
				Size = UDim2.new(0.5, -19, 0, 60),
				ZIndex = 3,
				Parent = panel,
			},
		})
	end
	local yes = button("Yes", question.yes, "check", "good", 0)
	button("No", question.no, "cross", "plain", 1)
	make("UISizeConstraint", { MaxSize = Vector2.new(WIDTH, 154), Parent = panel })

	return {
		show = function(show: boolean)
			if closed or show == visible then
				return
			end
			visible = show
			screen.gui.Enabled = show
			if show then
				leave = Kit.focus.enter(panel, function()
					answer(false)
				end, yes.gui)
				Kit.appear(panel, 0.35)
				Kit.sound("notify")
			else
				letGo()
			end
		end,
		close = close,
	}
end

return Card
