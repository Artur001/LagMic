// The drawing page. Node sends a job, the page answers with a PNG.
//
// job = { stages: [{ world, views: [{ eye, target, fov, width, height, label?, up? }], overlay? }], columns?, lighting, looks,
// finishes, terrainColors, skyPictures?, time }
// Every stage is a scene of its own; all their views end up in one picture. `world` is described in lib/world.mjs.

import * as THREE from "three";

import { Batch, linear } from "./batch.js";
import { Glb } from "./glb.js";
import { resolve } from "./lighting.js";
import { Renderer } from "./renderer.js";
import * as GLSL from "./shaders.js";
import { sheetGeometry } from "./sheets.js";
import { CELL, NONE, surface, voxelize } from "./terrain.js";

const TEXTURE = 512;
const renderer = new Renderer();
const caches = { glb: new Map(), texture: new Map(), material: new Map(), look: new Map() };
const standard = {
	solid: renderer.litMaterial(GLSL.PART_VERTEX, GLSL.PART_FRAGMENT),
	clear: renderer.litMaterial(GLSL.PART_VERTEX, GLSL.PART_FRAGMENT, {}, { transparent: true, depthWrite: false }),
};

const url = (file) => `/file${file.split("/").map(encodeURIComponent).join("/")}`;

function once(cache, key, make) {
	if (!cache.has(key)) cache.set(key, make());
	return cache.get(key);
}

// Built-in materials ------------------------------------------------------------------------------------------------

async function loadMaterials(finishes, folder) {
	const names = Object.keys(finishes).filter((name) => finishes[name].layer >= 0).sort((a, b) => finishes[a].layer - finishes[b].layer);
	const key = names.join(",");
	if (renderer.loadedMaterials === key) return;
	renderer.loadedMaterials = key;
	const layers = Math.max(1, names.length);
	const stack = async (map, colorSpace) => {
		const data = new Uint8Array(TEXTURE * TEXTURE * 4 * layers).fill(128);
		await Promise.all(names.map(async (name, i) => {
			const file = `${folder}/${name}_${map}.rgba`;
			const bytes = await once(caches.material, file, async () => new Uint8Array(await (await fetch(url(file))).arrayBuffer()));
			data.set(bytes, i * TEXTURE * TEXTURE * 4);
		}));
		const texture = new THREE.DataArrayTexture(data, TEXTURE, TEXTURE, layers);
		texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
		texture.minFilter = THREE.LinearMipmapLinearFilter;
		texture.magFilter = THREE.LinearFilter;
		texture.generateMipmaps = true;
		texture.anisotropy = 4;
		texture.colorSpace = colorSpace;
		texture.needsUpdate = true;
		return texture;
	};
	renderer.shared.shadeMaps.value?.dispose();
	renderer.shared.reliefMaps.value?.dispose();
	[renderer.shared.shadeMaps.value, renderer.shared.reliefMaps.value] = await Promise.all([
		stack("shade", THREE.NoColorSpace), stack("relief", THREE.NoColorSpace),
	]);
}

// Our own textures ----------------------------------------------------------------------------------------------------

function loadTexture(file, colorSpace) {
	return once(caches.texture, file, async () => {
		const blob = await (await fetch(url(file))).blob();
		const bitmap = await createImageBitmap(blob, { premultiplyAlpha: "none", colorSpaceConversion: "none" });
		const texture = new THREE.Texture(bitmap);
		texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
		texture.minFilter = THREE.LinearMipmapLinearFilter;
		texture.anisotropy = 4;
		texture.flipY = false;
		texture.colorSpace = colorSpace;
		texture.needsUpdate = true;
		return texture;
	});
}

