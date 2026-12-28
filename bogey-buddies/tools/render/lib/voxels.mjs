// Works out from a dump of the running game what its terrain looks like: the calls scripts made (WriteVoxelChannels, FillBlock
// ...) become blocks of voxels, as web/terrain.js wants them, and flat pieces of water. The rules follow
// sim/lib/engine/core/terrain.luau.

const CELL = 4;
const WATER = 1;
const FIRST_LAND = 2;
const EPSILON = 1e-4;
const clamp = (v, low, high) => Math.min(high, Math.max(low, v));

const bytes = (text) => (text ? Buffer.from(text, "base64") : null);

function understand(call) {
	if (call.op === "voxels") {
		const high = call.corner.map((v, a) => v + call.count[a] * CELL);
		return { ...call, low: call.corner, high, slots: bytes(call.material), solid: bytes(call.solid), liquid: bytes(call.liquid) };
	}
	if (call.op === "replace") return call;
	const m = call.cframe;
	const half = [0, 1, 2].map((r) => (Math.abs(m[3 + r * 3]) * call.size[0] + Math.abs(m[4 + r * 3]) * call.size[1] + Math.abs(m[5 + r * 3]) * call.size[2]) / 2);
	const upright = [3, 6, 9].some((c) => Math.abs(m[c]) > 1 - 1e-6) && [4, 7, 10].some((c) => Math.abs(m[c]) > 1 - 1e-6);
	return { ...call, slot: call.material, low: half.map((h, a) => m[a] - h), high: half.map((h, a) => m[a] + h), fillsBox: call.op === "block" && upright };
}

// The share of a voxel (its lowest corner is given) that a shape covers.
function coverage(call, corner) {
	if (call.fillsBox) {
		return corner.reduce((share, v, a) => share * clamp((Math.min(v + CELL, call.high[a]) - Math.max(v, call.low[a])) / CELL, 0, 1), 1);
	}
	const m = call.cframe;
	const d = corner.map((v, a) => v + CELL / 2 - m[a]);
	const [x, y, z] = [0, 1, 2].map((c) => m[3 + c] * d[0] + m[6 + c] * d[1] + m[9 + c] * d[2]);
	const [hx, hy, hz] = call.size.map((s) => s / 2);
	let distance;
	if (call.op === "ball") distance = Math.hypot(x, y, z) - hx;
	else if (call.op === "cylinder") distance = Math.max(Math.hypot(x, z) - hx, Math.abs(y) - hy);
	else distance = Math.max(Math.abs(x) - hx, Math.abs(y) - hy, Math.abs(z) - hz);
	if (call.op === "wedge") distance = Math.max(distance, (y * hz - z * hy) / Math.hypot(hy, hz));
	return clamp(0.5 - distance / CELL, 0, 1);
}

function change(block, index, call, x, y, z) {
	const { slots, solid, liquid } = block;
	if (call.op === "replace") {
		if (slots[index] === call.from) slots[index] = call.to;
		return;
	}
	if (call.op === "voxels") {
		const from = x - call.low[0] / CELL + call.count[0] * (y - call.low[1] / CELL + call.count[1] * (z - call.low[2] / CELL));
		if (call.slots) slots[index] = call.slots[from];
		if (call.solid) solid[index] = call.solid[from];
		if (call.liquid) liquid[index] = call.liquid[from];
		if (solid[index] === 255 && slots[index]) liquid[index] = 0;
		return;
	}
	const covered = Math.round(coverage(call, [x * CELL, y * CELL, z * CELL]) * 255);
	if (!covered) return;
	if (call.slot >= FIRST_LAND) {
		if (covered >= solid[index]) slots[index] = call.slot;
		solid[index] = Math.max(solid[index], covered);
		if (covered === 255) liquid[index] = 0;
		return;
	}
	solid[index] = Math.min(solid[index], 255 - covered);
	if (!solid[index]) slots[index] = 0;
	liquid[index] = call.slot === WATER ? Math.max(liquid[index], covered) : Math.min(liquid[index], 255 - covered);
}

// Boxes that touch each other belong to one block; holes far apart get blocks of their own.
function clusters(calls) {
	const groups = [];
	for (const call of calls) {
		if (call.op === "replace") continue;
		let group = { low: call.low.map((v) => Math.floor(v / CELL + EPSILON)), high: call.high.map((v) => Math.ceil(v / CELL - EPSILON)) };
		for (let i = groups.length - 1; i >= 0; i--) {
			const other = groups[i];
			if (other.low.every((v, a) => v <= group.high[a] && other.high[a] >= group.low[a])) {
				group = { low: group.low.map((v, a) => Math.min(v, other.low[a])), high: group.high.map((v, a) => Math.max(v, other.high[a])) };
				groups.splice(i, 1);
				i = groups.length;
			}
		}
		groups.push(group);
	}
	return groups;
}

