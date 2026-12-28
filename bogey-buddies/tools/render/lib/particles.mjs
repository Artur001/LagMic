// A still of particles, beams and trails: flat pictures, already turned towards the one camera of the shot.
//
// Particles are not simulated over time by the engine stand-in, so their places are worked out here from the emitter's
// settings, always with the same random numbers. Not drawn: flipbooks, WindAffectsDrag, LockedToPart, emission shapes other
// than the box, and the exact look of Squash.

import * as M from "./matrix.mjs";

const RADIANS = Math.PI / 180;
const MOST = 250; // particles per emitter
const FACES = { Top: [0, 1, 0], Bottom: [0, -1, 0], Front: [0, 0, -1], Back: [0, 0, 1], Right: [1, 0, 0], Left: [-1, 0, 0] };

export function randomFrom(text) {
	let state = 2166136261;
	for (const letter of text) state = Math.imul(state ^ letter.charCodeAt(0), 16777619);
	return () => {
		state = (state + 0x6d2b79f5) | 0;
		let t = Math.imul(state ^ (state >>> 15), 1 | state);
		t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
		return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
	};
}

const mixColor = (a, b, t) =>
	[0, 2, 4].map((i) => Math.round(parseInt(a.slice(i, i + 2), 16) * (1 - t) + parseInt(b.slice(i, i + 2), 16) * t).toString(16).padStart(2, "0")).join("");

// Value of a sequence [[time, value], ...] at 0..1; numbers and colours.
export function sample(sequence, at) {
	let before = sequence[0];
	for (const point of sequence) {
		if (point[0] >= at) {
			const t = point[0] > before[0] ? (at - before[0]) / (point[0] - before[0]) : 0;
			return typeof point[1] === "string" ? mixColor(before[1], point[1], t) : before[1] + (point[1] - before[1]) * t;
		}
		before = point;
	}
	return before[1];
}

const turn = (m, v) => M.subtract(M.apply(m, v), m.slice(0, 3));
const between = ([low, high], random) => low + (high - low) * random();

// The two directions along the sides of a particle's picture.
function sides(orientation, camera, place, velocity) {
	const toEye = M.normalize(M.subtract(camera.eye, place));
	if (orientation === "FacingCameraWorldUp") {
		return [M.normalize(M.cross([0, 1, 0], toEye)), [0, 1, 0]];
	} else if (M.length(velocity) > 1e-3 && orientation === "VelocityParallel") {
		const up = M.normalize(velocity);
		return [M.normalize(M.cross(up, toEye)), up];
	} else if (M.length(velocity) > 1e-3 && orientation === "VelocityPerpendicular") {
		const normal = M.normalize(velocity);
		const right = M.normalize(M.cross(Math.abs(normal[1]) > 0.99 ? [1, 0, 0] : [0, 1, 0], normal));
		return [right, M.cross(normal, right)];
	}
	return [camera.right, camera.up];
}