async function lookMaterial(look) {
	const maps = look.maps;
	const load = (name, space) => (maps[name] ? loadTexture(maps[name], space) : Promise.resolve(null));
	const [color, normal, rough, metal, emissive] = await Promise.all([
		load("color", THREE.SRGBColorSpace), load("normal", THREE.NoColorSpace), load("rough", THREE.NoColorSpace),
		load("metal", THREE.NoColorSpace), load("emissive", THREE.SRGBColorSpace),
	]);
	const soft = look.soft; // shadows and other pictures with alpha
	const faded = look.transparency > 0.01;
	return renderer.litMaterial(GLSL.PART_VERTEX, GLSL.LOOK_FRAGMENT, {
		colorMap: { value: color }, normalMap: { value: normal ?? color }, roughMap: { value: rough ?? color },
		metalMap: { value: metal ?? color }, emissiveMap: { value: emissive ?? color },
		mapsOn: { value: new THREE.Vector4(normal ? 1 : 0, rough ? 1 : 0, metal ? 1 : 0, emissive ? 1 : 0) },
	}, {
		...((soft || faded) && { transparent: true, depthWrite: false }),
		...(soft && { polygonOffset: true, polygonOffsetFactor: -1, polygonOffsetUnits: -1 }),
	});
}

// Scene ---------------------------------------------------------------------------------------------------------------

function addMesh(scene, geometry, material, { solid = true, shadow = true, order = 0 } = {}) {
	const mesh = new THREE.Mesh(geometry, material);
	mesh.frustumCulled = false;
	mesh.userData = { solid, shadow };
	mesh.renderOrder = order;
	scene.add(mesh);
	return mesh;
}

function addParts(scene, parts, finishes, box) {
	const solid = new Batch();
	const backdrop = new Batch(); // neither throws a shadow
	const clear = [];
	for (const part of parts) {
		if (part.transparency >= 0.99) continue;
		if (part.transparency > 0.01 || part.material === "Glass") clear.push(part);
		else if (part.noShadow) backdrop.part(part, finishes[part.material] ?? finishes.SmoothPlastic);
		else solid.part(part, finishes[part.material] ?? finishes.SmoothPlastic);
	}
	if (solid.vertices) {
		const mesh = addMesh(scene, solid.geometry(), standard.solid);
		mesh.geometry.computeBoundingBox();
		box.union(mesh.geometry.boundingBox);
	}
	if (backdrop.vertices) addMesh(scene, backdrop.geometry(), standard.solid, { shadow: false });
	for (const part of clear) {
		const batch = new Batch();
		const seen = part.material === "Glass" ? { ...part, transparency: Math.max(part.transparency, 0.25) } : part;
		batch.part(seen, finishes[part.material] ?? finishes.SmoothPlastic);
		const mesh = addMesh(scene, batch.geometry(), standard.clear, { solid: false, shadow: part.transparency < 0.5, order: 3 });
		mesh.geometry.computeBoundingBox();
		mesh.geometry.computeBoundingSphere();
		mesh.userData.center = mesh.geometry.boundingSphere.center;
		box.union(mesh.geometry.boundingBox);
	}
}

async function addMeshes(scene, meshes, looks, finishes, box) {
	const groups = new Map();
	for (const item of meshes) {
		const glb = await once(caches.glb, item.file, () => Glb.load(url(item.file)));
		const primitives = glb.mesh(item.mesh);
		if (!primitives) {
			console.warn(`mesh "${item.mesh}" is in the index but not in ${item.file}`);
			continue;
		}
		if (!groups.has(item.look)) groups.set(item.look, new Batch());
		const batch = groups.get(item.look);
		const look = looks[item.look] ?? { finish: "SmoothPlastic", maps: null, missing: true };
		const finish = finishes[look.finish] ?? finishes.SmoothPlastic;
		const m = item.at;
		const tint = linear(item.color ?? "FFFFFF");
		const flip = m[3] * (m[7] * m[11] - m[8] * m[10]) - m[4] * (m[6] * m[11] - m[8] * m[9]) + m[5] * (m[6] * m[10] - m[7] * m[9]) < 0;
		const surface = [look.maps ? -1 : finish.layer, finish.rough, finish.metal, look.reflectance ?? 0];
		const alpha = 1 - (look.transparency ?? 0);
		for (const p of primitives) batch.mesh(p, m, flip, look.maps ? null : p.color, tint, alpha, surface, look.maps ? 0 : finish.glow);
	}
	for (const [name, batch] of groups) {
		const look = looks[name] ?? {};
		const clear = (look.transparency ?? 0) > 0.01 || look.finish === "Glass";
		const material = look.maps ? await once(caches.look, JSON.stringify(look), () => lookMaterial(look)) : clear ? standard.clear : standard.solid;
		const plain = !clear && !look.soft;
		const mesh = addMesh(scene, batch.geometry(), material, { solid: plain, shadow: plain, order: plain ? 0 : look.soft ? 2 : 3 });
		mesh.geometry.computeBoundingBox();
		if (plain) box.union(mesh.geometry.boundingBox);
	}
}

