// Where the camera stands for each named view of a hole.

import * as M from "./matrix.mjs";
import { UsageError } from "./cli.mjs";

const RADIANS = Math.PI / 180;
export const VIEW_NAMES = ["tee", "cup", "top", "side", "gallery", "flyover"];

// The game's camera: behind the ball, looking at it.
export const GAME_CAMERA = { distance: 15, pitch: 28, fov: 70 };

function behind(focus, direction, { distance, pitch, fov } = GAME_CAMERA) {
	const flat = M.normalize([direction[0], 0, direction[2]]);
	const back = M.scale(flat, -Math.cos(pitch * RADIANS) * distance);
	return { eye: M.add(focus, [back[0], Math.sin(pitch * RADIANS) * distance, back[2]]), target: focus, fov };
}

// Yaw 0 looks towards -Z, positive yaw walks around to the right (counter-clockwise from above); pitch looks down.
export function orbit(center, yaw, pitch, distance, fov = 40) {
	const [y, p] = [yaw * RADIANS, pitch * RADIANS];
	const offset = [Math.sin(y) * Math.cos(p), Math.sin(p), Math.cos(y) * Math.cos(p)];
	return { eye: M.add(center, M.scale(offset, distance)), target: center, fov };
}

export function boundsOf(points) {
	const low = [Infinity, Infinity, Infinity];
	const high = [-Infinity, -Infinity, -Infinity];
	for (const p of points) {
		for (let i = 0; i < 3; i++) {
			low[i] = Math.min(low[i], p[i]);
			high[i] = Math.max(high[i], p[i]);
		}
	}
	return { low, high, center: low.map((v, i) => (v + high[i]) / 2), size: high.map((v, i) => v - low[i]) };
}

// The area the ball can play on.
function playArea(hole) {
	const points = [];
	const { verts = [], solids = [], tee, cup } = hole.physics ?? {};
	for (let i = 0; i < verts.length; i += 3) points.push([verts[i], verts[i + 1], verts[i + 2]]);
	for (const s of solids) points.push(M.subtract(s.pos, s.half), M.add(s.pos, s.half));
	for (const p of hole.path ?? []) points.push(p);
	for (const p of [tee, cup]) if (p) points.push(p);
	for (const box of hole.walk ?? []) points.push([box[1] - box[7] / 2, box[2], box[3] - box[9] / 2], [box[1] + box[7] / 2, box[2], box[3] + box[9] / 2]);
	if (!points.length) for (const p of hole.art.props) points.push(p.at.slice(0, 3));
	return boundsOf(points.length ? points : [[-10, 0, -10], [10, 5, 10]]);
}

function fitDistance(size, fov, aspect) {
	const half = Math.tan((fov / 2) * RADIANS);
	return Math.max(size[1] / 2 / half, size[0] / 2 / (half * aspect));
}

// Returns a list of { label, eye, target, fov, up? } for a view name.
export function viewsFor(name, hole, aspect) {
	const area = playArea(hole);
	const along = Math.abs(area.size[2]) >= Math.abs(area.size[0]) ? "z" : "x";
	const physics = hole.physics;
	const one = (view) => [{ label: name, ...view }];
	const need = (thing, what) => {
		if (!thing) throw new UsageError(`"${hole.id}" has no ${what}, so the view "${name}" does not exist`);
		return thing;
	};

	if (name === "tee") {
		const tee = M.add(need(physics, "tee").tee, [0, 0.5, 0]);
		return one(behind(tee, physics.look ?? [0, 0, -1]));
	}
	if (name === "cup") {
		const cup = need(physics, "cup").cup;
		const path = hole.path ?? [];
		const before = [...path].reverse().find((p) => M.length(M.subtract(p, cup)) > 6) ?? physics.tee;
		return one(behind(M.add(cup, [0, 0.5, 0]), M.subtract(cup, before), { distance: 15, pitch: 30, fov: 60 }));
	}
	if (name === "top") {
		const fov = 24;
		const [across, deep] = along === "z" ? [area.size[2], area.size[0]] : [area.size[0], area.size[2]];
		const distance = fitDistance([across + 14, deep + 14], fov, aspect) + area.high[1];
		// The long side of the hole fills the long side of the picture; the tee is at the left.
		const tee = physics?.tee ?? area.low;
		const right = along === "z" ? [0, 0, tee[2] > area.center[2] ? -1 : 1] : [tee[0] > area.center[0] ? -1 : 1, 0, 0];
		const up = M.cross([0, 1, 0], right);
		return one({ eye: M.add(area.center, [0, distance, 0]), target: area.center, fov, up });
	}
	if (name === "side") {
		const fov = 32;
		const [across, high] = along === "z" ? [area.size[2], area.size[1]] : [area.size[0], area.size[1]];
		const distance = fitDistance([across + 16, high + 24], fov, aspect) + (along === "z" ? area.size[0] : area.size[2]) / 2;
		return one(orbit(area.center, along === "z" ? 90 : 0, 22, distance, fov));
	}
	if (name === "gallery") {
		const [x, y, z, rx, ry, rz] = need(hole.gallery, "gallery");
		const m = M.fromFrame([x, y, z, rx, ry, rz]);
		return one({ eye: M.apply(m, [0, 5, 0]), target: M.apply(m, [0, -1, -16]), fov: 70 });
	}
	if (name === "flyover") {
		return need(hole.flyover, "flyover").map(([ex, ey, ez, tx, ty, tz], i, all) => ({
			label: `flyover ${i + 1} of ${all.length}`, eye: [ex, ey, ez], target: [tx, ty, tz], fov: 60,
		}));
	}
	if (name.startsWith("orbit")) {
		const [yaw = 30, pitch = 30, distance = 0] = (name.split(":")[1] ?? "").split(",").filter(Boolean).map(Number);
		if (![yaw, pitch, distance].every(Number.isFinite)) throw new UsageError(`orbit looks like orbit:30,25,60 (yaw, pitch, distance), got "${name}"`);
		const fit = fitDistance([Math.hypot(area.size[0], area.size[2]) + 10, area.size[1] + 20], 40, aspect);
		return one(orbit(area.center, yaw, pitch, distance || fit));
	}
	return one(freeView(name));
}

// "x,y,z>x,y,z": from there to there. "...@45" at the end is another field of view, in degrees.
export function freeView(name, fov = 70) {
	const [way, angle = fov] = name.split("@");
	const ends = way.split(">").map((end) => end.split(",").map(Number));
	if (ends.length !== 2 || ends.some((e) => e.length !== 3 || !e.every(Number.isFinite)) || !(Number(angle) > 0)) {
		throw new UsageError(`unknown view "${name}" (known: ${VIEW_NAMES.join(", ")}, orbit:<yaw>,<pitch>,<distance>, "x,y,z>x,y,z@fov")`);
	}
	return { eye: ends[0], target: ends[1], fov: Number(angle) };
}
