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

	// Makes room for so many more numbers and returns where they start.
	reserve(count) {
		if (this.length + count > this.data.length) {
			const bigger = new Float32Array(Math.max(this.data.length * 2, this.length + count));
			bigger.set(this.data);
			this.data = bigger;
		}
		return this.length;
	}

	push(...values) {
		this.reserve(values.length);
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

	// A mesh of an art file. m: its place, flip: the place mirrors it, color: vertex colours or null, tint: linear colour.
	mesh({ position, normal, uv, index }, m, flip, color, tint, alpha, surface, glow) {
		const count = index ? index.length : position.count;
		const at = {};
		for (const [name, field] of Object.entries(this.fields)) {
			at[name] = field.reserve(count * field.width);
			field.length += count * field.width;
		}
		const { position: P, normal: N, uv: T, color: C, surface: S, glow: G } = Object.fromEntries(Object.entries(this.fields).map(([name, f]) => [name, f.data]));
		const width = color?.width ?? 0;
		for (let k = 0; k < count; k++) {
			const corner = flip && k % 3 ? k - (k % 3) + 3 - (k % 3) : k;
			const i = index ? index[corner] : corner;
			const [x, y, z] = [position.data[i * 3], position.data[i * 3 + 1], position.data[i * 3 + 2]];
			const [nx, ny, nz] = normal ? [normal.data[i * 3], normal.data[i * 3 + 1], normal.data[i * 3 + 2]] : [0, 1, 0];
			const [a, b, c] = [m[3] * nx + m[4] * ny + m[5] * nz, m[6] * nx + m[7] * ny + m[8] * nz, m[9] * nx + m[10] * ny + m[11] * nz];
			const length = Math.sqrt(a * a + b * b + c * c) || 1;
			const [p, t, q] = [at.position + k * 3, at.uv + k * 2, at.color + k * 4];
			P[p] = m[3] * x + m[4] * y + m[5] * z + m[0];
			P[p + 1] = m[6] * x + m[7] * y + m[8] * z + m[1];
			P[p + 2] = m[9] * x + m[10] * y + m[11] * z + m[2];
			N[p] = a / length;
			N[p + 1] = b / length;
			N[p + 2] = c / length;
			T[t] = uv ? uv.data[i * 2] : 0;
			T[t + 1] = uv ? uv.data[i * 2 + 1] : 0;
			for (let j = 0; j < 3; j++) C[q + j] = color ? color.data[i * width + j] * tint[j] : tint[j];
			C[q + 3] = width === 4 ? color.data[i * width + 3] * alpha : alpha;
			S.set(surface, at.surface + k * 4);
			G[at.glow + k] = glow;
		}
		this.vertices += count;
	}

	geometry() {
		const geometry = new THREE.BufferGeometry();
		for (const [name, field] of Object.entries(this.fields)) {
			geometry.setAttribute(name, new THREE.BufferAttribute(field.data.slice(0, field.length), field.width));
		}
		return geometry;
	}
}