// mats: material names, voxels count them from 1
function addLand(scene, voxels, mats, colors, finishes, box) {
	const { vertices, triangles } = surface(voxels);
	if (!triangles.length) return;
	const names = ["position", "normal", "weight", "layers", "axes"];
	const fields = Object.fromEntries(names.map((name) => [name, new Float32Array(triangles.length * 9)]));
	const finishOf = vertices.map((v) => finishes[mats[v.layer - 1]] ?? finishes.Grass);
	const axisOf = vertices.map((v) => {
		const [x, y, z] = v.normal.map(Math.abs);
		return y >= 0.62 ? 1 : x > z ? 0 : 2;
	});
	triangles.forEach((corners, t) => {
		corners.forEach((n, i) => {
			const at = t * 9 + i * 3;
			fields.position.set(vertices[n].position, at);
			fields.normal.set(vertices[n].normal, at);
			fields.weight[at + i] = 1;
			fields.layers.set(corners.map((c) => finishOf[c].layer), at);
			fields.axes.set(corners.map((c) => axisOf[c]), at);
		});
	});
	const geometry = new THREE.BufferGeometry();
	for (const [name, data] of Object.entries(fields)) geometry.setAttribute(name, new THREE.BufferAttribute(data, 3));
	const landColor = Array.from({ length: 24 }, () => new THREE.Vector3(1, 1, 1));
	const landFinish = Array.from({ length: 24 }, () => new THREE.Vector4(0.1, 0, 0, 0));
	for (const name of mats) {
		const finish = finishes[name] ?? finishes.Grass;
		landColor[finish.layer].fromArray(linear(colors[name] ?? "808080"));
		landFinish[finish.layer].set(1 / finish.studs, finish.metal, finish.glow, 0);
	}
	const mesh = addMesh(scene, geometry, renderer.litMaterial(GLSL.LAND_VERTEX, GLSL.LAND_FRAGMENT, { landColor: { value: landColor }, landFinish: { value: landFinish } }));
	mesh.geometry.computeBoundingBox();
	box.union(mesh.geometry.boundingBox);
}

// Water of a height map: the whole sea, or every column that has a low one beside it (ponds reach under their shore).
function mapWater({ x0, z0, nx, nz, top, water, sea }) {
	if (water === undefined || water === null) return [];
	if (sea) return [[x0 - 3000, z0 - 3000, x0 + nx * CELL + 3000, z0 + nz * CELL + 3000, water]];
	const low = (i, k) => {
		const t = i >= 0 && k >= 0 && i < nx && k < nz ? top[k * nx + i] : NONE;
		return t !== NONE && t / 10 < water;
	};
	const quads = [];
	for (let k = 0; k < nz; k++) {
		for (let i = 0; i < nx; i++) {
			if (top[k * nx + i] === NONE) continue;
			const wet = [-1, 0, 1].some((a) => [-1, 0, 1].some((b) => low(i + a, k + b)));
			if (wet) quads.push([x0 + i * CELL - 2, z0 + k * CELL - 2, x0 + i * CELL + 2, z0 + k * CELL + 2, water]);
		}
	}
	return quads;
}

