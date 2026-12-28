--!strict
--[[
	Short messages at the top of the screen, one after the other: from the server (`Toast`) and from this
	device: Toasts.show("Settings saved", "check", "good"). They wait while the player aims, so that nothing covers the way to
	the cup. What may be out of date by then is a function: it says the words, or nil when they are not needed any more.
]]

local Kit = require(script.Parent.Parent.UI.Kit)
local State = require(script.Parent.State)
local others = require(script.Parent.Parent.UI.Others)

export type Tone = "good" | "bad" | "info"
type Words = string | () -> string?
type Message = { text: Words, icon: string, tone: Tone }

local Toasts = {}

local ORDER = 70
local SECONDS, HURRIED_SECONDS = 3, 1.6 -- the second one while others are waiting
local SEEN_SECONDS = 1 -- a message that had to go earlier comes once more
local LONGEST_QUEUE = 5
local MENU = 62 -- the room of the menu button in the top bar (UI/Hud/Strip)
local ICONS: { [Tone]: string } = { good = "check", bad = "warning", info = "info" }

local queue: { Message } = {}
local showing: Message? = nil
local screen: Kit.Screen? = nil
local bar: Kit.Screen? = nil -- the free part of the top bar

local function colourOf(tone: Tone): Color3
	return if tone == "good" then Kit.theme.good elseif tone == "bad" then Kit.theme.bad else Kit.theme.info
end

type Places = { corner: Vector2, shown: UDim2, hidden: UDim2, inBar: boolean? }

-- At the top; next to the open menu, or at the bottom when the menu leaves no room beside it; in the top bar while winners
-- stand below it on a phone.
local function places(): Places
	local menu, podium = others("Menu"), others("Podium")
	local covered = if menu then menu.covers() else 0
	local free = (1 - covered) / 2
	if covered == 0 and podium and podium.isCrowded() then
		return {
			inBar = true,
			corner = Vector2.new(0.5, 0),
			shown = UDim2.new(0.5, -MENU / 2, 0, 5),
			hidden = UDim2.new(0.5, -MENU / 2, 0, -70),
		}
	end
	if covered > 0 and (1 - covered) * Kit.display.size.X < 400 then
		return {
			corner = Vector2.new(0.5, 1),
			shown = UDim2.new(0.5, 0, 1, -8),
			hidden = UDim2.new(0.5, 0, 1, 70),
		}
	end
	return {
		corner = Vector2.new(0.5, 0),
		shown = UDim2.new(free, 0, 0, Kit.display.top),
		hidden = UDim2.new(free, 0, 0, -70),
	}
end

local function isAiming(): boolean
	local controls = others("Controls")
	return controls ~= nil and controls.aiming == true
end

-- Not a good moment: somebody aims, the winners have the stage for themselves, or the card of the hole or the ribbon ("Hole in
-- one!") is there. One thing after the other; a phone would not even have room for both.
local function isBusy(): boolean
	local hud, podium = others("Hud"), others("Podium")
	return isAiming() or (podium ~= nil and podium.isAlone()) or (hud ~= nil and hud.announcing())
end

local function build(message: Message, words: string, place: Places): Frame
	local target
	if place.inBar then
		target = bar or Kit.screen("ToastsTop", ORDER, Enum.ScreenInsets.TopbarSafeInsets)
		bar = target
	else
		target = screen or Kit.screen("Toasts", ORDER)
		screen = target
	end
	local make = Kit.make
	local width = math.min(Kit.display.size.X - 40, 420)
	local label = Kit.text("strong", words, {
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	-- Long messages get a second line instead of a wider box.
	local wide = #words > 44
	if wide then
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.Size = UDim2.fromOffset(width - 76, 0)
		label.TextWrapped = true
	end
	label.LayoutOrder = 2
	local colour = colourOf(message.tone)
	local toast = Kit.panel({
		stitched = false,
		padding = 0,
		props = {
			Name = "Toast",
			Active = false,
			AnchorPoint = place.corner,
			Position = place.hidden,
			AutomaticSize = Enum.AutomaticSize.XY,
			Parent = target.root,
		},
	}).gui
	make("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.XY,
		ZIndex = 2,
		Parent = toast,
	}, {
		make("UIPadding", {
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 18),
			PaddingTop = UDim.new(0, 7),
			PaddingBottom = UDim.new(0, 7),
		}),
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 10),
		}),
		make(
			"Frame",
			{ Name = "Sign", BackgroundColor3 = colour, Size = UDim2.fromOffset(32, 32), LayoutOrder = 1 },
			{
				make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Kit.icon(message.icon, { size = 20, colour = Kit.theme.white, cut = colour }, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
				}).gui,
			}
		),
		label,
	})
	return toast
end

local function makeWay(needed: boolean)
	local podium = others("Podium")
	if podium then
		podium.hideTitle(needed)
	end
end

local function play()
	while true do
		local message = table.remove(queue, 1)
		if not message then
			break
		end
		showing = message
		while isBusy() do
			task.wait(0.1)
		end
		local text = message.text
		local words = if type(text) == "function" then text() else text
		if not words then
			if #queue == 0 then
				makeWay(false)
			end
			continue
		end
		local place = places()
		local toast = build(message, words, place)
		makeWay(place.inBar == true)
		Kit.sound("notify")
		Kit.spring(toast, { Position = place.shown })
		local waited = 0
		repeat
			waited += task.wait(0.1)
		until waited >= SECONDS or (waited >= HURRIED_SECONDS and #queue > 0) or isBusy()
		Kit.fade(toast, 0, 0.18)
		Kit.tween(toast, 0.18, { Position = place.shown:Lerp(place.hidden, 0.4) })
		task.wait(0.2)
		toast:Destroy()
		if waited < SEEN_SECONDS then
			table.insert(queue, 1, message)
		end
		if #queue == 0 then
			makeWay(false)
		end
	end
	showing = nil
end

-- `icon`: a name of the icon sheet, by default one that fits the tone ("good", "bad" or "info").
function Toasts.show(text: Words, icon: string?, tone: string?)
	local mood: Tone = if tone == "good" or tone == "bad" then tone else "info"
	local picture = if icon and Kit.hasIcon(icon) then icon else ICONS[mood]
	if showing and showing.text == text then
		return
	end
	for _, message in queue do
		if message.text == text then
			return
		end
	end
	if #queue >= LONGEST_QUEUE then
		table.remove(queue, 1) -- old news
	end
	table.insert(queue, { text = text, icon = picture, tone = mood })
	if not showing then
		task.spawn(play)
	end
end

function Toasts.init()
	State.told:connect(function(name: string, payload: any)
		if name == "Toast" and type(payload) == "table" and type(payload.text) == "string" then
			Toasts.show(payload.text, payload.icon, payload.tone)
		end
	end)
end

return Toasts
