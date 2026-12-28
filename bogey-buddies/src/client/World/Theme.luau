--!strict
--[[
	The mood of a course: light, air, clouds, sky, picture effects, water and the colours of the land.

	A course file only names what it wants to be different. Everything a course can change is listed here with its usual
	value and is written every time, so nothing is left over from the course before.

	A course may have a painted sky: `painted = { sky = "clover", Atmosphere = {...}, ... }`. Its six pictures are called
	sky_clover_ft, _bk, _lf, _rt, _up and _dn in the art files. Only when all six are there, they are shown and the other
	values in `painted` take the place of the ones in `lighting`: air and clouds are in the paint already. Until then the
	course has Roblox's own sky.

		Theme.configure(library, isSlowDevice) -- at the start, and again whenever one of them changes
		Theme.apply(course, false) -- glides over within a second; true switches at once
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ArtLibrary = require(script.Parent.ArtLibrary)
local Content = require(ReplicatedStorage.Shared.Content)
local Values = require(script.Parent.Values)

local GLIDE = TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
local SKY_SIDES = { "Bk", "Dn", "Ft", "Lf", "Rt", "Up" }

local plainSky = Instance.new("Sky")

-- A clear early afternoon.
local USUAL: { [string]: { [string]: any } } = {
	Lighting = {
		ClockTime = 14.5,
		GeographicLatitude = 0,
		Brightness = 3,
		Ambient = Color3.fromRGB(70, 74, 82),
		OutdoorAmbient = Color3.fromRGB(84, 92, 106),
		ColorShift_Top = Color3.fromRGB(20, 14, 0),
		ColorShift_Bottom = Color3.new(),
		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 0.6,
		ExposureCompensation = 0.1,
		ShadowSoftness = 0.2,
		GlobalShadows = true,
	},
	Atmosphere = {
		Density = 0.3,
		Offset = 0.25,
		Color = Color3.fromRGB(199, 214, 224),
		Decay = Color3.fromRGB(106, 132, 158),
		Glare = 0.2,
		Haze = 1,
	},
	Clouds = { Enabled = true, Cover = 0.5, Density = 0.55, Color = Color3.new(1, 1, 1) },
	Bloom = { Enabled = true, Intensity = 0.6, Size = 24, Threshold = 1.6 },
	ColorCorrection = {
		Enabled = true,
		Brightness = 0.02,
		Contrast = 0.06,
		Saturation = 0.15,
		TintColor = Color3.fromRGB(255, 252, 244),
	},
	SunRays = { Enabled = true, Intensity = 0.04, Spread = 0.3 },
	Sky = {
		StarCount = 0,
		SunAngularSize = 14,
		MoonAngularSize = 0,
		CelestialBodiesShown = true,
		SkyboxOrientation = Vector3.zero,
		SunTextureId = plainSky.SunTextureId,
		MoonTextureId = plainSky.MoonTextureId,
		SkyboxBk = plainSky.SkyboxBk,
		SkyboxDn = plainSky.SkyboxDn,
		SkyboxFt = plainSky.SkyboxFt,
		SkyboxLf = plainSky.SkyboxLf,
		SkyboxRt = plainSky.SkyboxRt,
		SkyboxUp = plainSky.SkyboxUp,
	},
	Terrain = {
		WaterColor = Color3.fromRGB(38, 132, 168),
		WaterTransparency = 0.5,
		WaterReflectance = 0.6,
		WaterWaveSize = 0.1,
		WaterWaveSpeed = 8,
	},
	Workspace = { GlobalWind = Vector3.new(6, 0, 3) },
}

-- What slow devices get instead, whatever the course says.
local WEAK: { [string]: { [string]: any } } = {
	Lighting = { GlobalShadows = false },
	Clouds = { Enabled = false },
	Bloom = { Enabled = false },
	SunRays = { Enabled = false },
	Terrain = { WaterReflectance = 0, WaterWaveSize = 0 },
}

local Theme = {}

local library: ArtLibrary.ArtLibrary? = nil
local weak = false
local current: Content.Course? = nil
local running: { Tween } = {}
local usualLand: { [Enum.Material]: Color3 } = {} -- of every material a course has painted so far

-- Uses the object that is there, so that a place never ends up with two skies.
local function child(parent: Instance, className: string): Instance
	local found = parent:FindFirstChildOfClass(className)
	if found then
		return found
	end
	local new = Instance.new(className :: any) :: Instance
	new.Parent = parent
	return new
end

local function targets(): { [string]: Instance }
	local terrain = workspace.Terrain
	return {
		Lighting = Lighting,
		Atmosphere = child(Lighting, "Atmosphere"),
		Clouds = child(terrain, "Clouds"),
		Bloom = child(Lighting, "BloomEffect"),
		ColorCorrection = child(Lighting, "ColorCorrectionEffect"),
		SunRays = child(Lighting, "SunRaysEffect"),
		Sky = child(Lighting, "Sky"),
		Terrain = terrain,
		Workspace = workspace,
	}
end

local function decode(value: any, usual: any): any
	if typeof(usual) == "Color3" then
		return Values.color(value)
	elseif typeof(usual) == "Vector3" then
		return Values.vector(value)
	end
	return value
end

-- The six pictures of the painted sky by property, or nil while one of them is missing.
local function picturesOf(course: Content.Course): { [string]: string }?
	if not library or not course.painted then
		return nil
	end
	local pictures = {}
	for _, side in SKY_SIDES do
		local picture = library:image(`sky_{course.painted.sky}_{string.lower(side)}`)
		if not picture then
			return nil
		end
		pictures[`Skybox{side}`] = picture
	end
	return pictures
end

local function valuesOf(
	course: Content.Course,
	section: string,
	pictures: { [string]: string }?
): { [string]: any }
	local values = table.clone(USUAL[section])
	local function change(wishes: { [string]: any }?)
		for property, value in wishes or {} do
			if values[property] == nil then
				warn(`{course.id}: a course cannot change {section}.{property}`)
			else
				values[property] = decode(value, values[property])
			end
		end
	end
	change(course.lighting[section])
	if pictures then
		change((course.painted :: any)[section])
		if section == "Sky" then
			change(pictures)
		end
	end
	if weak then
		for property, value in WEAK[section] or {} do
			values[property] = value
		end
	end
	return values
end

local function paintLand(colors: { [string]: string })
	local terrain = workspace.Terrain
	for name in colors do
		local material = (Enum.Material :: any)[name]
		if not usualLand[material] then
			usualLand[material] = terrain:GetMaterialColor(material)
		end
	end
	for material, usual in usualLand do
		local color = colors[material.Name]
		terrain:SetMaterialColor(material, if color then Values.color(color) else usual)
	end
end

-- From evening to morning the sun would race back over the whole sky, so such a change happens at once.
local function canGlide(target: any, property: string, value: any): boolean
	if property == "ClockTime" then
		return math.abs(target.ClockTime - value) < 10
	end
	local kind = typeof(value)
	return kind == "number" or kind == "Color3" or kind == "Vector3"
end

local function show(target: Instance, values: { [string]: any }, instant: boolean?)
	local glides = {}
	for property, value in values do
		if not instant and canGlide(target, property, value) then
			glides[property] = value
		else
			(target :: any)[property] = value
		end
	end
	if next(glides) then
		local tween = TweenService:Create(target, GLIDE, glides)
		tween:Play()
		table.insert(running, tween)
	end
end

function Theme.apply(course: Content.Course, instant: boolean?)
	current = course
	for _, tween in running do
		tween:Cancel()
	end
	table.clear(running)
	local pictures = picturesOf(course)
	for section, target in targets() do
		show(target, valuesOf(course, section, pictures), instant)
	end
	paintLand(course.terrainColors)
end

-- The library supplies the sky pictures. isWeak: leave out what costs a slow device too much.
function Theme.configure(artLibrary: ArtLibrary.ArtLibrary, isWeak: boolean)
	library = artLibrary
	weak = isWeak
	if current then
		Theme.apply(current, true)
	end
end

function Theme.waterColor(course: Content.Course?): Color3
	local terrain: any = if course then course.lighting.Terrain else nil
	local color: string? = if terrain then terrain.WaterColor else nil
	return if color then Values.color(color) else USUAL.Terrain.WaterColor
end

return Theme