// quads: [x low, z low, x high, z high, height of the surface]
function addWater(scene, quads, light, time) {
	if (!quads.length) return;
	const position = [];
	for (const [ax, az, bx, bz, y] of quads) position.push(ax, y, az, ax, y, bz, bx, y, bz, ax, y, az, bx, y, bz, bx, y, az);
	const geometry = new THREE.BufferGeometry();
	geometry.setAttribute("position", new THREE.BufferAttribute(new Float32Array(position), 3));
	geometry.setAttribute("normal", new THREE.BufferAttribute(new Float32Array(position.length).map((_, i) => (i % 3 === 1 ? 1 : 0)), 3));
	const look = light.Terrain;
	const material = renderer.litMaterial(GLSL.PART_VERTEX, GLSL.WATER_FRAGMENT, {
		waterColor: { value: new THREE.Vector3(...linear(look.WaterColor)) },
		waterParams: { value: new THREE.Vector4(look.WaterTransparency, look.WaterReflectance, look.WaterWaveSize, time) },
	}, { transparent: true, depthWrite: true, side: THREE.DoubleSide });
	addMesh(scene, geometry, material, { solid: false, shadow: false, order: 2 }).userData.water = true;
}

// Particles, beams and trails, see lib/particles.mjs. Furthest first.
async function addSheets(scene, sheets, light) {
	const level = Math.min(1.1, light.sunColor[1] * 0.7 + light.outdoorAmbient[1] * 1.5);
	await Promise.all(sheets.map(async (sheet, i) => {
		const picture = sheet.file ? await loadTexture(sheet.file, THREE.SRGBColorSpace) : null;
		const material = renderer.solidMaterial(GLSL.SHEET_VERTEX, GLSL.SHEET_FRAGMENT, {
			picture: { value: picture }, mode: { value: picture ? 0 : sheet.soft ? 2 : 1 }, emission: { value: sheet.emission },
		}, {
			transparent: true, depthWrite: false, side: THREE.DoubleSide,
			blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneMinusSrcAlphaFactor,
		});
		const brightness = sheet.brightness * (1 - sheet.influence) + level * sheet.influence;
		addMesh(scene, sheetGeometry(sheet, brightness), material, { solid: false, shadow: false, order: 6 + i / sheets.length }).userData.own = true;
	}));
}

// The six pictures of a Sky object in the order of the shader.
async function loadSky(files) {
	if (!files) return null;
	return once(caches.texture, files.join(), async () => {
		const bitmaps = await Promise.all(files.map(async (file) => createImageBitmap(await (await fetch(url(file))).blob())));
		const size = bitmaps[0].width;
		const pen = Object.assign(document.createElement("canvas"), { width: size, height: size }).getContext("2d", { willReadFrequently: true });
		const data = new Uint8Array(size * size * 4 * 6);
		bitmaps.forEach((bitmap, i) => {
			pen.drawImage(bitmap, 0, 0, size, size);
			data.set(pen.getImageData(0, 0, size, size).data, i * size * size * 4);
		});
		const texture = new THREE.DataArrayTexture(data, size, size, 6);
		texture.minFilter = THREE.LinearMipmapLinearFilter;
		texture.magFilter = THREE.LinearFilter;
		texture.generateMipmaps = true;
		texture.needsUpdate = true;
		return texture;
	});
}

const GLOW_STYLES = {
	torch: ["FF9A3D", 2.4, 3], candle: ["FFC36B", 0.9, 2], embers: ["FF7A2E", 1.2, 1.5], sparks: ["FFD27A", 1, 2], fireflies: ["C8FF7A", 1.6, 0.8],
	portal: ["9FD0FF", 3.2, 1.2], magic_dust: ["E0B0FF", 1.8, 0.8], cannon_fuse: ["FFB04A", 0.7, 3], stardust: ["CFE8FF", 1.8, 0.8],
	ghost_wisp: ["9FFFD0", 1.8, 1], ice_glitter: ["DFF6FF", 1.4, 0.8], pollen: ["FFF6C8", 1.5, 0.25], steam: ["F2F4F6", 2, 0.25],
	chimney_smoke: ["D8D8DC", 2.4, 0.25], mist: ["E8EEF4", 3.5, 0.2], snow_gust: ["FFFFFF", 3, 0.3], bubbles: ["DDF4FF", 1.2, 0.4],
	leaves: ["9CCB5A", 1.2, 0.2], splash_idle: ["E8F8FF", 1.4, 0.4], wind: ["FFFFFF", 2.4, 0.12], confetti_idle: ["FFB0D0", 1.5, 0.3],
};

