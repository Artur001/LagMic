// Seamless noise pictures for the material textures. Every function returns a Float32Array of SIZE x SIZE values.

export const SIZE = 512;

function hash(x, y, seed) {
	let h = Math.imul(x, 374761393) ^ Math.imul(y, 668265263) ^ Math.imul(seed, 2147483647 ^ 0x9e3779b1);
	h = Math.imul(h ^ (h >>> 13), 1274126177);
	return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}

export function image(fn) {
	const out = new Float32Array(SIZE * SIZE);
	for (let y = 0, i = 0; y < SIZE; y++) for (let x = 0; x < SIZE; x++, i++) out[i] = fn(i, x, y);
	return out;
}

// Gradient noise with fx by fy waves per tile, about -1..1.
export function noise(seed, fx, fy = fx) {
	const gx = new Float32Array(fx * fy);
	const gy = new Float32Array(fx * fy);
	for (let j = 0; j < fy; j++) {
		for (let i = 0; i < fx; i++) {
			const angle = hash(i, j, seed) * 2 * Math.PI;
			gx[j * fx + i] = Math.cos(angle);
			gy[j * fx + i] = Math.sin(angle);
		}
	}
	const fade = (t) => t * t * t * (t * (t * 6 - 15) + 10);
	return image((_, px, py) => {
		const x = ((px + 0.5) / SIZE) * fx;
		const y = ((py + 0.5) / SIZE) * fy;
		const x0 = Math.floor(x);
		const y0 = Math.floor(y);
		const [dx, dy] = [x - x0, y - y0];
		const [xa, xb, ya, yb] = [x0 % fx, (x0 + 1) % fx, (y0 % fy) * fx, ((y0 + 1) % fy) * fx];
		const a = gx[ya + xa] * dx + gy[ya + xa] * dy;
		const b = gx[ya + xb] * (dx - 1) + gy[ya + xb] * dy;
		const c = gx[yb + xa] * dx + gy[yb + xa] * (dy - 1);
		const d = gx[yb + xb] * (dx - 1) + gy[yb + xb] * (dy - 1);
		const [u, v] = [fade(dx), fade(dy)];
		return 1.5 * (a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v);
	});
}

export function fbm(seed, fx, octaves = 5, gain = 0.5, fy = fx) {
	const out = new Float32Array(SIZE * SIZE);
	let weight = 1;
	let total = 0;
	for (let o = 0; o < octaves; o++) {
		const layer = noise(seed + o * 101, fx << o, fy << o);
		for (let i = 0; i < out.length; i++) out[i] += layer[i] * weight;
		total += weight;
		weight *= gain;
	}
	for (let i = 0; i < out.length; i++) out[i] /= total * 0.6;
	return out;
}

// Scattered points, nx by ny per tile: distance to the nearest (f1) and second nearest point (f2) in cell sizes,
// a random number per cell (id) and the direction to the nearest point (dx, dy). `shift` moves every other row, as in brickwork.
export function cells(seed, nx, ny = nx, { jitter = 1, warp = null, warpBy = 0 } = {}) {
	const make = () => new Float32Array(SIZE * SIZE);
	const out = { f1: make(), f2: make(), id: make(), dx: make(), dy: make() };
	const px = new Float32Array(nx * ny);
	const py = new Float32Array(nx * ny);
	for (let j = 0; j < ny; j++) {
		for (let i = 0; i < nx; i++) {
			px[j * nx + i] = 0.5 + (hash(i, j, seed) - 0.5) * jitter;
			py[j * nx + i] = 0.5 + (hash(i, j, seed + 7) - 0.5) * jitter;
		}
	}
	for (let y = 0, k = 0; y < SIZE; y++) {
		for (let x = 0; x < SIZE; x++, k++) {
			const u = ((x + 0.5) / SIZE) * nx + (warp ? warp[k] * warpBy : 0);
			const v = ((y + 0.5) / SIZE) * ny + (warp ? warp[(k + SIZE * 131 + 57) % warp.length] * warpBy : 0);
			const [i0, j0] = [Math.floor(u), Math.floor(v)];
			let [best, second, bi, bj, bx, by] = [9, 9, 0, 0, 0, 0];
			for (let j = j0 - 1; j <= j0 + 1; j++) {
				for (let i = i0 - 1; i <= i0 + 1; i++) {
					const [wi, wj] = [((i % nx) + nx) % nx, ((j % ny) + ny) % ny];
					const dx = i + px[wj * nx + wi] - u;
					const dy = j + py[wj * nx + wi] - v;
					const d = dx * dx + dy * dy;
					if (d < best) {
						second = best;
						[best, bi, bj, bx, by] = [d, wi, wj, dx, dy];
					} else if (d < second) second = d;
				}
			}
			out.f1[k] = Math.sqrt(best);
			out.f2[k] = Math.sqrt(second);
			out.id[k] = hash(bi, bj, seed + 31);
			out.dx[k] = bx;
			out.dy[k] = by;
		}
	}
	return out;
}

export const random = (x, y, seed) => hash(x, y, seed);
export const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
export const mix = (a, b, t) => a + (b - a) * t;
export function smooth(a, b, x) {
	const t = clamp((x - a) / (b - a));
	return t * t * (3 - 2 * t);
}
