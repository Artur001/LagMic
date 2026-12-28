// Our own stand-ins for Roblox's built-in materials: seamless brightness, relief and roughness pictures, made from noise.
// They are drawn when first needed and kept in build/render-cache, so only the first picture with a new material is slow.
// A material is { studs per tile, metal 0..1, draw() -> { shade, height, rough } }: `shade` multiplies the part's colour,
// `height` is in studs, `rough` is 0..1.

import { createHash } from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { projectRoot } from "./content.mjs";
import { cells, clamp, fbm, image, mix, noise, random, SIZE, smooth } from "./noise.mjs";

const flat = (value) => image(() => value);

// Boards or bricks: rows of `perRow` pieces, every other row moved by half a piece. Returns distance to the nearest joint in studs
// and a random number per piece.
function courses(seed, studs, rows, perRow, wobble = 0) {
	const bend = noise(seed + 5, 4);
	const joint = new Float32Array(SIZE * SIZE);
	const id = new Float32Array(SIZE * SIZE);
	const along = new Float32Array(SIZE * SIZE);
	for (let y = 0, i = 0; y < SIZE; y++) {
		for (let x = 0; x < SIZE; x++, i++) {
			const v = (((y + 0.5) / SIZE) * rows + bend[i] * wobble + rows) % rows;
			const row = Math.floor(v);
			const offset = perRow === 1 ? random(row, 3, seed) : row % 2 ? 0.5 : 0;
			const u = (((x + 0.5) / SIZE) * perRow + offset + bend[(i + 9999) % bend.length] * wobble + perRow * 2) % perRow;
			const column = Math.floor(u);
			const dv = Math.min(v - row, row + 1 - v) * (studs / rows);
			const du = Math.min(u - column, column + 1 - u) * (studs / perRow);
			joint[i] = Math.min(du, dv);
			id[i] = random(column, row, seed);
			along[i] = u;
		}
	}
	return { joint, id, along };
}

const grain = (seed, stretch, fine) => fbm(seed, stretch, 4, 0.55, fine);

