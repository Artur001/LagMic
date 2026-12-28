// Turns holes and props into a flat list of things to draw. The browser side knows nothing about holes: it gets parts,
// meshes, land, lights and glows in world space. A dump of the simulated engine is turned into the same list (scene.mjs).

import * as M from "./matrix.mjs";
import { poseAt } from "./motion.mjs";

const WHITE = "FFFFFF";

export function emptyWorld() {
	return { parts: [], meshes: [], lights: [], glows: [], terrain: null, course: null, missing: [] };
}

const channels = (color) => [0, 2, 4].map((i) => parseInt(color.slice(i, i + 2), 16));
const brightness = (color) => channels(color).reduce((sum, value, i) => sum + value * [0.3, 0.6, 0.1][i], 0) / 255;

// A tint takes the place of the piece's usual colour, as in the game (PieceBuilder.luau). Lighter and darker parts stay so.
function repainted(color, usual, tint) {
	if (!tint) return color;
	const shade = Math.min(brightness(color) / Math.max(brightness(usual), 0.05), 1.3);
	const hex = (value) => Math.min(Math.round(value * shade), 255).toString(16).padStart(2, "0");
	return channels(tint).map(hex).join("").toUpperCase();
}

// Where things that may ride on movers are: `mover` counts in the hole's physics movers, `decor` in the file's own list.
class Riders {
	constructor(physics, decor, time) {
		this.physics = (physics ?? []).map((m) => poseAt(m, time));
		this.decor = (decor ?? []).map((m) => poseAt(m, time));
	}

	matrix(record) {
		const mover = record.mover ? this.physics[record.mover - 1] : null;
		const decor = record.decor ? this.decor[record.decor - 1] : null;
		return M.chain(M.IDENTITY, mover, decor);
	}
}

export class WorldBuilder {
	// version: "mesh" uses the art files where a mesh exists, "parts" never does.
	constructor(content, { version = "mesh", time = 0, detail = true } = {}) {
		this.content = content;
		this.version = version;
		this.time = time;
		this.detail = detail;
		this.world = emptyWorld();
	}

	part(shape, at, size, color, material = "SmoothPlastic", transparency = 0, reflectance = 0) {
		this.world.parts.push({ shape, at, size, color, material, transparency, reflectance });
	}

	hasMesh(piece) {
		if (this.version !== "mesh" || !piece.mesh) return false;
		const file = this.content.artFile(piece.mesh);
		if (!file) this.world.missing.push(piece.mesh);
		return Boolean(file);
	}

	piece(piece, paints, base, scale, tint) {
		const at = piece.at ? M.chain(base, M.fromFrame(piece.at)) : base;
		const recolor = piece.tint ? tint : null;
		if (this.hasMesh(piece)) {
			this.world.meshes.push({
				mesh: piece.mesh,
				file: this.content.artFile(piece.mesh),
				at,
				look: piece.look,
				color: recolor ?? piece.color ?? WHITE,
			});
			return;
		}
		for (const [shape, x, y, z, rx, ry, rz, sx, sy, sz, paint] of piece.parts ?? []) {
			const row = paints[paint - 1];
			if (!row) throw new Error(`piece "${piece.name}" uses paint ${paint}, but there are only ${paints.length}`);
			const [color, material, transparency, reflectance] = row;
			const rotated = M.chain(at, M.fromFrame([x, y, z, rx, ry, rz]));
			this.world.parts.push({
				shape,
				at: withoutScale(rotated, scale),
				size: [sx * scale, sy * scale, sz * scale],
				color: repainted(color, piece.color ?? WHITE, recolor),
				material: material ?? "SmoothPlastic",
				transparency: transparency ?? 0,
				reflectance: reflectance ?? 0,
			});
		}
	}

	prop(name, base, options) {
		const prop = this.content.prop(name);
		if (prop) this.propDocument(prop, base, options);
		else this.world.missing.push(`prop ${name}`);
	}

	propDocument(prop, base, { scale = 1, tint } = {}) {
		const riders = new Riders(null, prop.movers, this.time);
		const root = scale === 1 ? base : M.chain(base, M.scaling(scale));
		for (const piece of prop.pieces ?? []) this.piece(piece, prop.paints ?? [], M.chain(root, riders.matrix(piece)), scale, tint);
		this.extras(prop, root, riders, scale);
	}

