--!strict
--[[
	The light of the clubhouse: dusk, with lamps just switched on. Written like a course file (docs/CONTENT_FORMAT.md), but
	it lives here, because every file in Content.Courses is a course people can vote for.
]]

local Content = require(game:GetService("ReplicatedStorage").Shared.Content)

local Evening: Content.Course = {
	id = "clubhouse",
	name = "Clubhouse",
	tagline = "",
	difficulty = 0,
	holes = {},
	music = "music_clubhouse",
	ambience = "clubhouse",
	air = "fireflies",
	cover = "",
	flag = "C8446C",
	accent = "FFC66B",
	titleFont = "FredokaOne",
	lighting = {
		Lighting = {
			ClockTime = 17.75,
			GeographicLatitude = 18,
			Brightness = 1.7,
			ExposureCompensation = 0.25,
			Ambient = "6E5F86",
			OutdoorAmbient = "8A7698",
			ColorShift_Top = "3A1C08",
			EnvironmentDiffuseScale = 0.8,
			EnvironmentSpecularScale = 0.6,
			ShadowSoftness = 0.4,
		},
		Atmosphere = {
			Density = 0.3,
			Offset = 0.1,
			Color = "E9B7B0",
			Decay = "7A5A9C",
			Glare = 0.3,
			Haze = 1.6,
		},
		Clouds = { Cover = 0.55, Density = 0.45, Color = "F0B9B4" },
		Bloom = { Intensity = 0.9, Size = 30, Threshold = 1.2 },
		ColorCorrection = { Brightness = 0.01, Contrast = 0.08, Saturation = 0.12, TintColor = "FFF0E2" },
		SunRays = { Intensity = 0.05, Spread = 0.5 },
		Sky = { StarCount = 900, SunAngularSize = 20, MoonAngularSize = 12 },
		Workspace = { GlobalWind = { 4, 0, 2 } },
	},
	terrainColors = {},
}

return Evening