export const MATERIALS = {
	Plastic: { studs: 4, metal: 0, draw: () => ({ shade: flat(0.98), height: fbm(1, 64, 2).map((v) => v * 0.002), rough: flat(0.45) }) },
	Fabric: {
		studs: 4,
		metal: 0,
		draw() {
			const threads = 48;
			const soft = fbm(3, 4, 4);
			const weave = image((_, x, y) => {
				const [u, v] = [((x + 0.5) / SIZE) * threads, ((y + 0.5) / SIZE) * threads];
				const over = (Math.floor(u) + Math.floor(v)) % 2 === 0;
				const across = Math.sin(Math.PI * (u % 1));
				const along = Math.sin(Math.PI * (v % 1));
				return over ? across * (0.75 + 0.25 * along) : along * (0.75 + 0.25 * across);
			});
			return { shade: weave.map((w, i) => 0.72 + 0.22 * w + 0.04 * soft[i]), height: weave.map((w) => w * 0.03), rough: flat(0.92) };
		},
	},
	Grass: {
		studs: 6,
		metal: 0,
		draw() {
			const blades = noise(11, 110, 26);
			const cross = noise(12, 30, 100);
			const tufts = fbm(13, 5, 4);
			const h = image((i) => 0.5 + 0.3 * Math.max(blades[i], cross[i]) + 0.25 * tufts[i]);
			return { shade: h.map((v) => 0.55 + 0.45 * clamp(v)), height: h.map((v) => v * 0.12), rough: flat(0.95) };
		},
	},
	LeafyGrass: {
		studs: 7,
		metal: 0,
		draw() {
			const bend = noise(20, 8);
			const leaves = cells(21, 26, 26, { warp: bend, warpBy: 0.6 });
			const tufts = fbm(23, 5, 4);
			const h = image((i) => 0.55 + 0.45 * leaves.id[i] - 0.55 * leaves.f1[i] + 0.22 * tufts[i]);
			return { shade: h.map((v) => 0.5 + 0.5 * clamp(v)), height: h.map((v) => v * 0.22), rough: flat(0.9) };
		},
	},
	Wood: {
		studs: 6,
		metal: 0,
		draw() {
			const lines = grain(31, 3, 48);
			const rings = fbm(32, 2, 2, 0.5, 6);
			const h = image((i, x, y) => 0.5 + 0.5 * Math.sin(((y / SIZE) * 7 + rings[i] * 0.8) * 2 * Math.PI) * 0.5 + lines[i] * 0.35);
			return { shade: h.map((v) => 0.74 + 0.22 * clamp(v)), height: h.map((v) => v * 0.02), rough: h.map((v) => 0.72 - 0.12 * v) };
		},
	},
	WoodPlanks: {
		studs: 8,
		metal: 0,
		draw() {
			const boards = courses(41, 8, 5, 1);
			const lines = grain(42, 3, 60);
			const wear = fbm(43, 6, 4);
			const edge = image((i) => smooth(0.02, 0.12, boards.joint[i]));
			const tone = image((i) => 0.76 + 0.14 * boards.id[i] + 0.08 * lines[i] + 0.04 * wear[i]);
			return {
				shade: image((i) => tone[i] * mix(0.42, 1, edge[i])),
				height: image((i) => edge[i] * 0.09 + lines[i] * 0.012 + boards.id[i] * 0.02),
				rough: image((i) => 0.68 + 0.1 * lines[i]),
			};
		},
	},
	Slate: {
		studs: 8,
		metal: 0,
		draw() {
			const bend = noise(51, 5);
			const slabs = cells(52, 5, 9, { warp: bend, warpBy: 0.35 });
			const layers = fbm(53, 4, 5, 0.55, 12);
			const crack = image((i) => smooth(0.02, 0.14, slabs.f2[i] - slabs.f1[i]));
			return {
				shade: image((i) => (0.72 + 0.16 * slabs.id[i] + 0.12 * layers[i]) * mix(0.62, 1, crack[i])),
				height: image((i) => crack[i] * 0.08 + slabs.id[i] * 0.06 + layers[i] * 0.05),
				rough: flat(0.78),
			};
		},
	},
	Rock: {
		studs: 12,
		metal: 0,
		draw() {
			const bend = fbm(61, 4, 3);
			const facets = cells(62, 6, 6, { warp: bend, warpBy: 0.3 });
			const small = fbm(63, 8, 5);
			const h = image((i) => facets.dx[i] * (facets.id[i] - 0.5) * 1.2 + facets.dy[i] * 0.5 + facets.id[i] * 0.4);
			const crack = image((i) => smooth(0, 0.1, facets.f2[i] - facets.f1[i]));
			return {
				shade: image((i) => (0.8 + 0.12 * h[i] + 0.09 * small[i]) * mix(0.7, 1, crack[i])),
				height: image((i) => h[i] * 0.45 + small[i] * 0.1 + crack[i] * 0.06),
				rough: flat(0.85),
			};
		},
	},
	Cobblestone: {
		studs: 8,
		metal: 0,
		draw() {
			const bend = noise(71, 6);
			const stones = cells(72, 8, 8, { jitter: 0.6, warp: bend, warpBy: 0.18 });
			const small = fbm(73, 12, 4);
			const round = image((i) => smooth(0, 0.34, stones.f2[i] - stones.f1[i]));
			return {
				shade: image((i) => mix(0.42, 0.78 + 0.18 * stones.id[i] + 0.07 * small[i], round[i])),
				height: image((i) => round[i] * 0.22 + small[i] * 0.02),
				rough: image((i) => mix(0.95, 0.72, round[i])),
			};
		},
	},
	Brick: {
		studs: 6,
		metal: 0,
		draw() {
			const wall = courses(81, 6, 10, 4, 0.03);
			const small = fbm(82, 16, 4);
			const face = image((i) => smooth(0.03, 0.09, wall.joint[i]));
			return {
				shade: image((i) => mix(0.86, 0.72 + 0.2 * wall.id[i] + 0.07 * small[i], face[i])),
				height: image((i) => face[i] * 0.08 + small[i] * 0.012),
				rough: image((i) => mix(0.95, 0.82, face[i])),
			};
		},
	},
	Marble: {
		studs: 10,
		metal: 0,
		draw() {
			const bend = fbm(91, 3, 5);
			const veins = fbm(92, 4, 5);
			const line = image((i) => smooth(0.12, 0, Math.abs(veins[i] + bend[i] * 0.4)));
			return { shade: image((i) => 0.94 + 0.04 * bend[i] - 0.2 * line[i]), height: flat(0), rough: flat(0.18) };
		},
	},
	Granite: {
		studs: 6,
		metal: 0,
		draw() {
			const specks = cells(101, 70);
			const coarse = cells(102, 34);
			return {
				shade: image((i) => 0.62 + 0.24 * specks.id[i] + 0.16 * coarse.id[i]),
				height: image((i) => specks.id[i] * 0.004),
				rough: flat(0.5),
			};
		},
	},
	Concrete: {
		studs: 10,
		metal: 0,
		draw() {
			const cloud = fbm(111, 3, 6);
			const pits = cells(112, 60);
			const pit = image((i) => smooth(0.16, 0.06, pits.f1[i]) * (pits.id[i] > 0.6 ? 1 : 0));
			return {
				shade: image((i) => 0.86 + 0.06 * cloud[i] - 0.14 * pit[i]),
				height: image((i) => cloud[i] * 0.012 - pit[i] * 0.02),
				rough: flat(0.88),
			};
		},
	},
	Asphalt: {
		studs: 6,
		metal: 0,
		draw() {
			const stones = cells(121, 60);
			return {
				shade: image((i) => 0.62 + 0.36 * stones.id[i] * (1 - stones.f1[i])),
				height: image((i) => (1 - stones.f1[i]) * 0.03),
				rough: flat(0.92),
			};
		},
	},
	Pebble: {
		studs: 6,
		metal: 0,
		draw() {
			const stones = cells(131, 16, 16, { jitter: 0.8 });
			const round = image((i) => smooth(0, 0.4, stones.f2[i] - stones.f1[i]));
			return {
				shade: image((i) => mix(0.4, 0.7 + 0.28 * stones.id[i], round[i])),
				height: image((i) => round[i] * 0.12),
				rough: flat(0.7),
			};
		},
	},
	Sand: {
		studs: 8,
		metal: 0,
		draw() {
			const bend = fbm(141, 3, 3);
			const grains = noise(142, 180);
			const ripples = image((i, x, y) => 0.5 + 0.5 * Math.sin(((y / SIZE) * 14 + bend[i] * 1.1) * 2 * Math.PI));
			return {
				shade: image((i) => 0.88 + 0.06 * ripples[i] + 0.05 * grains[i]),
				height: image((i) => ripples[i] * 0.045 + bend[i] * 0.04 + grains[i] * 0.004),
				rough: flat(0.95),
			};
		},
	},
	Snow: {
		studs: 10,
		metal: 0,
		draw() {
			const drifts = fbm(151, 3, 4);
			const grains = noise(152, 200);
			return {
				shade: image((i) => 0.95 + 0.03 * drifts[i] + 0.02 * grains[i]),
				height: image((i) => drifts[i] * 0.12 + grains[i] * 0.004),
				rough: image((i) => 0.75 - 0.25 * Math.max(0, grains[i])),
			};
		},
	},
	Ice: {
		studs: 10,
		metal: 0,
		draw() {
			const bend = fbm(161, 4, 4);
			const plates = cells(162, 4, 4, { warp: bend, warpBy: 0.25 });
			const line = image((i) => smooth(0.05, 0, plates.f2[i] - plates.f1[i]));
			return {
				shade: image((i) => 0.9 + 0.05 * bend[i] + 0.1 * line[i]),
				height: image((i) => bend[i] * 0.01 - line[i] * 0.02),
				rough: image((i) => 0.16 + 0.3 * line[i]),
			};
		},
	},
	Glacier: {
		studs: 12,
		metal: 0,
		draw() {
			const bend = fbm(171, 3, 4);
			const facets = cells(172, 4, 7, { warp: bend, warpBy: 0.4 });
			return {
				shade: image((i) => 0.8 + 0.14 * facets.id[i] + 0.08 * bend[i]),
				height: image((i) => facets.id[i] * 0.2 + facets.dy[i] * 0.3 + bend[i] * 0.1),
				rough: flat(0.3),
			};
		},
	},
	Metal: {
		studs: 6,
		metal: 0.9,
		draw() {
			const lines = grain(181, 2, 90);
			const cloud = fbm(182, 4, 4);
			return {
				shade: image((i) => 0.86 + 0.05 * lines[i] + 0.04 * cloud[i]),
				height: image((i) => lines[i] * 0.001),
				rough: image((i) => clamp(0.36 + 0.08 * lines[i] + 0.06 * cloud[i])),
			};
		},
	},
	CorrodedMetal: {
		studs: 8,
		metal: 0.35,
		draw() {
			const rust = fbm(191, 4, 6);
			const fine = fbm(192, 24, 3);
			return {
				shade: image((i) => 0.66 + 0.26 * rust[i] + 0.1 * fine[i]),
				height: image((i) => rust[i] * 0.03 + fine[i] * 0.01),
				rough: image((i) => 0.8 + 0.12 * rust[i]),
			};
		},
	},
	DiamondPlate: {
		studs: 4,
		metal: 0.9,
		draw() {
			const lugs = 8;
			const h = image((_, x, y) => {
				const [u, v] = [((x + 0.5) / SIZE) * lugs, ((y + 0.5) / SIZE) * lugs];
				const turn = (Math.floor(u) + Math.floor(v)) % 2 === 0 ? 1 : -1;
				const [cu, cv] = [(u % 1) - 0.5, (v % 1) - 0.5];
				const [a, b] = [(cu + turn * cv) * 0.7071, (cu - turn * cv) * 0.7071];
				return smooth(1, 0.55, Math.hypot(a / 0.5, b / 0.16));
			});
			return { shade: h.map((v) => 0.78 + 0.16 * v), height: h.map((v) => v * 0.03), rough: h.map((v) => 0.42 - 0.14 * v) };
		},
	},
	Foil: {
		studs: 4,
		metal: 1,
		draw() {
			const bend = fbm(201, 4, 3);
			const folds = cells(202, 7, 7, { warp: bend, warpBy: 0.4 });
			return {
				shade: image((i) => 0.88 + 0.08 * folds.id[i]),
				height: image((i) => folds.f1[i] * 0.06 + folds.dx[i] * (folds.id[i] - 0.5) * 0.12),
				rough: flat(0.2),
			};
		},
	},
	Ground: {
		studs: 8,
		metal: 0,
		draw() {
			const clods = fbm(211, 6, 6);
			const stones = cells(212, 22);
			const stone = image((i) => (stones.id[i] > 0.78 ? smooth(0.42, 0.25, stones.f1[i]) : 0));
			return {
				shade: image((i) => 0.74 + 0.16 * clods[i] + 0.16 * stone[i]),
				height: image((i) => clods[i] * 0.1 + stone[i] * 0.08),
				rough: flat(0.94),
			};
		},
	},
	Mud: {
		studs: 8,
		metal: 0,
		draw() {
			const clods = fbm(221, 4, 5);
			return {
				shade: image((i) => 0.72 + 0.16 * clods[i]),
				height: image((i) => clods[i] * 0.16),
				rough: image((i) => clamp(0.55 + 0.3 * clods[i], 0.25, 0.95)),
			};
		},
	},
	CrackedLava: {
		studs: 12,
		metal: 0,
		draw() {
			const bend = fbm(231, 5, 4);
			const plates = cells(232, 6, 6, { warp: bend, warpBy: 0.3 });
			const small = fbm(233, 10, 4);
			const plate = image((i) => smooth(0.05, 0.22, plates.f2[i] - plates.f1[i]));
			return {
				shade: image((i) => mix(1, 0.1 + 0.05 * small[i], plate[i])),
				height: image((i) => plate[i] * 0.3 + small[i] * 0.05),
				rough: flat(0.9),
				glow: image((i) => (1 - plate[i]) ** 2),
			};
		},
	},
	Leather: {
		studs: 4,
		metal: 0,
		draw() {
			const wrinkles = cells(241, 30, 30, { warp: noise(243, 8), warpBy: 0.4 });
			const cloud = fbm(242, 4, 4);
			const crease = image((i) => smooth(0, 0.22, wrinkles.f2[i] - wrinkles.f1[i]));
			return {
				shade: image((i) => 0.84 + 0.05 * cloud[i] + 0.08 * (crease[i] - 1)),
				height: image((i) => crease[i] * 0.014),
				rough: image((i) => 0.6 - 0.12 * crease[i]),
			};
		},
	},
	Cardboard: {
		studs: 6,
		metal: 0,
		draw() {
			const waves = image((_, x) => 0.5 + 0.5 * Math.sin((x / SIZE) * 40 * 2 * Math.PI));
			const fibres = fbm(251, 10, 4);
			return {
				shade: image((i) => 0.88 + 0.03 * waves[i] + 0.05 * fibres[i]),
				height: waves.map((w) => w * 0.008),
				rough: flat(0.92),
			};
		},
	},
	Carpet: {
		studs: 4,
		metal: 0,
		draw() {
			const loops = cells(261, 44);
			const cloud = fbm(262, 4, 3);
			return {
				shade: image((i) => 0.62 + 0.36 * (1 - loops.f1[i]) + 0.05 * cloud[i]),
				height: image((i) => (1 - loops.f1[i]) * 0.07),
				rough: flat(0.97),
			};
		},
	},
	RoofShingles: {
		studs: 6,
		metal: 0,
		draw() {
			const roof = courses(271, 6, 6, 4);
			const small = fbm(272, 20, 3);
			const rise = image((_, x, y) => ((y / SIZE) * 6) % 1);
			return {
				shade: image((i) => (0.7 + 0.2 * roof.id[i] + 0.06 * small[i]) * mix(0.6, 1, smooth(0.01, 0.07, roof.joint[i]))),
				height: image((i) => rise[i] * 0.12 + small[i] * 0.01),
				rough: flat(0.9),
			};
		},
	},
	ClayRoofTiles: {
		studs: 6,
		metal: 0,
		draw() {
			const round = image((_, x) => Math.abs(Math.sin((x / SIZE) * 5 * Math.PI)));
			const rise = image((_, x, y) => ((y / SIZE) * 5) % 1);
			const small = fbm(281, 12, 3);
			return {
				shade: image((i) => (0.72 + 0.18 * round[i] + 0.05 * small[i]) * mix(0.65, 1, smooth(0, 0.08, rise[i]))),
				height: image((i) => round[i] * 0.3 + rise[i] * 0.12),
				rough: flat(0.75),
			};
		},
	},
	CeramicTiles: {
		studs: 6,
		metal: 0,
		draw() {
			const joint = image((_, x, y) => {
				const [u, v] = [((x + 0.5) / SIZE) * 6, ((y + 0.5) / SIZE) * 6];
				return Math.min(u % 1, 1 - (u % 1), v % 1, 1 - (v % 1));
			});
			const face = joint.map((j) => smooth(0.02, 0.06, j));
			return { shade: face.map((f) => mix(0.72, 0.95, f)), height: face.map((f) => f * 0.03), rough: face.map((f) => mix(0.85, 0.16, f)) };
		},
	},
	Plaster: {
		studs: 8,
		metal: 0,
		draw() {
			const strokes = fbm(291, 5, 5, 0.5, 9);
			return { shade: strokes.map((s) => 0.93 + 0.03 * s), height: strokes.map((s) => s * 0.03), rough: flat(0.93) };
		},
	},
	Rubber: {
		studs: 4,
		metal: 0,
		draw() {
			const dots = fbm(301, 40, 2);
			return { shade: dots.map((d) => 0.9 + 0.03 * d), height: dots.map((d) => d * 0.006), rough: flat(0.85) };
		},
	},
	Sandstone: {
		studs: 10,
		metal: 0,
		draw() {
			const bend = fbm(311, 3, 4);
			const layers = image((i, x, y) => 0.5 + 0.5 * Math.sin(((y / SIZE) * 9 + bend[i] * 0.7) * 2 * Math.PI));
			const small = fbm(312, 14, 4);
			return {
				shade: image((i) => 0.82 + 0.1 * layers[i] + 0.06 * small[i]),
				height: image((i) => layers[i] * 0.08 + small[i] * 0.03 + bend[i] * 0.08),
				rough: flat(0.92),
			};
		},
	},
	Limestone: {
		studs: 10,
		metal: 0,
		draw() {
			const cloud = fbm(321, 5, 6);
			return { shade: cloud.map((c) => 0.88 + 0.08 * c), height: cloud.map((c) => c * 0.1), rough: flat(0.9) };
		},
	},
	Basalt: {
		studs: 10,
		metal: 0,
		draw() {
			const facets = cells(331, 7, 7, { warp: noise(333, 6), warpBy: 0.2 });
			const small = fbm(332, 10, 5);
			const crack = image((i) => smooth(0, 0.16, facets.f2[i] - facets.f1[i]));
			return {
				shade: image((i) => (0.78 + 0.14 * facets.id[i] + 0.1 * small[i]) * mix(0.6, 1, crack[i])),
				height: image((i) => crack[i] * 0.2 + facets.id[i] * 0.15 + small[i] * 0.05),
				rough: flat(0.8),
			};
		},
	},
	Pavement: {
		studs: 8,
		metal: 0,
		draw() {
			const slabs = courses(341, 8, 2, 2);
			const small = fbm(342, 12, 5);
			const face = image((i) => smooth(0.03, 0.1, slabs.joint[i]));
			return {
				shade: image((i) => mix(0.6, 0.86 + 0.06 * small[i] + 0.05 * slabs.id[i], face[i])),
				height: image((i) => face[i] * 0.06 + small[i] * 0.01),
				rough: flat(0.9),
			};
		},
	},
	Salt: {
		studs: 10,
		metal: 0,
		draw() {
			const plates = cells(351, 7, 7, { warp: noise(352, 8), warpBy: 0.2 });
			const small = fbm(353, 20, 4);
			const ridge = image((i) => smooth(0.12, 0, plates.f2[i] - plates.f1[i]));
			return {
				shade: image((i) => 0.9 + 0.05 * small[i] + 0.05 * ridge[i]),
				height: image((i) => ridge[i] * 0.08 + small[i] * 0.02),
				rough: flat(0.85),
			};
		},
	},
};