	// Lights and effect stand-ins of a hole or prop.
	extras(source, root, riders, scale) {
		for (const light of source.lights ?? []) {
			const at = M.apply(M.chain(root, riders.matrix(light)), light.at);
			this.world.lights.push({ at, color: light.color, range: light.range * scale, brightness: light.brightness });
		}
		for (const effect of source.effects ?? []) {
			const at = M.chain(root, riders.matrix(effect), M.fromFrame(effect.at));
			this.world.glows.push({ at, effect: effect.effect, scale: (effect.scale ?? 1) * scale, color: effect.color });
		}
	}

	hole(hole) {
		const { art, physics } = hole;
		const riders = new Riders(physics?.movers, art.movers, this.time);
		for (const piece of art.pieces ?? []) this.piece(piece, art.paints ?? [], riders.matrix(piece), 1);
		for (const placement of art.props ?? []) {
			if (placement.detail && !this.detail) continue;
			const base = M.chain(riders.matrix(placement), M.fromFrame(placement.at));
			this.prop(placement.prop, base, placement);
		}
		this.extras(art, M.IDENTITY, riders, 1);
		this.world.terrain = this.land(hole);
	}

	// With a sculpted version of the land only the water of the height map is used.
	land(hole) {
		if (!hole.terrain) return null;
		const sculpted = (hole.art.pieces ?? []).some((p) => isLand(p) && this.hasMesh(p));
		return { ...hole.terrain, onlyWater: sculpted };
	}

	// What the game adds by itself: cup, flag, tee marker and balls.
	furniture(hole, course, { ball, flag = true } = {}) {
		const { physics } = hole;
		if (!physics) return;
		const cup = frameOn(physics.cup, physics.cupUp ?? [0, 1, 0]);
		const accent = course?.flag ?? "FF5A5F";
		if (this.content.prop("cup")) this.prop("cup", cup);
		else this.standInCup(cup);
		if (flag) {
			if (this.content.prop("flag")) this.prop("flag", cup, { tint: accent });
			else this.standInFlag(cup, accent);
		}
		const tee = facing(physics.tee, physics.look ?? [0, 0, -1]);
		if (this.content.prop("tee_marker")) this.prop("tee_marker", tee, { tint: course?.accent });
		else this.part("B", M.chain(tee, M.translation(0, 0.02, 0)), [5, 0.06, 5], "F4EBD9", "Fabric");

		const [x, y, z] = ball ?? M.add(physics.tee, [0, 0.5, 0]);
		this.ball([x, y, z], "F8F8F8", course?.accent ?? "EF4444");
	}

	ball(position, color, stripe) {
		const at = M.chain(M.translation(...position), M.fromFrame([0, 0, 0, 20, 35, 10]));
		this.part("S", at, [1, 1, 1], color, "SmoothPlastic");
		this.part("C", at, [0.18, 1.02, 1.02], stripe, "SmoothPlastic");
	}

	standInCup(cup) {
		const upright = M.chain(cup, M.fromFrame([0, 0, 0, 0, 0, 90]));
		this.part("C", M.chain(upright, M.translation(-0.3, 0, 0)), [0.68, 2.7, 2.7], "F6F4EE");
		this.part("C", M.chain(upright, M.translation(-0.28, 0, 0)), [0.68, 2.3, 2.3], "101216");
	}

	standInFlag(cup, color) {
		this.part("C", M.chain(cup, M.fromFrame([0, 3.5, 0, 0, 0, 90])), [7, 0.22, 0.22], "F6F4EE", "Metal");
		this.part("B", M.chain(cup, M.translation(1.35, 6.05, 0)), [2.5, 1.6, 0.14], color, "Fabric");
	}
}

// A piece of land in its sculpted version: a mesh without stand-in parts, named land_* by the course kit.
export function isLand(piece) {
	return Boolean(piece.mesh) && !(piece.parts ?? []).length && /^land/.test(piece.name);
}

function withoutScale(matrix, scale) {
	return scale === 1 ? matrix : matrix.map((v, i) => (i < 3 ? v : v / scale));
}

// Frame at a point whose up is `up` and whose front is as close to -Z as possible.
export function frameOn(position, up) {
	const y = M.normalize(up);
	const hint = Math.abs(y[2]) > 0.99 ? [1, 0, 0] : [0, 0, 1];
	const x = M.normalize(M.cross(y, hint));
	return M.fromAxes(position, x, y);
}

// Upright frame at a point whose front looks along `direction`.
export function facing(position, direction) {
	const flat = M.normalize([direction[0], 0, direction[2]]);
	const right = M.normalize(M.cross(flat, [0, 1, 0]));
	return M.fromAxes(position, right, [0, 1, 0]);
}
