--!strict
--[[
	Sounds to look at, for players who do not hear them (setting "captions"): small round signs with a picture. What happens
	outside the picture gets a sign at the edge of the screen, on the side it comes from. What has no place, such as a cheer
	or the clock, stands at the left side. The face and the rim say whose sound it is.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent.Parent
local Camera = require(script.Parent.Parent.Camera)
local Holes = require(script.Parent.Parent.Holes)
local Items = require(ReplicatedStorage.Shared.Items)
local Kit = require(Client.UI.Kit)
local Racer = require(Client.UI.Racer)
local Settings = require(script.Parent.Parent.Settings)
local State = require(script.Parent.Parent.State)

local make = Kit.make

local ORDER = 13
local SIZE, ICON = 44, 26
local SECONDS, FADE = 1.8, 0.25
local MOST = 5
local EDGE = 0.09 -- share of the screen between a sign and the edge
local SIDE, SIDE_LEFT_HANDED = 8, 90 -- from the left edge; left-handers have their buttons there
local LAST_SECONDS = 10

-- Events of the ball simulation. Everything else is quiet or can only happen to a ball one looks at.
local EVENTS: { [string]: string } = {
	Sink = "flag",
	Splash = "bubble",
	CannonFire = "rush",
	Portal = "party",
	BubblePop = "bubble",
}
local REACTIONS: { [string]: string } = {
	confetti = "confetti",
	horn = "horn",
	clap = "clap",
	aww = "aww",
	wave = "wave",
	dance = "dance",
}

type Sign = { gui: Frame, key: string }

local Captions = {}

local screen: Kit.Screen? = nil
local signs: { Sign } = {}

local function remove(sign: Sign)
	local index = table.find(signs, sign)
	if index then
		table.remove(signs, index)
		sign.gui:Destroy()
	end
end

-- `place`: where the sign stands, as shares of the screen; without one it gets the next free line at the left side.
local function show(icon: string, id: number?, place: Vector2?)
	if Settings.get("captions") ~= true then
		return
	end
	local key = `{icon} {id or 0}`
	local line = 0
	for _, sign in signs do
		if sign.key == key then
			return -- the same thing once more is not news
		end
		line += if sign.gui.Position.X.Offset ~= 0 then 1 else 0
	end
	while #signs >= MOST do
		remove(signs[1])
	end
	local record = if id then State.record(id) else nil
	screen = screen or Kit.screen("Captions", ORDER)
	local target = screen :: Kit.Screen
	local side = if Settings.get("leftHanded") == true then SIDE_LEFT_HANDED else SIDE
	local gui = make("Frame", {
		Name = "Caption",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = if place
			then UDim2.fromScale(place.X, place.Y)
			else UDim2.new(0, SIZE / 2 + side, 0.42, line * (SIZE + 10)),
		Size = UDim2.fromOffset(SIZE, SIZE),
		BackgroundColor3 = Kit.theme.ink,
		Parent = target.root,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		make("UIStroke", { Color = if record then Racer.colour(record) else Kit.theme.white, Thickness = 3 }),
		Kit.icon(icon, { size = ICON, colour = Kit.theme.white, cut = Kit.theme.ink }, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
		}).gui,
	})
	if record then
		Kit.avatar(Racer.who(record), 20, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.88, 0.12),
			ZIndex = 3,
			Parent = gui,
		})
	end
	local sign: Sign = { gui = gui, key = key }
	table.insert(signs, sign)
	Kit.appear(gui, 0.2)
	task.delay(SECONDS, function()
		if table.find(signs, sign) then
			Kit.fade(gui, 0, FADE)
			task.wait(FADE)
			remove(sign)
		end
	end)
end

-- Where at the edge of the screen a sign for this point belongs, nil when the point can be seen.
local function edgeOf(point: Vector3): Vector2?
	local size = Camera.size()
	local x, y, depth = Camera.project(point)
	local across, down = x / size.X - 0.5, y / size.Y - 0.5
	if depth < 0 then
		across, down = -across, math.abs(down) + 0.5 -- behind us: at the bottom
	elseif math.abs(across) < 0.5 and math.abs(down) < 0.5 then
		return nil
	end
	local over = math.max(math.abs(across), math.abs(down)) / (0.5 - EDGE)
	return Vector2.new(0.5 + across / over, 0.5 + down / over)
end

local function heard(id: number, event: any, hole: Holes.Hole?)
	local icon = EVENTS[event.kind]
	if icon and hole and Settings.get("captions") == true then
		local place = edgeOf(hole.origin + event.pos)
		if place then
			show(icon, id, place)
		end
	end
end

local lastSeconds = false
local function watchClock()
	local left = if State.get("Phase") == "Play" and State.mine("Status") == "Playing"
		then State.timeLeft()
		else nil
	local now = left ~= nil and left <= LAST_SECONDS
	if now and not lastSeconds then
		show("clock")
	end
	lastSeconds = now
end

function Captions.start()
	Holes.happened:connect(heard)
	Holes.closed:connect(function()
		while signs[1] do
			remove(signs[1])
		end
	end)
	State.told:connect(function(name: string, payload: any)
		if type(payload) ~= "table" then
			return
		elseif name == "React" and REACTIONS[payload.kind] then
			show(REACTIONS[payload.kind], payload.id)
		elseif name == "Item" then
			local item = (Items :: any)[payload.item]
			if item then
				show(item.icon, payload.by)
			end
		end
	end)
end

-- A few times per second.
function Captions.update()
	if Settings.get("captions") == true then
		watchClock()
	end
end

return Captions
