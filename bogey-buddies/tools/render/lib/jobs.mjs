// Puts together what the drawing page needs besides the world itself: finishes of the built-in materials, the looks
// with their texture files, terrain colours.

import { MATERIALS, PLAIN, prepareMaterials } from "./materials.mjs";

// The pictures of a Sky object in the order in which web/shaders.js reads them.
export const SKY_SIDES = ["SkyboxFt", "SkyboxLf", "SkyboxBk", "SkyboxRt", "SkyboxUp", "SkyboxDn"];

// Light and sky of a course as src/client/World/Theme.luau shows them: once all six pictures of its painted sky are there,
// the values in `painted` take the place of the usual ones. `pictures` false: how it looks before the art was imported.
export function moodOf(content, course, pictures = true) {
	const { painted, lighting } = course ?? {};
	const files = SKY_SIDES.map((side) => (painted && pictures ? content.image(`sky_${painted.sky}_${side.slice(-2).toLowerCase()}`) : null));
	if (!files.every(Boolean)) return { lighting };
	const { sky, ...changes } = painted;
	const mood = { ...lighting };
	for (const [section, values] of Object.entries(changes)) mood[section] = { ...mood[section], ...values };
	return { lighting: mood, skyPictures: files };
}

// Roblox's own defaults (Terrain.MaterialColors).
export const TERRAIN_COLORS = {
	Grass: "6A7F3F", Slate: "3F7F6B", Concrete: "7F663F", Brick: "8A563E", Sand: "8F7E5F", WoodPlanks: "8B6D4F", Rock: "666C6F",
	Glacier: "65B0EA", Snow: "C3C7DA", Sandstone: "895A47", Mud: "3A2E24", Basalt: "1E1E25", Ground: "665C3B", CrackedLava: "E89C4A",
	Asphalt: "737B6B", Cobblestone: "847B5A", Ice: "81C2E0", LeafyGrass: "73844A", Salt: "C6BDB5", Limestone: "CEAD94", Pavement: "94948C",
};

// name -> { layer: number of its picture or -1, studs, rough, metal, glow }
function finishesOf(names) {
	const wanted = [...new Set(["SmoothPlastic", ...names])];
	const textured = wanted.filter((name) => MATERIALS[name]).sort();
	prepareMaterials(textured);
	const finishes = {};
	for (const name of wanted) {
		const material = MATERIALS[name];
		const plain = PLAIN[name] ?? PLAIN.SmoothPlastic;
		finishes[name] = material
			? { layer: textured.indexOf(name), studs: material.studs, rough: 0.8, metal: material.metal, glow: name === "CrackedLava" ? 1.6 : 0 }
			: { layer: -1, studs: 1, rough: plain.rough, metal: plain.metal, glow: plain.glow ?? 0 };
	}
	return finishes;
}

// stages: [{ world, views, overlay? }], see web/main.js. Each world was made by lib/world.mjs.
export function buildJob(content, stages, { lighting, terrainColors, ...rest }) {
	const used = new Set();
	const looks = {};
	for (const { world } of stages) {
		for (const part of world.parts) used.add(part.material);
		for (const name of world.terrain?.mats ?? []) used.add(name);
		for (const { look: name } of world.meshes) looks[name] ??= describeLook(content, name);
	}
	for (const look of Object.values(looks)) used.add(look.finish);
	return { stages, lighting, looks, finishes: finishesOf(used), terrainColors: { ...TERRAIN_COLORS, ...terrainColors }, ...rest };
}

// "material:Fabric:0.00:0.00" stands for a mesh in a built-in material, as the running game may show one, and "felt@0.60" for a
// look on a part that the game has faded.
function describeLook(content, name) {
	if (name?.startsWith("material:")) {
		const [, finish, transparency, reflectance] = name.split(":");
		return { maps: null, finish, soft: false, transparency: Number(transparency), reflectance: Number(reflectance) };
	}
	const [id, faded] = (name ?? "").split("@");
	const look = content.looks[id] ?? {};
	return {
		maps: look.texture ? content.texture(look.texture) : null,
		finish: look.material ?? "SmoothPlastic",
		soft: ["shade", "blob"].includes(id),
		transparency: Math.max(look.transparency ?? 0, Number(faded ?? 0)),
		reflectance: look.reflectance ?? 0,
	};
}
