// Props in a neutral studio: floor, light and camera for product pictures.

import * as M from "./matrix.mjs";
import { UsageError } from "./cli.mjs";
import { freeView, orbit } from "./views.mjs";

// Late morning, the sun stands in front of the prop on its right hand side; everything fades into a plain wall.
export const STUDIO_LIGHT = {
	Lighting: {
		Ambient: "5A5A5E", OutdoorAmbient: "5A5A5E", Brightness: 2.6, ClockTime: 10, GeographicLatitude: 0,
		EnvironmentDiffuseScale: 1, EnvironmentSpecularScale: 0.7, ShadowSoftness: 0.3,
	},
	Atmosphere: { Density: 0.4, Offset: 0, Color: "D6D6DA", Decay: "D6D6DA", Glare: 0, Haze: 10 },
	Clouds: { Enabled: false },
	Bloom: { Intensity: 0.5, Size: 20, Threshold: 1.8 },
	Sky: { StarCount: 0, SunAngularSize: 0, MoonAngularSize: 0 },
};

export function addStudioFloor(world) {
	world.parts.push({ shape: "B", at: M.translation(0, -0.5, 0), size: [1500, 1, 1500], color: "C2C0BC", material: "SmoothPlastic", transparency: 0, reflectance: 0, backdrop: true });
}

const TURNS = { front: [28, 16], right: [118, 16], back: [208, 16], left: [-62, 16], above: [28, 62] };

// Yaw 0 looks at the front of the prop (-Z), positive yaw walks around it counter-clockwise seen from above.
export function propView(name, prop, aspect) {
	if (name.includes(">")) return [{ label: name, ...freeView(name) }];
	let [yaw, pitch, distance] = TURNS[name] ?? [];
	if (yaw === undefined) {
		if (!name.startsWith("orbit")) throw new UsageError(`props have the views ${Object.keys(TURNS).join(", ")}, orbit:<yaw>,<pitch>,<distance> and "x,y,z>x,y,z", not "${name}"`);
		[yaw = 28, pitch = 16, distance = 0] = (name.split(":")[1] ?? "").split(",").filter(Boolean).map(Number);
	}
	const [sx, sy, sz] = prop.size;
	const fov = 30;
	const half = Math.tan((fov / 2) * (Math.PI / 180));
	const reach = Math.hypot(sx, sz) / 2;
	const fit = Math.max((sy / 2 + reach * 0.35) / half, reach / (half * aspect)) * 1.12 + reach * 0.6;
	return [{ label: name, ...orbit([0, sy * 0.48, 0], yaw + 180, pitch, distance || fit, fov) }];
}
