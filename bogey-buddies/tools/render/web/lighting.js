// Reads a course's lighting block and works out what the engine makes of it: where the sun is, how bright it shines,
// which colours sky and haze have. Property names and defaults are Roblox's.
//
// All amounts are in the unit the tone curve takes in. They were measured in pictures of the official documentation whose
// settings are written next to them (see README.md, "How the light was calibrated").

import { linear } from "./batch.js";

const DEFAULTS = {
	Lighting: {
		Ambient: "464646", OutdoorAmbient: "464646", Brightness: 3, ClockTime: 14.5, GeographicLatitude: 0,
		ColorShift_Top: "000000", ColorShift_Bottom: "000000", EnvironmentDiffuseScale: 1, EnvironmentSpecularScale: 1,
		ExposureCompensation: 0, ShadowSoftness: 0.2, GlobalShadows: true,
	},
	Atmosphere: { Density: 0.3, Offset: 0.25, Color: "C7C7C7", Decay: "6A707D", Glare: 0, Haze: 0, StartDistance: 0 },
	Clouds: { Enabled: false, Cover: 0.5, Density: 0.7, Color: "FFFFFF" },
	Bloom: { Enabled: true, Intensity: 1, Size: 24, Threshold: 2 },
	ColorCorrection: { Enabled: true, Brightness: 0, Contrast: 0, Saturation: 0, TintColor: "FFFFFF" },
	SunRays: { Enabled: true, Intensity: 0.01, Spread: 0.1 },
	Sky: { StarCount: 3000, SunAngularSize: 11, MoonAngularSize: 11, CelestialBodiesShown: true },
	Terrain: { WaterColor: "0C545C", WaterReflectance: 1, WaterTransparency: 0.3, WaterWaveSize: 0.15 },
};

const SUN_PER_BRIGHTNESS = 0.3;
const AMBIENT_LEVEL = 0.46;
const MOON_SHARE = 0.16; // moonlight compared to sunlight of the same Brightness

export function settings(lighting) {
	const out = {};
	for (const [group, defaults] of Object.entries(DEFAULTS)) out[group] = { ...defaults, ...(lighting?.[group] ?? {}) };
	if (lighting && !lighting.Atmosphere) out.Atmosphere.Density = 0;
	if (typeof out.Lighting.TimeOfDay === "string" && lighting.Lighting.ClockTime === undefined) {
		const [h, m = 0, s = 0] = out.Lighting.TimeOfDay.split(":").map(Number);
		out.Lighting.ClockTime = h + m / 60 + s / 3600;
	}
	return out;
}

const RADIANS = Math.PI / 180;
const EARTH_TILT = 23.5;

// The engine's own rule: the sun circles once a day through east (+X), top and west, tilted by the season (always the same
// day of the year) and the latitude. The moon stands opposite.
export function sunDirection(clockTime, latitude) {
	const angle = (clockTime / 24) * 2 * Math.PI;
	const tilt = (EARTH_TILT - latitude) * RADIANS;
	return [Math.sin(angle) * Math.cos(tilt), -Math.cos(angle) * Math.cos(tilt), -Math.sin(tilt)];
}

const smooth = (a, b, x) => {
	const t = Math.min(1, Math.max(0, (x - a) / (b - a)));
	return t * t * (3 - 2 * t);
};
const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t);
const times = (a, s) => a.map((v) => v * s);
const brightnessOf = (c) => c[0] * 0.2126 + c[1] * 0.7152 + c[2] * 0.0722;

export function resolve(lighting) {
	const s = settings(lighting);
	const light = s.Lighting;
	const time = ((light.ClockTime % 24) + 24) % 24;
	const sun = sunDirection(time, light.GeographicLatitude);
	// Full daylight from half an hour after sunrise (6:00) to half an hour before sunset (18:00); the clock decides, not
	// the height of the sun.
	const day = smooth(5.7, 6.5, time) * (1 - smooth(17.5, 18.3, time));
	const twilight = Math.min(1, Math.max(smooth(5, 6, time) * (1 - smooth(6.2, 7, time)), smooth(17, 17.8, time) * (1 - smooth(18, 19, time))));
	const isDay = time > 5.95 && time < 18.05;
	const direction = isDay ? sun : sun.map((v) => -v);
	const color = isDay ? times(mix([1, 1, 1], [1, 0.6, 0.35], twilight * 0.8), Math.max(day, 0.05)) : times([0.72, 0.84, 1], MOON_SHARE);
	const shift = linear(light.ColorShift_Top);
	const common = 0.65 * brightnessOf(shift);
	const strength = light.Brightness * SUN_PER_BRIGHTNESS;
	const ambient = linear(light.Ambient);
	return {
		...s,
		sun,
		isDay,
		day,
		twilight,
		// 0 with a high sun, 1 with the sun at the horizon: how orange the haze around it is
		low: 1 - smooth(0.02, 0.5, Math.max(0, sun[1])),
		direction,
		sunColor: color.map((c, i) => c * (1 + shift[i] - common) * strength),
		backColor: times(linear(light.ColorShift_Bottom), strength * 0.3 * Math.max(day, MOON_SHARE)),
		ambient: times(ambient, AMBIENT_LEVEL),
		outdoorAmbient: times(linear(light.OutdoorAmbient).map((v, i) => Math.max(v, ambient[i])), AMBIENT_LEVEL),
		exposure: 2 ** light.ExposureCompensation,
	};
}
