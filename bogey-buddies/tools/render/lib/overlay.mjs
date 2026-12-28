// Lines and coloured areas over a picture that show what the physics and the solver see: collision triangles, solids, zones,
// the best route, the limits of the hole and the circle around the cup that has to stay free.

import * as M from "./matrix.mjs";
import { poseAt } from "./motion.mjs";

export const OVERLAY_NAMES = ["physics", "path", "zones", "bounds"];

const SURFACES = {
	Turf: "3CE05A", Wall: "FF9A2E", Sand: "FFE27A", Ice: "8FE9FF", Rough: "2E8F3E", Bumper: "FF3D7F", Trampoline: "D24BFF", Boost: "FFF02E",
	Conveyor: "B8A0FF", Water: "2E7BFF",
};
const ZONES = { Water: "2E7BFF", Out: "FF3030", Wind: "E8F6FF", Portal: "B14BFF", PortalExit: "E0A8FF", Cannon: "FF7A1F", Magnet: "FF4FD8", Gravity: "46FFD2" };
const OTHER = ["FF8AD8", "8AFFD8", "D8FF8A", "8AB8FF"];

const rgb = (hex) => [0, 2, 4].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);

class Drawing {
	constructor() {
		this.lines = [];
		this.fills = [];
	}

	line(a, b, color, alpha = 0.9) {
		this.lines.push(...a, ...color, alpha, ...b, ...color, alpha);
	}

	fill(a, b, c, color, alpha) {
		for (const p of [a, b, c]) this.fills.push(...p, ...color, alpha);
	}

	box(at, half, color, alpha) {
		const corner = (i) => M.apply(at, half.map((h, a) => ((i >> a) & 1 ? h : -h)));
		for (const [a, b] of [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]) this.line(corner(a), corner(b), color, alpha);
	}

	// From the middle to the front (-Z), for things that push.
	arrow(from, to, color) {
		const way = M.subtract(to, from);
		const ahead = M.normalize(way);
		const head = Math.min(M.length(way) * 0.3, 1.2);
		const side = M.scale(M.normalize(M.cross(way, Math.abs(ahead[1]) > 0.95 ? [1, 0, 0] : [0, 1, 0])), head * 0.6);
		const neck = M.subtract(to, M.scale(ahead, head));
		this.line(from, to, color, 1);
		this.line(to, M.add(neck, side), color, 1);
		this.line(to, M.subtract(neck, side), color, 1);
	}

	circle(at, radius, color, dashed = false) {
		const point = (i) => M.apply(at, [Math.cos((i / 48) * 2 * Math.PI) * radius, 0.05, Math.sin((i / 48) * 2 * Math.PI) * radius]);
		for (let i = 0; i < 48; i += dashed ? 2 : 1) this.line(point(i), point(i + 1), color, 1);
	}
}

const placeOf = (thing) => M.fromAxes(thing.pos, thing.right, thing.up);
const PUSHES = new Set(["Bumper", "Trampoline", "Boost", "Conveyor", "Wind", "Portal", "PortalExit", "Cannon"]);

function drawBody(drawing, thing, name, color, pose) {
	const at = M.chain(pose, placeOf(thing));
	drawing.box(at, thing.half, color, 0.95);
	if (PUSHES.has(name)) drawing.arrow(at.slice(0, 3), M.apply(at, [0, 0, -Math.max(thing.half[2] * 1.4, 1.5)]), color);
}

function drawPhysics(drawing, physics, frame, time) {
	const { verts = [], tris = [], surfaces = [], solids = [], movers = [], cup, cupUp } = physics;
	const point = (n) => verts.slice(n * 3 - 3, n * 3);
	const known = new Map();
	const colorOf = (name) => {
		if (!known.has(name)) known.set(name, rgb(SURFACES[name] ?? OTHER[known.size % OTHER.length]));
		return known.get(name);
	};
	for (let i = 0; i < tris.length; i += 4) {
		const [a, b, c] = [point(tris[i]), point(tris[i + 1]), point(tris[i + 2])];
		const color = colorOf(surfaces[tris[i + 3] - 1]);
		drawing.fill(a, b, c, color, 0.16);
		for (const [p, q] of [[a, b], [b, c], [c, a]]) drawing.line(p, q, color, 0.55);
	}
	const poses = movers.map((m) => poseAt(m, time));
	for (const solid of solids) drawBody(drawing, solid, solid.surface, colorOf(solid.surface), solid.mover ? poses[solid.mover - 1] : null);
	if (cup) {
		drawing.circle(frame(cup, cupUp ?? [0, 1, 0]), 1.15, [1, 1, 1]);
		drawing.circle(frame(cup, cupUp ?? [0, 1, 0]), 2.4, [1, 0.35, 0.35], true);
	}
}

// names: some of OVERLAY_NAMES. frame(position, up) gives the matrix of an upright thing.
export function overlayFor(hole, names, frame, time) {
	const drawing = new Drawing();
	const physics = hole.physics ?? {};
	if (names.includes("physics")) drawPhysics(drawing, physics, frame, time);
	if (names.includes("zones")) {
		for (const zone of physics.zones ?? []) {
			const color = rgb(ZONES[zone.kind] ?? "FFFFFF");
			drawBody(drawing, zone, zone.kind, color, null);
			if (zone.link) drawing.line(zone.pos, physics.zones[zone.link - 1].pos, color, 0.5);
		}
	}
	if (names.includes("path")) {
		const path = (hole.path ?? []).map((p) => M.add(p, [0, 0.15, 0]));
		for (let i = 1; i < path.length; i++) drawing.arrow(path[i - 1], path[i], [1, 1, 1]);
	}
	if (names.includes("bounds") && physics.boundsMin) {
		const { boundsMin: low, boundsMax: high, killY } = physics;
		const middle = (a, b) => M.translation(...M.scale(M.add(a, b), 0.5));
		drawing.box(middle(low, high), M.scale(M.subtract(high, low), 0.5), [1, 0.3, 0.3], 0.9);
		const [a, b] = [[low[0], killY, low[2]], [high[0], killY, high[2]]];
		drawing.box(middle(a, b), M.scale(M.subtract(b, a), 0.5), [1, 0.1, 0.1], 0.6);
	}
	return { lines: drawing.lines, fills: drawing.fills };
}
