// Collects triangles of many parts into one mesh, so that a whole hole is drawn in a handful of calls.

import * as THREE from "three";

import { SHAPES } from "./shapes.js";

const LAYOUT = { position: 3, normal: 3, uv: 2, color: 4, surface: 4, glow: 1 };

class Growable {
	constructor(width) {
		this.width = width;
		this.data = new Float32Array(width * 4096);
		this.length = 0;
	}

	push(...values) {
		if (this.length + values.length > this.data.length) {
			const bigger = new Float32Array(this.data.length * 2);
			bigger.set(this.data);
			this.data = bigger;
		}
		this.data.set(values, this.length);
		this.length += values.length;
	}
}

export function linear(hex) {
	const value = parseInt(hex, 16);
	return [16, 8, 0].map((shift) => toLinear(((value >> shift) & 255) / 255));
}

export function toLinear(c) {
	return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
}

export class Batch {
	constructor() {
		this.fields = Object.fromEntries(Object.entries(LAYOUT).map(([name, width]) => [name, new Growable(width)]));
		this.vertices = 0;
	}

	vertex(position, normal, uv, color, surface, glow) {
		this.fields.position.push(...position);
		this.fields.normal.push(...normal);
		this.fields.uv.push(...uv);
		this.fields.color.push(...color);
		this.fields.surface.push(...surface);
		this.fields.glow.push(glow);
		this.vertices++;
	}

	// part: see lib/world.mjs; finish: { layer, studs, rough, metal, glow } of its material.
	part(part, finish) {
		const m = part.at;
		const color = [...linear(part.color), 1 - (part.transparency ?? 0)];
		const surface = [finish.layer, finish.rough, finish.metal, part.reflectance ?? 0];
		const place = (p) => [
			m[3] * p[0] + m[4] * p[1] + m[5] * p[2] + m[0],
			m[6] * p[0] + m[7] * p[1] + m[8] * p[2] + m[1],
			m[9] * p[0] + m[10] * p[1] + m[11] * p[2] + m[2],
		];
		const turn = (p) => [m[3] * p[0] + m[4] * p[1] + m[5] * p[2], m[6] * p[0] + m[7] * p[1] + m[8] * p[2], m[9] * p[0] + m[10] * p[1] + m[11] * p[2]];
		const tiles = (t) => [t[0] / finish.studs, t[1] / finish.studs];
		SHAPES[part.shape](part.size, (a, b, c, na, nb, nc, ta, tb, tc) => {
			this.vertex(place(a), turn(na), tiles(ta), color, surface, finish.glow);
			this.vertex(place(b), turn(nb), tiles(tb), color, surface, finish.glow);
			this.vertex(place(c), turn(nc), tiles(tc), color, surface, finish.glow);
		});
	}

	geometry() {
		const geometry = new THREE.BufferGeometry();
		for (const [name, field] of Object.entries(this.fields)) {
			geometry.setAttribute(name, new THREE.BufferAttribute(field.data.slice(0, field.length), field.width));
		}
		return geometry;
	}
}