function particle(emitter, age, random, camera) {
	const life = between(emitter.lifetime, random);
	const time = age ?? random() * life;
	const local = FACES[emitter.direction] ?? FACES.Top;
	const from = emitter.size ? emitter.size.map((s) => (random() - 0.5) * s) : [0, 0, 0];
	const [spreadX, spreadY] = emitter.spread.map((s) => (random() * 2 - 1) * s);
	const speed = between(emitter.speed, random);
	const spin = between(emitter.rotation, random) + between(emitter.rotSpeed, random) * time;
	if (time > life || life <= 0) return null;

	// The spread turns the direction about the two axes across it.
	const across = Math.abs(local[1]) > 0.5 ? [[0, 0, 1], [1, 0, 0]] : Math.abs(local[0]) > 0.5 ? [[0, 1, 0], [0, 0, 1]] : [[0, 1, 0], [1, 0, 0]];
	const tilt = M.multiply(M.fromAxisAngle(across[0], spreadX * RADIANS), M.fromAxisAngle(across[1], spreadY * RADIANS));
	const start = M.scale(turn(emitter.cframe, M.apply(tilt, local)), speed);
	const slowing = emitter.drag * Math.LN2;
	const way = Math.abs(slowing) > 1e-4 ? (1 - Math.exp(-slowing * time)) / slowing : time;
	const origin = emitter.at ?? M.apply(emitter.cframe, from);
	const velocity = M.add(M.scale(start, Math.exp(-slowing * time)), M.scale(emitter.acceleration, time));
	let place = M.add(M.add(origin, M.scale(start, way)), M.scale(emitter.acceleration, (time * time) / 2));
	if (emitter.zOffset) place = M.add(place, M.scale(M.normalize(M.subtract(camera.eye, place)), emitter.zOffset));

	const share = time / life;
	const alpha = 1 - sample(emitter.transparency, share);
	const size = sample(emitter.particleSize, share);
	const squash = sample(emitter.squash, share);
	if (alpha <= 0.004 || size <= 0.004) return null;
	const stretch = squash >= 0 ? 1 + squash : 1 / (1 - squash);
	const [right, up] = sides(emitter.orientation, camera, place, velocity);
	const [c, s] = [Math.cos(spin * RADIANS), Math.sin(spin * RADIANS)];
	const x = M.scale(M.add(M.scale(right, c), M.scale(up, -s)), size / 2 / stretch);
	const y = M.scale(M.add(M.scale(right, s), M.scale(up, c)), (size / 2) * stretch);
	const color = sample(emitter.color, share);
	const corners = [[-1, 1, 0, 0], [-1, -1, 0, 1], [1, -1, 1, 1], [1, 1, 1, 0]];
	return {
		depth: M.dot(M.subtract(place, camera.eye), camera.forward),
		points: corners.map(([a, b, u, v]) => [...M.add(place, M.add(M.scale(x, a), M.scale(y, b))), u, v, color, alpha]),
	};
}

export function emitterSheet(emitter, camera, seed) {
	const random = randomFrom(`${emitter.name}${seed}`);
	const longest = emitter.lifetime[1];
	const usual = (emitter.lifetime[0] + longest) / 2;
	const count = Math.min(MOST, emitter.burst ?? Math.round(emitter.rate * emitter.timeScale * usual));
	const found = [];
	for (let i = 0; i < count; i++) {
		// A steady stream started some time ago; nothing is older than that.
		let age = emitter.burst === undefined ? null : emitter.age;
		if (age === null && emitter.age !== undefined && emitter.age < longest) age = random() * longest;
		const one = particle(emitter, age, random, camera);
		if (one && !(emitter.burst === undefined && age !== null && age > emitter.age)) found.push(one);
	}
	found.sort((a, b) => b.depth - a.depth);
	return { ...finish(emitter), influence: emitter.influence, points: found.flatMap((p) => p.points), depth: found.length ? found[found.length >> 1].depth : 0 };
}

/*
	A steady stream in a film. Every particle has a number and a moment of birth, so it goes on from picture to picture. `emitter` is how
	the stream looks (last), history: [{ time, cframe }] says where it was and when it was on, one entry per picture.
*/
export function streamSheet(emitter, camera, seed, time, history, interval) {
	const rate = emitter.rate * emitter.timeScale;
	const longest = emitter.lifetime[1] / emitter.timeScale;
	const first = history[0].time;
	const found = [];
	const newest = Math.floor(time * rate);
	for (let k = newest; k > newest - MOST && k / rate > time - longest; k--) {
		const born = k / rate;
		// Whatever is in the air when the film begins was born where the stream was then.
		let from = history[0];
		if (born > first) {
			from = history[Math.min(history.length - 1, Math.round((born - first) / interval))];
			if (!from || Math.abs(from.time - born) > interval) continue; // it was off at that moment
		} else if (emitter.age !== undefined && born < first - (history[0].age ?? longest)) continue;
		const one = particle({ ...emitter, cframe: from.cframe }, (time - born) * emitter.timeScale, randomFrom(`${seed} ${k}`), camera);
		if (one) found.push(one);
	}
	found.sort((a, b) => b.depth - a.depth);
	return { ...finish(emitter), influence: emitter.influence, points: found.flatMap((p) => p.points), depth: found.length ? found[found.length >> 1].depth : 0 };
}

