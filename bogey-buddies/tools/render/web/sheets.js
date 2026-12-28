// Turns the flat pictures of lib/particles.mjs into geometry.

import * as THREE from "three";

import { linear } from "./batch.js";

// sheet: { points: [x, y, z, u, v, "RRGGBB", alpha] per corner, four corners per quad, going round }
export function sheetGeometry({ points }, brightness) {
	const count = points.length;
	const position = new Float32Array(count * 3);
	const uv = new Float32Array(count * 2);
	const color = new Float32Array(count * 4);
	const known = new Map();
	points.forEach(([x, y, z, u, v, hex, alpha], i) => {
		if (!known.has(hex)) known.set(hex, linear(hex).map((c) => c * brightness));
		position.set([x, y, z], i * 3);
		uv.set([u, v], i * 2);
		color.set([...known.get(hex), alpha], i * 4);
	});
	const index = [];
	for (let i = 0; i < count; i += 4) index.push(i, i + 1, i + 2, i, i + 2, i + 3);
	const geometry = new THREE.BufferGeometry();
	geometry.setAttribute("position", new THREE.BufferAttribute(position, 3));
	geometry.setAttribute("uv", new THREE.BufferAttribute(uv, 2));
	geometry.setAttribute("color", new THREE.BufferAttribute(color, 4));
	geometry.setIndex(index);
	return geometry;
}