function fill(group, calls) {
	const count = group.high.map((v, a) => v - group.low[a]);
	const total = count[0] * count[1] * count[2];
	const block = { low: group.low, count, slots: new Uint8Array(total), solid: new Uint8Array(total), liquid: new Uint8Array(total) };
	for (const call of calls) {
		const low = call.low.map((v, a) => Math.max(Math.floor(v / CELL + EPSILON), group.low[a]));
		const high = call.high.map((v, a) => Math.min(Math.ceil(v / CELL - EPSILON), group.high[a]));
		for (let z = low[2]; z < high[2]; z++) {
			for (let y = low[1]; y < high[1]; y++) {
				const row = count[0] * (y - group.low[1] + count[1] * (z - group.low[2])) - group.low[0];
				for (let x = low[0]; x < high[0]; x++) change(block, row + x, call, x, y, z);
			}
		}
	}
	return block;
}

// Only the box that holds land, with an empty voxel around it.
function landOf({ low, count, slots, solid }, numberOf) {
	const [nx, ny, nz] = count;
	const first = [Infinity, Infinity, Infinity];
	const last = [-1, -1, -1];
	for (let index = 0; index < solid.length; index++) {
		if (!solid[index] || slots[index] < FIRST_LAND) continue;
		const at = [index % nx, Math.floor(index / nx) % ny, Math.floor(index / (nx * ny))];
		at.forEach((v, a) => {
			first[a] = Math.min(first[a], v);
			last[a] = Math.max(last[a], v);
		});
	}
	if (last[0] < 0) return null;
	const [wx, wy, wz] = last.map((v, a) => v - first[a] + 3);
	const occupancy = new Array(wx * wy * wz).fill(0);
	const material = new Array(wx * wy * wz).fill(0);
	for (let z = first[2]; z <= last[2]; z++) {
		for (let y = first[1]; y <= last[1]; y++) {
			for (let x = first[0]; x <= last[0]; x++) {
				const from = x + nx * (y + ny * z);
				if (!solid[from] || slots[from] < FIRST_LAND) continue;
				const to = x - first[0] + 1 + wx * (y - first[1] + 1 + wy * (z - first[2] + 1));
				occupancy[to] = Math.round((solid[from] / 255) * 1000) / 1000;
				material[to] = numberOf(slots[from]);
			}
		}
	}
	const [x0, y0, z0] = first.map((v, a) => (low[a] + v - 0.5) * CELL);
	return { wx, wy, wz, occupancy, material, x0, y0, z0 };
}

// The surface of the water in every column, neighbours of the same height joined along X.
function waterOf({ low, count, slots, solid, liquid }) {
	const [nx, ny, nz] = count;
	const quads = [];
	for (let z = 0; z < nz; z++) {
		let run = null;
		for (let x = 0; x < nx; x++) {
			let level = null;
			for (let y = ny - 1; y >= 0 && level === null; y--) {
				const index = x + nx * (y + ny * z);
				if (liquid[index] > 1) level = Math.round((low[1] + y + liquid[index] / 255) * CELL * 20) / 20;
				else if (solid[index] === 255 && slots[index]) break;
			}
			if (level === null) {
				run = null;
				continue;
			}
			const [x0, z0] = [(low[0] + x) * CELL, (low[2] + z) * CELL];
			if (run && run[4] === level) run[2] = x0 + CELL;
			else quads.push((run = [x0, z0, x0 + CELL, z0 + CELL, level]));
		}
	}
	return quads;
}

// terrain: what a dump has under "terrain". Returns { blocks, quads, mats, colors }.
export function terrainFromCalls(terrain) {
	const calls = (terrain?.calls ?? []).map(understand);
	const mats = [];
	const colors = {};
	const numberOf = (slot) => {
		const { material = "Grass", color } = terrain.materials[slot] ?? {};
		if (!mats.includes(material)) {
			mats.push(material);
			if (color) colors[material] = color.map((v) => Math.round(v * 255).toString(16).padStart(2, "0")).join("").toUpperCase();
		}
		return mats.indexOf(material) + 1;
	};
	const blocks = [];
	const quads = [];
	for (const group of clusters(calls)) {
		const block = fill(group, calls);
		const land = landOf(block, numberOf);
		if (land) blocks.push(land);
		quads.push(...waterOf(block));
	}
	return { blocks, quads, mats, colors };
}
