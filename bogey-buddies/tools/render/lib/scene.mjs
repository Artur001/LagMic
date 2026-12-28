// Turns a dump of the running game (sim/lib/shot.luau writes it, sim/README.md describes it) into a job for the drawing page:
// the same parts, meshes, land and lights that WorldBuilder makes from content files.


import { buildJob, SKY_SIDES } from "./jobs.mjs";
import * as M from "./matrix.mjs";
import { beamSheet, emitterSheet, trailSheet } from "./particles.mjs";
import { terrainFromCalls } from "./voxels.mjs";
import { emptyWorld } from "./world.mjs";

const SHAPES = { Block: "B", Wedge: "W", Cylinder: "C", Ball: "S", Ellipsoid: "S", CornerWedge: "K" };
export const FARTHEST = 6000; // studs from the camera; things in other corners of the world cannot be seen
const SHARP = 420; // shadows are worked out for what is nearer than this

// Pictures that come with every Roblox client and what we draw instead.
const BUILT_IN = [[/fire/i, "sprite_flame"], [/smoke/i, "sprite_puff"], [/sparkle|star/i, "sprite_spark"]];

const ownPicture = (address, kind) => new RegExp(`^bogey://${kind}/(\\w+)$`).exec(address ?? "")?.[1];

export function cameraOf(scene) {
	if (scene.view) {
		const { eye, target, fov } = scene.view;
		const forward = M.normalize(M.subtract(target, eye));
		const right = M.normalize(M.cross(forward, Math.abs(forward[1]) > 0.999 ? [0, 0, -1] : [0, 1, 0]));
		return { eye, target, fov, forward, right, up: M.cross(right, forward) };
	}
	const m = scene.camera.cframe;
	const forward = [-m[5], -m[8], -m[11]];
	return {
		eye: m.slice(0, 3), target: M.add(m, forward), fov: scene.camera.fov, forward,
		right: [m[3], m[6], m[9]], up: [m[4], m[7], m[10]],
	};
}

function addMeshPart(world, content, part, surfaces) {
	const entry = content.index.meshes[part.mesh];
	const file = content.artFile(part.mesh);
	if (!entry || !file) {
		world.missing.push(part.mesh);
		return false;
	}
	const surface = surfaces.get(surfaceKey(part.mesh, part.cframe));
	const look = ownPicture(surface?.picture, "look");
	const clear = part.transparency.toFixed(2);
	// The middle of the part is the middle of the mesh's box.
	const factor = Math.max(...part.size) / Math.max(...entry.size);
	world.meshes.push({
		mesh: part.mesh, file,
		at: M.chain(part.cframe, M.scaling(factor), M.translation(...M.scale(entry.center, -1))),
		look: look ? `${look}@${clear}` : `material:${part.material}:${clear}:${part.reflectance.toFixed(2)}`,
		color: look ? surface.color : part.color,
	});
	return true;
}

const surfaceKey = (mesh, place) => `${mesh} ${place.slice(0, 3).map((v) => v.toFixed(2)).join(" ")}`;

// Neutral objects for everything that does not exist in the running game; the defaults of web/lighting.js are a course's.
export function lightingOf(scene) {
	const lighting = {
		Lighting: { ...scene.lighting },
		Atmosphere: { Density: 0, Haze: 0, Glare: 0 },
		Clouds: { Enabled: false },
		Bloom: { Enabled: false },
		ColorCorrection: { Enabled: false },
		Sky: { StarCount: 3000, SunAngularSize: 21, MoonAngularSize: 11 },
		Terrain: scene.water ?? {},
	};
	for (const effect of scene.effects) {
		const name = effect.class.replace(/Effect$/, "");
		if (lighting[name]) lighting[name] = { Enabled: true, ...effect };
	}
	return lighting;
}

export function skyPictures(content, sky) {
	const files = SKY_SIDES.map((side) => {
		const name = ownPicture(sky?.[side], "image");
		return name ? content.image(name) : null;
	});
	return files.every(Boolean) ? files : undefined;
}

export function pictureFile(content, address) {
	const own = ownPicture(address, "image");
	if (own) return { file: content.image(own), soft: true };
	const known = BUILT_IN.find(([pattern]) => pattern.test(address ?? ""))?.[1];
	return { file: known ? content.image(known) : null, soft: Boolean(address) };
}