// Materials that are one flat colour. Everything unknown looks like SmoothPlastic.
export const PLAIN = {
	SmoothPlastic: { rough: 0.32, metal: 0 },
	Neon: { rough: 1, metal: 0, glow: 1 },
	Glass: { rough: 0.05, metal: 0 },
	ForceField: { rough: 0.3, metal: 0 },
};

const version = createHash("sha1")
	.update(fs.readFileSync(fileURLToPath(import.meta.url)))
	.update(fs.readFileSync(new URL("./noise.mjs", import.meta.url)))
	.digest("hex")
	.slice(0, 10);

export function materialFolder() {
	return path.join(projectRoot, "build/render-cache/materials", version);
}

// Makes sure the pictures of these materials exist: raw RGBA files of SIZE x SIZE pixels. Several programs may do this at once: files appear in one step.
export function prepareMaterials(names) {
	const folder = materialFolder();
	fs.mkdirSync(folder, { recursive: true });
	for (const name of new Set(names)) {
		const material = MATERIALS[name];
		if (!material || fs.existsSync(path.join(folder, `${name}_relief.rgba`))) continue;
		const { shade, height, rough, glow } = material.draw();
		save(path.join(folder, `${name}_shade.rgba`), picture(shade, shade, glow ?? shade));
		save(path.join(folder, `${name}_relief.rgba`), relief(height, rough, material.studs));
	}
}

