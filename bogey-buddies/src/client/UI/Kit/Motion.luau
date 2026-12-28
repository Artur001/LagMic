--!strict
--[[
	Everything that moves on the screen goes through here, because players can ask for less motion (in
	Roblox's settings or in ours). Then things appear in their final place, only colours and
	transparency still fade.
]]

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Settings = require(script.Parent.Parent.Parent.Controllers.Settings)

local Motion = {}

-- Whether the player wants less motion.
function Motion.calm(): boolean
	return GuiService.ReducedMotionEnabled or Settings.get("reduceMotion") == true
end

local function isMovement(value: any): boolean
	return typeof(value) == "UDim2" or typeof(value) == "Vector2"
end

-- Changes properties smoothly. The default is a quick, soft stop.
function Motion.tween(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
): Tween
	if Motion.calm() then
		for name, value in goal do
			if isMovement(value) or name == "Scale" or name == "Rotation" then
				(instance :: any)[name] = value
			end
		end
	end
	local info = TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	return tween
end

-- Moves with a small bounce at the end, like a toy that snaps into place.
function Motion.spring(instance: Instance, goal: { [string]: any }, seconds: number?): Tween
	return Motion.tween(instance, seconds or 0.35, goal, Enum.EasingStyle.Back)
end

-- The UIScale of an element, created when it has none.
local function scaleOf(object: GuiObject): UIScale
	local scale = object:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Parent = object
	end
	return scale :: UIScale
end

-- A short bump: a number changed, something arrived.
function Motion.pop(object: GuiObject, strength: number?)
	if Motion.calm() then
		return
	end
	local scale = scaleOf(object)
	scale.Scale = strength or 1.25
	Motion.tween(scale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- Grows out of nothing.
function Motion.appear(object: GuiObject, seconds: number?)
	object.Visible = true
	if not Motion.calm() then
		local scale = scaleOf(object)
		scale.Scale = 0.6
		Motion.tween(scale, seconds or 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	end
end

local running: { [any]: (dt: number) -> boolean } = {}
local connection: RBXScriptConnection? = nil

local function step(dt: number)
	for key, callback in table.clone(running) do
		if callback(dt) then
			running[key] = nil
		end
	end
	if not next(running) and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Calls `callback` every frame with the progress from 0 to 1. A new run with the same key replaces the old one.
function Motion.run(key: any, seconds: number, callback: (progress: number) -> ())
	local time = 0
	running[key] = function(dt: number)
		time += dt
		callback(math.min(time / seconds, 1))
		return time >= seconds
	end
	connection = connection or RunService.PreRender:Connect(step)
end

-- Shrinks at once and grows back slowly: something is used up and comes again. A picture of waiting that needs no words.
function Motion.regrow(object: GuiObject, seconds: number, onReady: () -> ())
	local scale = scaleOf(object)
	Motion.run(scale, seconds, function(progress)
		scale.Scale = 0.55 + 0.45 * progress
		if progress == 1 then
			onReady()
			Motion.pop(object, 1.15)
		end
	end)
end

function Motion.stop(key: any)
	running[key] = nil
end

-- Lets a number run from one value to another in a label. `write` turns it into text.
function Motion.count(
	label: TextLabel,
	from: number,
	to: number,
	seconds: number,
	write: ((value: number) -> string)?
)
	local shown: number? = nil
	local function show(value: number)
		if value ~= shown then
			shown = value
			label.Text = if write then write(value) else tostring(value)
		end
	end
	if from == to or Motion.calm() then
		Motion.stop(label)
		show(to)
		return
	end
	show(from)
	Motion.run(label, seconds, function(progress)
		show(math.round(from + (to - from) * (1 - (1 - progress) ^ 3)))
	end)
end

-- Fading a whole group --------------------------------------------------------

--[[
	A CanvasGroup could do this too, but it needs texture memory and turns blank on devices that have
	too little. So remember how see-through everything in the group was and go from there.
]]
type Fade = {
	opacity: number,
	entries: { { instance: any, name: string, rest: number } },
	known: { [Instance]: boolean },
	gone: RBXScriptConnection?, -- watches whether the element is destroyed meanwhile
}
local fades: { [GuiObject]: Fade } = {}

local TRANSPARENCIES: { [string]: { string } } = {
	Frame = { "BackgroundTransparency" },
	TextLabel = { "BackgroundTransparency", "TextTransparency" },
	TextButton = { "BackgroundTransparency", "TextTransparency" },
	ImageLabel = { "BackgroundTransparency", "ImageTransparency" },
	ImageButton = { "BackgroundTransparency", "ImageTransparency" },
	ScrollingFrame = { "BackgroundTransparency", "ScrollBarImageTransparency" },
	UIStroke = { "Transparency" },
	UIShadow = { "Transparency" },
}

local function remember(fade: Fade, instance: any)
	if fade.known[instance] then
		return
	end
	fade.known[instance] = true
	for _, name in TRANSPARENCIES[instance.ClassName] or {} do
		if instance[name] < 1 then
			table.insert(fade.entries, { instance = instance, name = name, rest = instance[name] })
		end
	end
end

--[[
	Fades an element and everything in it: 1 = normal, 0 = invisible; 0 seconds: at once. Meanwhile
	nobody else may change transparencies in there.
]]
function Motion.fade(object: GuiObject, opacity: number, seconds: number?)
	local fade = fades[object]
	if not fade then
		if opacity == 1 then
			return
		end
		local new: Fade = { opacity = 1, entries = {}, known = {}, gone = nil }
		fade, fades[object] = new, new
		new.gone = object.Destroying:Once(function()
			fades[object] = nil
		end)
	end
	remember(fade, object)
	for _, child in object:GetDescendants() do
		remember(fade, child)
	end
	local start = fade.opacity
	local function show(progress: number)
		fade.opacity = start + (opacity - start) * progress
		for _, entry in fade.entries do
			entry.instance[entry.name] = 1 - (1 - entry.rest) * fade.opacity
		end
		if progress == 1 and opacity == 1 then
			fades[object] = nil
			if fade.gone then
				fade.gone:Disconnect()
			end
		end
	end
	if seconds == 0 then
		Motion.stop(fade)
		show(1)
	else
		Motion.run(fade, seconds or 0.15, show)
	end
end

return Motion