function addGlows(scene, glows) {
	if (!glows.length) return;
	const fields = { position: [], center: [], color: [] };
	for (const glow of glows) {
		const [color, size, strength] = GLOW_STYLES[glow.effect] ?? ["FFFFFF", 1.5, 0.5];
		const rgb = linear(glow.color ?? color).map((c) => c * strength);
		const radius = size * (glow.scale ?? 1) * 0.6;
		for (const [x, y] of [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]) {
			fields.position.push(x, y, radius);
			fields.center.push(glow.at[0], glow.at[1], glow.at[2]);
			fields.color.push(...rgb, 0);
		}
	}
	const geometry = new THREE.BufferGeometry();
	geometry.setAttribute("position", new THREE.BufferAttribute(new Float32Array(fields.position), 3));
	geometry.setAttribute("center", new THREE.BufferAttribute(new Float32Array(fields.center), 3));
	geometry.setAttribute("color", new THREE.BufferAttribute(new Float32Array(fields.color), 4));
	const material = renderer.solidMaterial(GLSL.GLOW_VERTEX, GLSL.GLOW_FRAGMENT, {}, {
		transparent: true, depthWrite: false, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneMinusSrcAlphaFactor,
	});
	addMesh(scene, geometry, material, { solid: false, shadow: false, order: 5 });
}

function overlayScene(overlay) {
	if (!overlay) return null;
	const scene = new THREE.Scene();
	const dim = renderer.dimmer(0.35); // so that the lines stand out
	scene.add(dim);
	const add = (data, Type, options) => {
		if (!data?.length) return;
		const position = new Float32Array((data.length / 7) * 3);
		const color = new Float32Array((data.length / 7) * 4);
		for (let i = 0; i * 7 < data.length; i++) {
			position.set(data.slice(i * 7, i * 7 + 3), i * 3);
			color.set(data.slice(i * 7 + 3, i * 7 + 7), i * 4);
		}
		const geometry = new THREE.BufferGeometry();
		geometry.setAttribute("position", new THREE.BufferAttribute(position, 3));
		geometry.setAttribute("color", new THREE.BufferAttribute(color, 4));
		const object = new Type(geometry, renderer.solidMaterial(GLSL.LINE_VERTEX, GLSL.LINE_FRAGMENT, {}, options));
		object.frustumCulled = false;
		scene.add(object);
	};
	add(overlay.fills, THREE.Mesh, { transparent: true, depthTest: false, depthWrite: false, side: THREE.DoubleSide });
	add(overlay.lines, THREE.LineSegments, { transparent: true, depthTest: false, depthWrite: false });
	return scene;
}

function cameraFor(view) {
	const camera = new THREE.PerspectiveCamera(view.fov ?? 70, view.width / view.height, view.near ?? 0.2, view.far ?? 6000);
	camera.position.set(...view.eye);
	camera.up.set(...(view.up ?? [0, 1, 0]));
	camera.lookAt(...view.target);
	return camera;
}

