// The land as Roblox would show it: the height map becomes voxels of 4 studs, and a smooth surface is stretched over them
// (surface nets: one vertex per cell between voxel centres, at the average of the places where the cell's edges cross
// half occupancy).

export const CELL = 4;
export const NONE = -9999; // a column without land
const clamp01 = (v) => Math.min(1, Math.max(0, v));

// A block of voxels: { wx, wy, wz, occupancy, material, x0, y0, z0 }, x runs fastest, then y; the origin is the middle of the
// first voxel, material counts from 1. The outermost voxels are empty, which closes the surface. lib/voxels.mjs makes the
// same from a dump of the running game.
export function voxelize(terrain) {
	const { nx, nz, top, under } = terrain;
	const land = top.filter((t) => t !== NONE);
	if (!land.length) return null;
	const highest = Math.max(...land) / 10;
	const lowest = Math.min(...land, ...(under ?? []).filter((t) => t !== NONE)) / 10 - (under ? 0 : 8);
	const j0 = Math.floor(lowest / CELL) - 1;
	const ny = Math.ceil(highest / CELL) + 1 - j0;
	const [wx, wy, wz] = [nx + 2, ny + 1, nz + 2];
	const occupancy = new Float32Array(wx * wy * wz);
	const material = new Uint8Array(wx * wy * wz);
	for (let k = 0; k < nz; k++) {
		for (let i = 0; i < nx; i++) {
			const column = k * nx + i;
			if (top[column] === NONE) continue;
			const h = top[column] / 10;
			const u = under && under[column] !== NONE ? under[column] / 10 : lowest;
			for (let j = 1; j < wy; j++) {
				const floor = (j0 + j) * CELL;
				const voxel = ((k + 1) * wy + j) * wx + i + 1;
				occupancy[voxel] = clamp01((h - floor) / CELL) - clamp01((u - floor) / CELL);
				material[voxel] = terrain.mat[column];
			}
		}
	}
	return { wx, wy, wz, occupancy, material, x0: terrain.x0 - CELL, y0: j0 * CELL + CELL / 2, z0: terrain.z0 - CELL };
}

// The land as { vertices: [{ position, normal, layer }], triangles: [[a, b, c]] }, layer is the material number.
export function surface(voxels) {
	const { wx, wy, wz, occupancy, material, x0, y0, z0 } = voxels;
	const at = (i, j, k) => occupancy[(k * wy + j) * wx + i];
	const vertexOf = new Int32Array(wx * wy * wz).fill(-1);
	const vertices = [];
	const corners = [[0, 0, 0], [1, 0, 0], [0, 1, 0], [1, 1, 0], [0, 0, 1], [1, 0, 1], [0, 1, 1], [1, 1, 1]];
	const edges = [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]];
	for (let k = 0; k + 1 < wz; k++) {
		for (let j = 0; j + 1 < wy; j++) {
			for (let i = 0; i + 1 < wx; i++) {
				const values = corners.map(([a, b, c]) => at(i + a, j + b, k + c));
				let [count, x, y, z] = [0, 0, 0, 0];
				for (const [a, b] of edges) {
					if (values[a] > 0.5 === values[b] > 0.5) continue;
					const t = (0.5 - values[a]) / (values[b] - values[a]);
					const [p, q] = [corners[a], corners[b]];
					x += p[0] + (q[0] - p[0]) * t;
					y += p[1] + (q[1] - p[1]) * t;
					z += p[2] + (q[2] - p[2]) * t;
					count++;
				}
				if (!count) continue;
				// The material comes from the fullest voxel of the cell; the higher one on a tie.
				let [best, layer] = [-1, 1];
				corners.forEach(([a, b, c], n) => {
					const weight = values[n] + b * 0.01;
					const m = material[((k + c) * wy + j + b) * wx + i + a];
					if (values[n] > 0.02 && m > 0 && weight > best) [best, layer] = [weight, m];
				});
				vertexOf[(k * wy + j) * wx + i] = vertices.length;
				vertices.push({
					position: [x0 + (i + x / count) * CELL, y0 + (j + y / count) * CELL, z0 + (k + z / count) * CELL],
					normal: [0, 0, 0],
					layer,
				});
			}
		}
	}

	const triangles = [];
	const quad = (a, b, c, d, flip) => {
		if (a < 0 || b < 0 || c < 0 || d < 0) return;
		if (flip) [b, d] = [d, b];
		// The shorter diagonal gives the smoother surface.
		const length = (p, q) => Math.hypot(...vertices[p].position.map((v, n) => v - vertices[q].position[n]));
		if (length(a, c) <= length(b, d)) triangles.push([a, b, c], [a, c, d]);
		else triangles.push([a, b, d], [b, c, d]);
	};
	const cell = (i, j, k) => vertexOf[(k * wy + j) * wx + i];
	for (let k = 1; k + 1 < wz; k++) {
		for (let j = 1; j + 1 < wy; j++) {
			for (let i = 1; i + 1 < wx; i++) {
				const here = at(i, j, k) > 0.5;
				if (here !== at(i + 1, j, k) > 0.5) quad(cell(i, j - 1, k - 1), cell(i, j, k - 1), cell(i, j, k), cell(i, j - 1, k), !here);
				if (here !== at(i, j + 1, k) > 0.5) quad(cell(i - 1, j, k - 1), cell(i - 1, j, k), cell(i, j, k), cell(i, j, k - 1), !here);
				if (here !== at(i, j, k + 1) > 0.5) quad(cell(i - 1, j - 1, k), cell(i, j - 1, k), cell(i, j, k), cell(i - 1, j, k), !here);
			}
		}
	}

	for (const [a, b, c] of triangles) {
		const [p, q, r] = [a, b, c].map((n) => vertices[n].position);
		const u = q.map((v, n) => v - p[n]);
		const w = r.map((v, n) => v - p[n]);
		const normal = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]];
		for (const n of [a, b, c]) normal.forEach((v, m) => (vertices[n].normal[m] += v));
	}
	for (const vertex of vertices) {
		const length = Math.hypot(...vertex.normal) || 1;
		vertex.normal = vertex.normal.map((v) => v / length);
	}
	return { vertices, triangles };
}