export function addSceneParts(world, content, parts, surfaces) {
	for (const part of parts) {
		if (part.mesh && addMeshPart(world, content, part, surfaces)) continue;
		const { cframe: at, color, material, transparency, reflectance } = part;
		// Balls and cylinders stay round: the shorter side counts.
		const [x, y, z] = part.size;
		const least = Math.min(x, y, z);
		const size = part.shape === "Ball" ? [least, least, least] : part.shape === "Cylinder" ? [x, Math.min(y, z), Math.min(y, z)] : part.size;
		world.parts.push({ shape: SHAPES[part.shape] ?? "B", at, size, color, material, transparency, reflectance, noShadow: part.shadow === false });
	}
}

export const surfacesOf = (looks) => new Map((looks ?? []).map((s) => [surfaceKey(s.mesh, s.at), s]));
const linear = (hex) => [0, 2, 4].map((i) => (parseInt(hex.slice(i, i + 2), 16) / 255) ** 2.2);

// What a ViewportFrame shows (`scene` of its element in dumpGui), on a transparent background: its own lamp and ambient light,
// no shadows, no sky, no tone curve.
export function viewportJob(content, scene, { width, height }) {
	const camera = cameraOf(scene);
	const world = emptyWorld();
	addSceneParts(world, content, scene.parts, surfacesOf(scene.looks));
	const view = { eye: camera.eye, target: camera.target, up: camera.up, fov: camera.fov, near: 0.02, far: 500, width, height };
	const lighting = {
		Lighting: { ClockTime: 12, Brightness: 1, EnvironmentDiffuseScale: 0, EnvironmentSpecularScale: 0, GlobalShadows: false, ExposureCompensation: 0 },
		Atmosphere: { Density: 0, Haze: 0, Glare: 0 },
		Clouds: { Enabled: false }, Bloom: { Enabled: false }, ColorCorrection: { Enabled: false },
	};
	const ambient = linear(scene.ambient);
	const light = {
		direction: M.normalize(M.scale(scene.lightDirection, -1)), sunColor: linear(scene.lightColor),
		ambient, outdoorAmbient: ambient, backColor: [0, 0, 0], flat: true,
	};
	return { job: { ...buildJob(content, [{ world, views: [view] }], { lighting, time: 0 }), light, cutout: true }, missing: world.missing };
}

export function sceneJob(content, scene, { width, height } = {}) {
	const camera = cameraOf(scene);
	const near = (at, reach = FARTHEST) => M.length(M.subtract(at.slice(0, 3), camera.eye)) < reach;
	const world = emptyWorld();
	world.around = { center: camera.eye, reach: SHARP };

	addSceneParts(world, content, scene.parts.filter((part) => near(part.cframe, FARTHEST + Math.max(...part.size))), surfacesOf(scene.looks));
	world.terrain = scene.terrain ? terrainFromCalls(scene.terrain) : null;

	const lamps = scene.lights.filter((l) => near(l.cframe, 400 + l.Range));
	lamps.sort((a, b) => M.length(M.subtract(a.cframe, camera.eye)) - M.length(M.subtract(b.cframe, camera.eye)));
	for (const lamp of lamps) {
		const m = lamp.cframe;
		const cone = lamp.class === "PointLight" ? {} : { aim: [-m[5], -m[8], -m[11]], angle: lamp.Angle ?? 90 };
		world.lights.push({ at: m.slice(0, 3), color: lamp.Color, range: lamp.Range, brightness: lamp.Brightness, ...cone });
	}

	const sheets = [
		...scene.emitters.filter((e) => e.cframe && near(e.cframe, 800)).map((e, i) => emitterSheet(e, camera, i)),
		...(scene.beams ?? []).filter((b) => near(b.from, 1500)).map((b) => beamSheet(b, camera, scene.time ?? 0)),
		...scene.trails.filter((t) => t.history?.length > 1).map((t) => trailSheet(t, camera)),
	];
	world.sheets = sheets
		.filter((sheet) => sheet.points.length)
		.sort((a, b) => b.depth - a.depth)
		.map(({ texture, depth, ...sheet }) => ({ ...sheet, ...pictureFile(content, texture) }));

	const viewport = scene.camera.viewport;
	const view = { eye: camera.eye, target: camera.target, up: camera.up, fov: camera.fov, width: width ?? viewport[0], height: height ?? viewport[1] };
	const lighting = lightingOf(scene);
	const job = buildJob(content, [{ world, views: [view] }], {
		lighting, terrainColors: world.terrain?.colors, skyPictures: skyPictures(content, lighting.Sky), time: scene.time ?? 0,
	});
	return { job, missing: world.missing };
}