async function buildStage(stage, job, light) {
	const { world } = stage;
	const scene = new THREE.Scene();
	const box = new THREE.Box3();
	addParts(scene, world.parts, job.finishes, box);
	await addMeshes(scene, world.meshes, job.looks, job.finishes, box);
	const { terrain } = world;
	if (terrain?.blocks) {
		for (const block of terrain.blocks) addLand(scene, block, terrain.mats, job.terrainColors, job.finishes, box);
		addWater(scene, terrain.quads, light, job.time ?? 0);
	} else if (terrain) {
		const voxels = !terrain.onlyWater && voxelize(terrain);
		if (voxels) addLand(scene, voxels, terrain.mats, job.terrainColors, job.finishes, box);
		addWater(scene, mapWater(terrain), light, job.time ?? 0);
	}
	addGlows(scene, world.glows);
	await addSheets(scene, world.sheets ?? [], light);
	// Shadows stay sharp near the camera when there are other holes far away.
	const { around } = world;
	if (around) box.intersect(new THREE.Box3().setFromCenterAndSize(new THREE.Vector3(...around.center), new THREE.Vector3().setScalar(around.reach * 2)));
	if (box.isEmpty()) box.setFromCenterAndSize(new THREE.Vector3(...(around?.center ?? [0, 0, 0])), new THREE.Vector3(10, 10, 10));
	const sphere = box.getBoundingSphere(new THREE.Sphere());
	return { scene, sphere };
}

// One view on nothing: drawn before black and before white, the difference tells how much one can see through each pixel.
function drawCutout(scene, view, pen, x, y) {
	const { width, height } = view;
	const camera = cameraFor(view);
	const seen = ["#000000", "#ffffff"].map((color) => {
		scene.userData.sky = false;
		scene.userData.background = new THREE.Color(color);
		renderer.draw(scene, camera, width, height);
		pen.drawImage(renderer.gl.domElement, x, y);
		return pen.getImageData(x, y, width, height);
	});
	const [dark, bright] = seen.map((s) => s.data);
	for (let i = 0; i < dark.length; i += 4) {
		const alpha = 1 - Math.max(0, bright[i + 1] - dark[i + 1]) / 255;
		for (let c = 0; c < 3; c++) dark[i + c] = alpha > 0 ? Math.min(255, dark[i + c] / alpha) : 0;
		dark[i + 3] = alpha * 255;
	}
	pen.putImageData(seen[0], x, y);
}

window.draw = async (job) => {
	const start = performance.now();
	await loadMaterials(job.finishes, job.materialFolder);
	const light = lightOf(job.lighting);
	Object.assign(light, job.light); // a ViewportFrame has a lamp of its own

	const views = job.stages.flatMap((stage) => stage.views);
	const columns = Math.min(job.columns ?? Math.ceil(Math.sqrt(views.length)), views.length);
	const [width, height] = [Math.max(...views.map((v) => v.width)), Math.max(...views.map((v) => v.height))];
	const band = views.some((v) => v.label) ? 22 : 0;
	const canvas = document.createElement("canvas");
	canvas.width = width * columns;
	canvas.height = (height + band) * Math.ceil(views.length / columns);
	const pen = canvas.getContext("2d", { willReadFrequently: Boolean(job.cutout) });
	pen.fillStyle = "#1b1d22";
	pen.fillRect(0, 0, canvas.width, canvas.height);
	pen.font = "600 13px system-ui, sans-serif";
	pen.textBaseline = "middle";
	let place = 0;
	for (const stage of job.stages) {
		const { scene, sphere } = await buildStage(stage, job, light);
		renderer.setLight(light, stage.world.lights.map((lamp) => ({ ...lamp, color: linear(lamp.color) })), {
			fogStart: light.Atmosphere.StartDistance ?? 0, skyPictures: await loadSky(job.skyPictures),
		});
		console.log(`stage built after ${Math.round(performance.now() - start)} ms`);
		renderer.drawShadows(scene, sphere);
		const overlay = overlayScene(stage.overlay);
		for (const view of stage.views) {
			if (job.cutout) {
				drawCutout(scene, view, pen, 0, 0);
				continue;
			}
			renderer.draw(scene, cameraFor(view), view.width, view.height, overlay);
			console.log(`${view.label ?? "picture"} after ${Math.round(performance.now() - start)} ms`);
			const x = (place % columns) * width;
			const y = Math.floor(place / columns) * (height + band);
			pen.drawImage(renderer.gl.domElement, x, y + band);
			if (view.label) {
				pen.fillStyle = "#f3f4f6";
				pen.fillText(view.label, x + 8, y + band / 2 + 1, width - 12);
			}
			place++;
		}
		scene.traverse((node) => node !== renderer.sky && node.geometry?.dispose());
	}
	console.log(`drawn in ${Math.round(performance.now() - start)} ms`);
	return encoded(canvas, "image/png");
};

