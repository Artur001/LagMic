--!strict
--[[
	Screens and their scale. Everything is laid out for a phone that is about 390 units high; other
	screens only get another factor. `Screen.new` takes care of notches and Roblox's own buttons.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Device = require(script.Parent.Parent.Parent.Device)
local Signal = require(ReplicatedStorage.Shared.Signal)
local make = require(script.Parent.Make)

export type Screen = {
	gui: ScreenGui,
	root: Frame, -- put everything in here
}

type Entry = { gui: ScreenGui, root: Frame, scale: UIScale, whole: boolean }

local Screen = {
	factor = 1, -- pixels per unit
	size = Vector2.new(851, 392), -- of the whole screen in units
	top = 8, -- where free space begins in a normal screen, below the pill in Roblox's top bar
	changed = Signal.new(), -- (): factor, size or top are different now
}

-- The edge of a TV may be cut off, and in a headset nobody likes to look into the corners.
local MARGINS: { [Device.Screen]: number } = { TV = 0.05, Headset = 0.08 }

local entries: { Entry } = {}

-- How far down our own things in the top bar reach, in units (UI/Hud/Strip.luau).
local STRIP = 62

-- Somebody who reads better with large text gets a slightly larger interface as well, as long as this many units of height
-- are left: on a small phone the buttons of the menu need them.
local LOWEST = 360
local TEXT_FACTORS: { [Enum.PreferredTextSize]: number } = {
	[Enum.PreferredTextSize.Large] = 1.04,
	[Enum.PreferredTextSize.Larger] = 1.08,
	[Enum.PreferredTextSize.Largest] = 1.12,
}

-- The things at the top and at the bottom need this width, in units. Only almost square views come close to it: a headset, a
-- phone that unfolds.
local NARROWEST = 640

local function choose(viewport: Vector2): number
	local side = math.min(viewport.X, viewport.Y)
	local height, smallest, largest
	if Device.screen == "TV" then
		height, smallest, largest = 570, 1.25, 4 -- a third larger than on a desk: it is on the other side of the room
	elseif Device.screen == "Headset" then
		height, smallest, largest = 430, 1.7, 5 -- the layout of a phone, in large
	elseif GuiService.ViewportDisplaySize == Enum.DisplaySize.Small then
		height, smallest, largest = 392, 1, 1.5 -- phone and tablet; never smaller, fingers are not either
	else
		height, smallest, largest = 768, 0.9, 2.4
	end
	local factor = math.clamp(math.min(side / height, viewport.X / NARROWEST), smallest, largest)
	local larger = TEXT_FACTORS[GuiService.PreferredTextSize] or 1
	return factor * math.min(larger, math.max(side / factor / LOWEST, 1))
end

local function apply(entry: Entry)
	entry.scale.Scale = Screen.factor
	-- UIScale also scales the root, so the root gets smaller by the same factor to fit the screen again.
	local margin = if entry.whole then Vector2.zero else Screen.size * (MARGINS[Device.screen] or 0)
	local share = 1 / Screen.factor
	entry.root.Size = UDim2.new(share, -2 * margin.X, share, -2 * margin.Y)
	entry.root.Position = UDim2.fromOffset(margin.X * Screen.factor, margin.Y * Screen.factor)
end

local function update()
	local camera = workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.zero
	if viewport.X < 100 then
		return -- not known yet
	end
	local factor = choose(viewport)
	local size = viewport / factor
	-- On large screens our pill is higher than the top bar. On consoles there is no top bar at all.
	local top = math.max(STRIP + 6 - GuiService.TopbarInset.Max.Y / factor, 8)
	if factor ~= Screen.factor or size ~= Screen.size or top ~= Screen.top then
		Screen.factor, Screen.size, Screen.top = factor, size, top
		for _, entry in entries do
			apply(entry)
		end
		Screen.changed:fire()
	end
end

-- Little height: a phone. Leave out what is only nice to have.
function Screen.isCompact(): boolean
	return Screen.size.Y < 480
end

--[[
	A layer of the interface. Without `insets` its root keeps clear of notches and Roblox's top bar.
	`Enum.ScreenInsets.TopbarSafeInsets` is the free part of the top bar, `None` the whole screen without any margin.
]]
function Screen.new(name: string, order: number, insets: Enum.ScreenInsets?): Screen
	local scale = make("UIScale")
	local root = make("Frame", { Name = "Root", BackgroundTransparency = 1 }, { scale })
	local gui = make("ScreenGui", {
		Name = name,
		DisplayOrder = order,
		ScreenInsets = insets or Enum.ScreenInsets.CoreUISafeInsets,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	}, { root })
	local entry = { gui = gui, root = root, scale = scale, whole = insets == Enum.ScreenInsets.None }
	table.insert(entries, entry)
	apply(entry)
	gui.Destroying:Once(function()
		local index = table.find(entries, entry)
		if index then
			table.remove(entries, index)
		end
	end)
	return { gui = gui, root = root }
end

local function watchCamera()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
	update()
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
Device.changed:connect(update)
GuiService:GetPropertyChangedSignal("PreferredTextSize"):Connect(update)
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(update)
watchCamera()

return Screen
