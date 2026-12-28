--!strict
--[[
	A reaction as a small paper bubble with a picture: above the ball of whoever sent it, or above the avatar in the
	clubhouse. No words, so everybody understands it. One per racer; a new one takes the place of the old one.
]]

local Art = require(script.Parent.Parent.Art)
local Frame = require(script.Parent.Parent.Frame)
local Kit = require(script.Parent.Parent.UI.Kit)

type Bubble = {
	place: Attachment,
	where: () -> Vector3?,
	age: number,
	paper: Frame,
	scale: UIScale,
	leaving: boolean,
}

local Bubbles = {}

local SIZE, ROOM = 54, 74 -- units; the billboard is larger because the bubble swings over its size
local SECONDS, OUT = 2.4, 0.18
local FAR = 260

local shown: { [number]: Bubble } = {}
local stop: (() -> ())? = nil

local function remove(id: number)
	local bubble = shown[id]
	if bubble then
		shown[id] = nil
		bubble.place:Destroy()
	end
end

local function update(dt: number)
	for id, bubble in shown do
		bubble.age += dt
		local at = bubble.where()
		if at then
			bubble.place.WorldPosition = at
		end
		if bubble.age > SECONDS then
			remove(id)
		elseif bubble.age > SECONDS - OUT and not bubble.leaving then
			bubble.leaving = true
			Kit.fade(bubble.paper, 0, OUT)
		end
	end
	if not next(shown) and stop then
		stop()
		stop = nil
	end
end

-- `where` says each frame where the bubble's tip is. It stays where it was last while that is nil.
function Bubbles.show(id: number, kind: string, colour: Color3, where: () -> Vector3?)
	local at = where()
	if not at or not Kit.hasIcon(kind) then
		return
	end
	remove(id)
	local factor = Kit.display.factor
	local place = Instance.new("Attachment")
	place.Name = "Reaction"
	local gui = Kit.make("BillboardGui", {
		Name = "Reaction",
		Adornee = place,
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = FAR,
		Size = UDim2.fromOffset(ROOM * factor, ROOM * factor),
		-- Above the name of the ball, whatever the distance.
		SizeOffset = Vector2.new(0, 0.8),
		Parent = place,
	})
	local scale = Kit.make("UIScale", { Scale = factor })
	local paper = Kit.make("Frame", {
		Name = "Paper",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.9),
		Size = UDim2.fromOffset(SIZE, SIZE),
		BackgroundColor3 = Kit.theme.paper,
		Parent = gui,
	}, {
		Kit.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Kit.make("UIStroke", { Color = colour, Thickness = 3 }),
		scale,
	})
	local middle: { [string]: any } =
		{ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = paper }
	-- In colour it explains itself; without our icon sheet there is the plain one.
	local picture = Art.get():icon(kind, true)
	if picture then
		middle.Size = UDim2.fromOffset(42, 42)
		middle.Image = picture.image
		middle.ImageRectOffset = picture.offset
		middle.ImageRectSize = picture.size
		Kit.make("ImageLabel", middle)
	else
		Kit.icon(kind, { size = 34, colour = Kit.theme.ink }, middle)
	end
	place.Parent = workspace.Terrain
	place.WorldPosition = at
	if not Kit.calm() then
		scale.Scale = factor * 0.4
		Kit.tween(scale, 0.35, { Scale = factor }, Enum.EasingStyle.Back)
	end
	shown[id] =
		{ place = place, where = where, age = 0, paper = paper, scale = scale, leaving = false } :: Bubble
	stop = stop or Frame.on("Overlay", update)
end

function Bubbles.forget(id: number)
	remove(id)
end

return Bubbles
