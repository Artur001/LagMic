// The drawing page. Node sends a job, the page answers with a PNG.
//
// job = { stages: [{ world, views: [{ eye, target, fov, width, height, label?, up? }], overlay? }], columns?, lighting, looks, finishes, ... }
// Every stage is a scene of its own; all their views end up in one picture. `world` is described in lib/world.mjs.

import * as THREE from "three";

import { Batch, linear } from "./batch.js";
import { Glb } from "./glb.js";
import { resolve } from "./lighting.js";
import { Renderer } from "./renderer.js";
import * as GLSL from "./shaders.js";
import { surface, voxelize } from "./terrain.js";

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
	return renderer.litMaterial(GLSL.PART_VERTEX, GLSL.LOOK_FRAGMENT, {
		colorMap: { value: color }, normalMap: { value: normal ?? color }, roughMap: { value: rough ?? color },
		metalMap: { value: metal ?? color }, emissiveMap: { value: emissive ?? color },
		mapsOn: { value: new THREE.Vector4(normal ? 1 : 0, rough ? 1 : 0, metal ? 1 : 0, emissive ? 1 : 0) },
	}, soft ? { transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -1, polygonOffsetUnits: -1 } : {});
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
	const backdrop = new Batch();
	const clear = [];
	for (const part of parts) {
		if (part.transparency >= 0.99) continue;
		if (part.backdrop) backdrop.part(part, finishes[part.material]);
		else if (part.transparency > 0.01 || part.material === "Glass") clear.push(part);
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
		for (const p of primitives) {
			const count = p.index ? p.index.length : p.position.count;
			for (let k = 0; k < count; k++) {
				const corner = flip ? k - (k % 3) + [0, 2, 1][k % 3] : k;
				const i = p.index ? p.index[corner] : corner;
				const [x, y, z] = [p.position.data[i * 3], p.position.data[i * 3 + 1], p.position.data[i * 3 + 2]];
				const n = p.normal ? [p.normal.data[i * 3], p.normal.data[i * 3 + 1], p.normal.data[i * 3 + 2]] : [0, 1, 0];
				const uv = p.uv ? [p.uv.data[i * 2], p.uv.data[i * 2 + 1]] : [0, 0];
				let color = [...tint, 1 - (look.transparency ?? 0)];
				if (p.color && !look.maps) {
					const w = p.color.width;
					color = [0, 1, 2].map((c) => p.color.data[i * w + c] * tint[c]).concat((w === 4 ? p.color.data[i * w + 3] : 1) * color[3]);
				}
				const turned = [m[3] * n[0] + m[4] * n[1] + m[5] * n[2], m[6] * n[0] + m[7] * n[1] + m[8] * n[2], m[9] * n[0] + m[10] * n[1] + m[11] * n[2]];
				const length = Math.hypot(...turned) || 1;
				batch.vertex(
					[m[3] * x + m[4] * y + m[5] * z + m[0], m[6] * x + m[7] * y + m[8] * z + m[1], m[9] * x + m[10] * y + m[11] * z + m[2]],
					turned.map((v) => v / length), uv, color,
					[look.maps ? -1 : finish.layer, finish.rough, finish.metal, look.reflectance ?? 0], look.maps ? 0 : finish.glow,
				);
			}
		}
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

function addLand(scene, terrain, colors, finishes, box) {
	const voxels = !terrain.onlyWater && voxelize(terrain);
	if (voxels) {
		const { vertices, triangles } = surface(voxels);
		const fields = { position: [], normal: [], weight: [], layers: [], axes: [] };
		const finishOf = vertices.map((v) => finishes[terrain.mats[v.layer - 1]] ?? finishes.Grass);
		const axisOf = vertices.map((v) => {
			const [x, y, z] = v.normal.map(Math.abs);
			return y >= 0.62 ? 1 : x > z ? 0 : 2;
		});
		for (const corners of triangles) {
			corners.forEach((n, i) => {
				fields.position.push(...vertices[n].position);
				fields.normal.push(...vertices[n].normal);
				fields.weight.push(i === 0 ? 1 : 0, i === 1 ? 1 : 0, i === 2 ? 1 : 0);
				fields.layers.push(...corners.map((c) => finishOf[c].layer));
				fields.axes.push(...corners.map((c) => axisOf[c]));
			});
		}
		const geometry = new THREE.BufferGeometry();
		for (const [name, data] of Object.entries(fields)) geometry.setAttribute(name, new THREE.BufferAttribute(new Float32Array(data), 3));
		const landColor = Array.from({ length: 24 }, () => new THREE.Vector3(1, 1, 1));
		const landFinish = Array.from({ length: 24 }, () => new THREE.Vector4(0.1, 0, 0, 0));
		for (const name of terrain.mats) {
			const finish = finishes[name] ?? finishes.Grass;
			landColor[finish.layer].fromArray(linear(colors[name] ?? "808080"));
			landFinish[finish.layer].set(1 / finish.studs, finish.metal, finish.glow, 0);
		}
		const mesh = addMesh(scene, geometry, renderer.litMaterial(GLSL.LAND_VERTEX, GLSL.LAND_FRAGMENT, { landColor: { value: landColor }, landFinish: { value: landFinish } }));
		mesh.geometry.computeBoundingBox();
		box.union(mesh.geometry.boundingBox);
	}
}

function addWater(scene, terrain, light, time) {
	if (terrain.water === undefined || terrain.water === null) return;
	const { x0, z0, nx, nz, water } = terrain;
	const position = [];
	const quad = (ax, az, bx, bz) => position.push(ax, water, az, ax, water, bz, bx, water, bz, ax, water, az, bx, water, bz, bx, water, az);
	if (terrain.sea) {
		quad(x0 - 3000, z0 - 3000, x0 + nx * 4 + 3000, z0 + nz * 4 + 3000);
	} else {
		for (let k = 0; k < nz; k++) {
			for (let i = 0; i < nx; i++) {
				const top = terrain.top[k * nx + i];
				if (top !== -9999 && top / 10 < water) quad(x0 + i * 4 - 2, z0 + k * 4 - 2, x0 + i * 4 + 2, z0 + k * 4 + 2);
			}
		}
	}
	if (!position.length) return;
	const geometry = new THREE.BufferGeometry();
	geometry.setAttribute("position", new THREE.BufferAttribute(new Float32Array(position), 3));
	geometry.setAttribute("normal", new THREE.BufferAttribute(new Float32Array(position.length).map((_, i) => (i % 3 === 1 ? 1 : 0)), 3));
	const water3 = light.Terrain;
	const material = renderer.litMaterial(GLSL.PART_VERTEX, GLSL.WATER_FRAGMENT, {
		waterColor: { value: new THREE.Vector3(...linear(water3.WaterColor)) },
		waterParams: { value: new THREE.Vector4(water3.WaterTransparency, water3.WaterReflectance, water3.WaterWaveSize, time) },
	}, { transparent: true, depthWrite: true, side: THREE.DoubleSide });
	addMesh(scene, geometry, material, { solid: false, shadow: false, order: 2 });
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
	if (world.terrain) {
		addLand(scene, world.terrain, job.terrainColors, job.finishes, box);
		addWater(scene, world.terrain, light, job.time ?? 0);
	}
	addGlows(scene, world.glows);
	if (box.isEmpty()) box.setFromCenterAndSize(new THREE.Vector3(), new THREE.Vector3(10, 10, 10));
	return { scene, sphere: box.getBoundingSphere(new THREE.Sphere()) };
}

window.draw = async (job) => {
	const start = performance.now();
	await loadMaterials(job.finishes, job.materialFolder);
	const light = resolve(job.lighting);
	light.haze = { color: linear(light.Atmosphere.Color), decay: linear(light.Atmosphere.Decay) };
	light.cloudColor = linear(light.Clouds.Color);
	light.tint = [0, 2, 4].map((i) => parseInt(light.ColorCorrection.TintColor.slice(i, i + 2), 16) / 255);

	const views = job.stages.flatMap((stage) => stage.views);
	const columns = Math.min(job.columns ?? Math.ceil(Math.sqrt(views.length)), views.length);
	const [width, height] = [Math.max(...views.map((v) => v.width)), Math.max(...views.map((v) => v.height))];
	const band = views.some((v) => v.label) ? 22 : 0;
	const canvas = document.createElement("canvas");
	canvas.width = width * columns;
	canvas.height = (height + band) * Math.ceil(views.length / columns);
	const pen = canvas.getContext("2d");
	pen.fillStyle = "#1b1d22";
	pen.fillRect(0, 0, canvas.width, canvas.height);
	pen.font = "600 13px system-ui, sans-serif";
	pen.textBaseline = "middle";
	let place = 0;
	for (const stage of job.stages) {
		const { scene, sphere } = await buildStage(stage, job, light);
		renderer.setLight(light, stage.world.lights.map((lamp) => ({ ...lamp, color: linear(lamp.color) })), { fogStart: light.Atmosphere.StartDistance ?? 0 });
		renderer.drawShadows(scene, sphere);
		const overlay = overlayScene(stage.overlay);
		for (const view of stage.views) {
			renderer.draw(scene, cameraFor(view), view.width, view.height, overlay);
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
	const blob = await new Promise((done) => canvas.toBlob(done, "image/png"));
	const bytes = new Uint8Array(await blob.arrayBuffer());
	let text = "";
	for (let i = 0; i < bytes.length; i += 32768) text += String.fromCharCode(...bytes.subarray(i, i + 32768));
	return btoa(text);
};

window.ready = true;
