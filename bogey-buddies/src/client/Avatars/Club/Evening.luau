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
			Brightness = 2.4,
			ExposureCompensation = 0.25,
			Ambient = "8E8799",
			OutdoorAmbient = "9A93AC",
			ColorShift_Top = "1C1006",
			EnvironmentDiffuseScale = 0.8,
			EnvironmentSpecularScale = 0.6,
			ShadowSoftness = 0.4,
		},
		Atmosphere = {
			Density = 0.27,
			Offset = 0.1,
			Color = "F0B79A",
			Decay = "6A55A6",
			Glare = 0.3,
			Haze = 1.1,
		},
		Clouds = { Cover = 0.55, Density = 0.45, Color = "FFC9A8" },
		Bloom = { Intensity = 0.9, Size = 30, Threshold = 1.2 },
		ColorCorrection = { Brightness = 0.01, Contrast = 0.08, Saturation = 0.1, TintColor = "FFF6EA" },
		SunRays = { Intensity = 0.05, Spread = 0.5 },
		Sky = { StarCount = 900, SunAngularSize = 20, MoonAngularSize = 12 },
		Workspace = { GlobalWind = { 4, 0, 2 } },
	},
	-- The setting sun, its clouds and the first stars are in the paint.
	painted = {
		sky = "clubhouse",
		Lighting = { EnvironmentDiffuseScale = 0.5, OutdoorAmbient = "BCB5C8" },
		Atmosphere = { Density = 0.22, Offset = 0, Haze = 0, Glare = 0 },
		Clouds = { Enabled = false },
		Sky = { StarCount = 0, SunAngularSize = 0, MoonAngularSize = 0 },
	},
	terrainColors = {},
}

return Evening
