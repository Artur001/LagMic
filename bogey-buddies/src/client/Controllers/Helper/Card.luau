--!strict
--[[
	A friendly question with a picture and two big buttons. It does not stop the game: whoever starts to aim has answered
	"not now", and it makes room for the score card and the menu.

	It comes while people play, so nobody may answer by accident: for a second no answer counts, and a gamepad selects
	nothing before the player has touched the D-pad.
]]

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Client = script.Parent.Parent.Parent
local Kit = require(Client.UI.Kit)
local Pictures = require(Client.UI.Pages.Pictures)

local ORDER = 16 -- above the HUD, below the score card and the menu
local WIDTH, HEIGHT, PICTURE = 440, 154, 96
local WORDS = 66 -- height of the question; the card grows when it needs more
local QUIET_SECONDS = 1 -- as long as this no answer counts

export type Question = {
	level: string, -- the picture: "big", "some" or "none"
	text: string,
	yes: string,
	no: string,
	onAnswer: (yes: boolean) -> (),
}

export type Card = {
	show: (visible: boolean) -> (),
	isShown: () -> boolean,
	close: () -> (),
}

local Card = {}

function Card.open(question: Question): Card
	local screen = Kit.screen("HelpCard", ORDER)
	screen.gui.Enabled = false
	local visible = false
	local leave: (() -> ())? = nil
	local closed = false
	local ready = false -- answers count
	local keys: RBXScriptConnection? = nil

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
			if keys then
				keys:Disconnect()
			end
			screen.gui:Destroy()
		end
	end
	local function answer(yes: boolean)
		if ready and visible and not closed then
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
			Size = UDim2.fromOffset(width, HEIGHT),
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
	local label = Kit.text("title", question.text, {
		Name = "Question",
		TextSize = 19,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(PICTURE + 28, 12),
		Size = UDim2.new(1, -PICTURE - 46, 0, WORDS),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = panel,
	})
	local function grow()
		local more = math.max(label.AbsoluteSize.Y / Kit.display.factor - WORDS, 0)
		panel.Size = UDim2.fromOffset(width, HEIGHT + more)
	end
	label:GetPropertyChangedSignal("AbsoluteSize"):Connect(grow)
	grow()
	local function button(
		name: string,
		words: string,
		icon: string,
		kind: any,
		side: number,
		key: string
	): Kit.Button
		local new = Kit.button({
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
		Kit.hint(new.gui, if side == 0 then Enum.KeyCode.DPadLeft else Enum.KeyCode.DPadRight, key)
		new.setEnabled(false)
		return new
	end
	local yes = button("Yes", question.yes, "check", "good", 0, "1")
	local no = button("No", question.no, "cross", "plain", 1, "2")
	keys = UserInputService.InputBegan:Connect(function(input)
		if not visible or not ready or UserInputService:GetFocusedTextBox() then
			return
		elseif input.KeyCode == Enum.KeyCode.One then
			answer(true)
		elseif input.KeyCode == Enum.KeyCode.Two then
			answer(false)
		elseif GuiService.SelectedObject == nil then
			if input.KeyCode == Enum.KeyCode.DPadLeft then
				GuiService.SelectedObject = yes.gui
			elseif input.KeyCode == Enum.KeyCode.DPadRight then
				GuiService.SelectedObject = no.gui
			end
		end
	end)
	-- `opening` counts how often it was shown: after a pause the second begins again.
	local opening = 0
	local function setReady(value: boolean)
		ready = value
		yes.setEnabled(value)
		no.setEnabled(value)
	end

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
				end, nil, true)
				Kit.appear(panel, 0.35)
				Kit.sound("notify")
				opening += 1
				local mine = opening
				task.delay(QUIET_SECONDS, function()
					if not closed and visible and opening == mine then
						setReady(true)
					end
				end)
			else
				setReady(false)
				letGo()
			end
		end,
		isShown = function()
			return visible and not closed
		end,
		close = close,
	}
end

return Card