// Films: what stands still is built once, every picture only brings what moves (lib/take.mjs) -----------------------------

let film = null;

// job: as for draw(), but with `world` for what stands still and `moving`: a list of { parts, meshes } by number.
window.openFilm = async (job) => {
	film?.scene.traverse((node) => node !== renderer.sky && node.geometry?.dispose());
	await loadMaterials(job.finishes, job.materialFolder);
	const light = lightOf(job.lighting);
	const { scene, sphere } = await buildStage({ world: job.world }, job, light);
	const moving = new THREE.Scene(); // a scene of its own, so that its shadows can be drawn alone
	scene.add(moving);
	film = { job, scene, sphere, moving, sky: await loadSky(job.skyPictures), lighting: null };
	film.water = scene.children.filter((node) => node.userData.water).map((node) => node.material);
};

// picture: { moving: numbers, sheets, lights, lighting, time, view }. Returns a JPEG.
window.drawFilm = async (picture, quality) => {
	const start = performance.now();
	const { job, scene, sphere, moving } = film;
	for (const node of [...moving.children]) {
		node.geometry.dispose();
		if (node.userData.own) node.material.dispose();
		moving.remove(node);
	}
	const lighting = JSON.stringify(picture.lighting);
	if (film.lighting !== lighting) {
		const before = film.light;
		film.light = lightOf(picture.lighting);
		renderer.setLight(film.light, [], { fogStart: film.light.Atmosphere.StartDistance ?? 0, skyPictures: film.sky });
		// Flashes change colours, not where the sun is.
		if (!before || before.direction.join() !== film.light.direction.join()) renderer.keepShadows(scene, sphere);
		film.lighting = lighting;
	}
	renderer.setLamps(picture.lights.map((lamp) => ({ ...lamp, color: linear(lamp.color) })));
	for (const material of film.water) material.uniforms.waterParams.value.w = picture.time;

	const things = picture.moving.map((n) => job.moving[n]);
	addParts(moving, things.flatMap((t) => t.parts), job.finishes, new THREE.Box3());
	await addMeshes(moving, things.flatMap((t) => t.meshes), job.looks, job.finishes, new THREE.Box3());
	renderer.addShadows(moving, sphere);
	await addSheets(moving, picture.sheets, film.light);
	const built = performance.now();
	const { view } = picture;
	renderer.draw(scene, cameraFor(view), view.width, view.height);
	const bytes = await encoded(renderer.gl.domElement, "image/jpeg", quality);
	console.log(`built ${Math.round(built - start)} ms, drawn ${Math.round(performance.now() - built)} ms`);
	return bytes;
};

function lightOf(lighting) {
	const light = resolve(lighting);
	light.haze = { color: linear(light.Atmosphere.Color), decay: linear(light.Atmosphere.Decay) };
	light.cloudColor = linear(light.Clouds.Color);
	light.tint = [0, 2, 4].map((i) => parseInt(light.ColorCorrection.TintColor.slice(i, i + 2), 16) / 255);
	return light;
}

async function encoded(canvas, type, quality) {
	const blob = await new Promise((done) => canvas.toBlob(done, type, quality));
	const bytes = new Uint8Array(await blob.arrayBuffer());
	let text = "";
	for (let i = 0; i < bytes.length; i += 32768) text += String.fromCharCode(...bytes.subarray(i, i + 32768));
	return btoa(text);
}

window.ready = true;