// Red and green are the slopes (OpenGL normal map), blue the roughness.
function relief(height, rough, studs) {
	const step = (2 * studs) / SIZE;
	const pixels = Buffer.alloc(SIZE * SIZE * 4, 255);
	for (let y = 0, i = 0; y < SIZE; y++) {
		const up = ((y + SIZE - 1) % SIZE) * SIZE;
		const down = ((y + 1) % SIZE) * SIZE;
		for (let x = 0; x < SIZE; x++, i++) {
			const nx = (height[y * SIZE + ((x + SIZE - 1) % SIZE)] - height[y * SIZE + ((x + 1) % SIZE)]) / step;
			const ny = (height[down + x] - height[up + x]) / step;
			const length = Math.hypot(nx, ny, 1);
			pixels[i * 4] = Math.round((nx / length) * 127.5 + 127.5);
			pixels[i * 4 + 1] = Math.round((ny / length) * 127.5 + 127.5);
			pixels[i * 4 + 2] = Math.round(clamp(rough[i]) * 255);
		}
	}
	return pixels;
}

function picture(r, g, b) {
	const pixels = Buffer.alloc(SIZE * SIZE * 4, 255);
	for (let i = 0; i < SIZE * SIZE; i++) {
		pixels[i * 4] = Math.round(clamp(r[i]) * 255);
		pixels[i * 4 + 1] = Math.round(clamp(g[i]) * 255);
		pixels[i * 4 + 2] = Math.round(clamp(b[i]) * 255);
	}
	return pixels;
}

function save(file, pixels) {
	const temporary = `${file}.${process.pid}`;
	fs.writeFileSync(temporary, pixels);
	fs.renameSync(temporary, file);
}