const finish = ({ texture, emission, brightness }) => ({ texture, emission, brightness });

// A band through the rows [{ place, side (direction to its left edge), width, along (0..1), v }].
function band(rows, item, camera) {
	const points = [];
	for (let i = 1; i < rows.length; i++) {
		const corner = (row, sign) => {
			const at = M.add(row.place, M.scale(row.side, (row.width / 2) * sign));
			return [...at, row.v, sign > 0 ? 0 : 1, sample(item.color, row.along), 1 - sample(item.transparency, row.along)];
		};
		points.push(corner(rows[i - 1], 1), corner(rows[i - 1], -1), corner(rows[i], -1), corner(rows[i], 1));
	}
	const middle = rows[rows.length >> 1]?.place ?? camera.eye;
	return { ...finish(item), influence: 0, points, depth: M.dot(M.subtract(middle, camera.eye), camera.forward) };
}

export function beamSheet(beam, camera, time) {
	const [from, to] = [beam.from, beam.to];
	const p0 = from.slice(0, 3);
	const p3 = to.slice(0, 3);
	const p1 = M.add(p0, turn(from, [beam.curve[0], 0, 0]));
	const p2 = M.subtract(p3, turn(to, [beam.curve[1], 0, 0]));
	const at = (t) => {
		const s = 1 - t;
		return [0, 1, 2].map((a) => s * s * s * p0[a] + 3 * s * s * t * p1[a] + 3 * s * t * t * p2[a] + t * t * t * p3[a]);
	};
	const count = Math.max(1, beam.segments);
	const places = Array.from({ length: count + 1 }, (_, i) => at(i / count));
	let total = 0;
	const lengths = places.map((p, i) => (total += i ? M.length(M.subtract(p, places[i - 1])) : 0));
	const tiles = beam.textureMode === "Stretch" ? 1 / beam.textureLength : total / beam.textureLength;
	const rows = places.map((place, i) => {
		const along = M.normalize(M.subtract(places[Math.min(i + 1, count)], places[Math.max(i - 1, 0)]));
		const share = i / count;
		const normal = beam.faceCamera ? M.subtract(camera.eye, place) : turn(share < 0.5 ? from : to, [0, 1, 0]);
		return {
			place, along: share, side: M.normalize(M.cross(normal, along)), width: beam.width[0] + (beam.width[1] - beam.width[0]) * share,
			v: (lengths[i] / Math.max(total, 1e-6)) * tiles - time * beam.textureSpeed,
		};
	});
	return band(rows, beam, camera);
}

export function trailSheet(trail, camera) {
	const history = trail.history.filter((h) => h.age <= trail.lifetime).sort((a, b) => a.age - b.age);
	let way = 0;
	const rows = history.map((h, i) => {
		const place = M.scale(M.add(h.a, h.b), 0.5);
		const before = history[Math.max(i - 1, 0)];
		const after = history[Math.min(i + 1, history.length - 1)];
		const middle = (p) => M.scale(M.add(p.a, p.b), 0.5);
		if (i) way += M.length(M.subtract(place, middle(history[i - 1])));
		const span = M.subtract(h.a, h.b);
		const side = trail.faceCamera ? M.normalize(M.cross(M.subtract(camera.eye, place), M.subtract(middle(after), middle(before)))) : M.normalize(span);
		const along = h.age / trail.lifetime;
		return { place, side, along, width: M.length(span) * sample(trail.widthScale, along), v: trail.textureMode === "Stretch" ? along : way / trail.textureLength };
	});
	return band(rows, trail, camera);
}
