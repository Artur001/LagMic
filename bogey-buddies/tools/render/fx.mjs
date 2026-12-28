// Draws the particle recipes of src/client/Fx as strips of frames, on a bright and on a dark background, close to how Roblox
// draws them. `node tools/render/fx.mjs --help`

import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { execFileSync } from "node:child_process";
import zlib from "node:zlib";

import { parseArguments, UsageError } from "./lib/cli.mjs";
import * as M from "./lib/matrix.mjs";
import { emitterSheet } from "./lib/particles.mjs";
import { encodePng } from "./lib/png.mjs";
import { projectRoot } from "./lib/content.mjs";

const HELP = `node tools/render/fx.mjs [names ...] [options]     default: every burst
  --kind <kind>    burst (default), marker or air
  --tint <hex>     colour handed to the effect (default FFD629)
  --frames <n>     frames per strip (default 8)
  --view <studs>   height of what is seen (default 14, air 26)
  --size <pixels>  height of a frame (default 170)
  --time <s>       length of a strip (default: until the last particle is gone)
  --built-in       Roblox's own pictures instead of ours, roughly: what players see before the art is imported
  --ground <list>  felt, snow, space (default felt,space)
  --out <file>     default build/render/fx.png`;

const GROUNDS = {
	felt: { sky: [214, 236, 250], ground: [99, 178, 75] },
	snow: { sky: [190, 216, 240], ground: [236, 244, 252] },
	space: { sky: [22, 24, 58], ground: [52, 59, 125] },
};
const FINE = 2; // drawn so many times larger, then made smaller
const FACES = { flat: "VelocityPerpendicular", along: "VelocityParallel", upright: "FacingCameraWorldUp" };

// The same formats that our sprites have: 8 bits, RGBA, not interlaced.
function decodePng(file) {
	const data = fs.readFileSync(file);
	let at = 8;
	let width, height, channels;
	const packed = [];
	while (at < data.length) {
		const length = data.readUInt32BE(at);
		const type = data.toString("ascii", at + 4, at + 8);
		const body = data.subarray(at + 8, at + 8 + length);
		if (type === "IHDR") {
			[width, height] = [body.readUInt32BE(0), body.readUInt32BE(4)];
			channels = { 6: 4, 4: 2 }[body[9]];
			if (body[8] !== 8 || !channels || body[12]) throw new Error(`${file}: only 8 bit pictures with alpha`);
		} else if (type === "IDAT") packed.push(body);
		at += length + 12;
	}
	const raw = zlib.inflateSync(Buffer.concat(packed));
	const stride = width * channels;
	const rows = Buffer.alloc(stride * height);
	for (let y = 0; y < height; y++) {
		const filter = raw[y * (stride + 1)];
		for (let x = 0; x < stride; x++) {
			const left = x >= channels ? rows[y * stride + x - channels] : 0;
			const above = y ? rows[(y - 1) * stride + x] : 0;
			const corner = y && x >= channels ? rows[(y - 1) * stride + x - channels] : 0;
			let guess = 0;
			if (filter === 1) guess = left;
			else if (filter === 2) guess = above;
			else if (filter === 3) guess = (left + above) >> 1;
			else if (filter === 4) {
				const p = left + above - corner;
				const [a, b, c] = [Math.abs(p - left), Math.abs(p - above), Math.abs(p - corner)];
				guess = a <= b && a <= c ? left : b <= c ? above : corner;
			}
			rows[y * stride + x] = raw[y * (stride + 1) + 1 + x] + guess;
		}
	}
	return {
		width, height,
		at(u, v) {
			const i = (Math.min(height - 1, Math.floor(v * height)) * width + Math.min(width - 1, Math.floor(u * width))) * channels;
			return channels === 4 ? [rows[i], rows[i + 1], rows[i + 2], rows[i + 3] / 255] : [rows[i], rows[i], rows[i], rows[i + 1] / 255];
		},
	};
}

// Stand-ins for the pictures that come with Roblox, from their description in docs/RESEARCH.md.
const OTHERS = {
	star: ["spark", 1], spark: ["spark", 1], confetti: ["square", 1], petal: ["square", 0.7], leaf: ["square", 0.62], feather: ["square", 0.62],
	flake: ["dot", 0.6], heart: ["dot", 0.8], droplet: ["dot", 0.7], goo: ["puff", 0.9], flame: ["puff", 1], bubble: ["ring", 1],
};
const square = { at: (u, v) => [255, 255, 255, u > 0.19 && u < 0.81 && v > 0.19 && v < 0.81 ? 1 : 0] };

const pictures = new Map();
function picture(name, builtIn) {
	const [file, size] = (builtIn && OTHERS[name]) || [name, 1];
	if (!pictures.has(file)) pictures.set(file, file === "square" ? square : decodePng(path.join(projectRoot, `assets/images/sprite_${file}.png`)));
	return [pictures.get(file), size];
}

const curve = (list, factor = 1) =>
	list.length === 1 ? [[0, list[0] * factor], [1, list[0] * factor]]
		: list.map((item, i) => (Array.isArray(item) ? [item[0], item[1] * factor] : [i / (list.length - 1), item * factor]));

const hex = (rgb) => rgb.map((c) => Math.round(c).toString(16).padStart(2, "0")).join("");
const rgb = (text) => [0, 2, 4].map((i) => parseInt(text.slice(i, i + 2), 16));
function colour(name, tint) {
	const base = rgb(tint);
	if (name === "tint") return tint;
	if (name === "pale") return hex(base.map((c) => c + (255 - c) * 0.6));
	if (name === "deep") return hex([base[0] * 0.62, base[1] * 0.62, base[2] * 0.66]);
	return name;
}

function emitterOf(layer, frame, box, tint, builtIn) {
	const [image, size] = picture(layer.sprite, builtIn);
	const speed = layer.speed ?? [0.01, 0.01];
	const colours = layer.colours.map((name) => colour(name, tint));
	return {
		name: layer.sprite, image, cframe: frame, size: box, direction: "Top",
		rate: layer.rate ?? 0, timeScale: 1, lifetime: layer.life, speed, spread: [layer.spread ?? 0, layer.spread ?? 0],
		drag: layer.drag ?? 0, acceleration: [0, layer.up ?? 0, 0], rotation: layer.turn ?? (layer.face ? [0, 0] : [0, 360]),
		rotSpeed: layer.spin ?? [0, 0], orientation: FACES[layer.face] ?? "FacingCamera", particleSize: curve(layer.size, size),
		squash: curve(layer.stretch ?? [0]), transparency: curve(layer.clear ?? [0]),
		color: colours.length === 1 ? [[0, colours[0]], [1, colours[0]]] : colours.map((c, i) => [i / (colours.length - 1), c]),
		emission: layer.glow ?? 0, influence: layer.lit ?? 0, brightness: 1, zOffset: layer.near ?? 0,
	};
}

// The quads of one layer at a moment, those of a stream as if it had been running for a while.
function quads(layer, emitter, camera, time, seed) {
	if (layer.rate) {
		const found = [];
		const every = 1 / layer.rate;
		for (let n = Math.floor((time - layer.life[1]) / every); n <= time / every; n++) {
			found.push(...emitterSheet({ ...emitter, burst: 1, age: time - n * every }, camera, `${seed}${n}`).points);
		}
		return found;
	}
	const start = time - (layer.delay ?? 0);
	if (!layer.gap) return start < 0 ? [] : emitterSheet({ ...emitter, burst: layer.count ?? 1, age: start }, camera, seed).points;
	const found = [];
	for (let n = 0; n < (layer.count ?? 1); n++) {
		const age = start - n * layer.gap;
		if (age >= 0) found.push(...emitterSheet({ ...emitter, burst: 1, age }, camera, `${seed}${n}`).points);
	}
	return found;
}

function drawQuad(canvas, corners, image, emission) {
	const [a, b, , d] = corners;
	const [ex, ey] = [d.x - a.x, d.y - a.y]; // to the right in the picture
	const [fx, fy] = [b.x - a.x, b.y - a.y]; // down
	const area = ex * fy - ey * fx;
	if (Math.abs(area) < 0.05) return;
	const [tr, tg, tb] = rgb(a.color);
	const xs = corners.map((c) => c.x);
	const ys = corners.map((c) => c.y);
	for (let y = Math.max(canvas.top, Math.floor(Math.min(...ys))); y <= Math.min(canvas.bottom - 1, Math.max(...ys)); y++) {
		for (let x = Math.max(canvas.left, Math.floor(Math.min(...xs))); x <= Math.min(canvas.right - 1, Math.max(...xs)); x++) {
			const [px, py] = [x + 0.5 - a.x, y + 0.5 - a.y];
			const u = (px * fy - py * fx) / area;
			const v = (ex * py - ey * px) / area;
			if (u < 0 || v < 0 || u >= 1 || v >= 1) continue;
			const [r, g, blue, solid] = image.at(u, v);
			const alpha = solid * a.alpha;
			if (alpha <= 0.003) continue;
			const i = (y * canvas.width + x) * 3;
			const keep = 1 - alpha * (1 - emission);
			canvas.pixels[i] = Math.min(255, canvas.pixels[i] * keep + ((r * tr) / 255) * alpha);
			canvas.pixels[i + 1] = Math.min(255, canvas.pixels[i + 1] * keep + ((g * tg) / 255) * alpha);
			canvas.pixels[i + 2] = Math.min(255, canvas.pixels[i + 2] * keep + ((blue * tb) / 255) * alpha);
		}
	}
}

function drawBall(canvas, camera, cell) {
	const at = project([0, 0.5, 0], camera, cell);
	const radius = cell.size / camera.view / 2;
	for (let y = -radius; y <= radius; y++) {
		for (let x = -radius; x <= radius; x++) {
			if (x * x + y * y > radius * radius) continue;
			const i = (Math.round(at.y + y) * canvas.width + Math.round(at.x + x)) * 3;
			const shade = 245 - 60 * Math.max(0, (x + y) / radius / 2);
			canvas.pixels.set([shade, shade, shade], i);
		}
	}
}

function project(place, camera, cell) {
	const from = M.subtract(place, camera.eye);
	const depth = M.dot(from, camera.forward);
	const scale = (cell.size / camera.view) * (camera.distance / depth);
	return { x: cell.x + cell.width / 2 + M.dot(from, camera.right) * scale, y: cell.y + cell.size / 2 - M.dot(from, camera.up) * scale, depth };
}

// Looks down at 24 degrees, like the camera while playing.
function cameraFor(view, middle) {
	const angle = (24 * Math.PI) / 180;
	const forward = [0, -Math.sin(angle), -Math.cos(angle)];
	const distance = view * 1.6;
	return { eye: M.subtract([0, middle, 0], M.scale(forward, distance)), forward, right: [1, 0, 0], up: [0, Math.cos(angle), -Math.sin(angle)], view, distance };
}

const lengthOf = (layers) => Math.max(...layers.map((l) => (l.delay ?? 0) + (l.gap ?? 0) * ((l.count ?? 1) - 1) + l.life[1]));

function main() {
	const { options, words } = parseArguments(process.argv.slice(2), {
		kind: "text", tint: "text", frames: "number", view: "number", size: "number", time: "number", "built-in": "flag", ground: "list", out: "text", help: "flag",
	});
	if (options.help) return console.log(HELP);
	const recipes = JSON.parse(execFileSync("rosim", ["tools/render/lib/recipes.luau"], { cwd: projectRoot, encoding: "utf8", maxBuffer: 1e8 }));
	const kind = options.kind ?? "burst";
	const known = { burst: recipes.bursts, marker: recipes.markers, air: recipes.air }[kind];
	if (!known) throw new UsageError(`--kind is burst, marker or air`);
	const names = words.length ? words : Object.keys(known).sort();
	for (const name of names) if (!known[name]) throw new UsageError(`there is no ${kind} called ${name}`);

	const frames = options.frames ?? 8;
	const size = (options.size ?? 170) * FINE;
	const width = size;
	const view = options.view ?? (kind === "air" ? 26 : 14);
	const grounds = (options.ground ?? ["felt", "space"]).map((name) => {
		if (!GROUNDS[name]) throw new UsageError(`--ground knows ${Object.keys(GROUNDS).join(", ")}`);
		return GROUNDS[name];
	});
	const canvas = { width: width * frames * grounds.length, height: size * names.length };
	canvas.pixels = Buffer.alloc(canvas.width * canvas.height * 3);

	names.forEach((name, row) => {
		const stream = kind === "burst" ? { layers: known[name] } : known[name];
		const tint = options.tint ?? recipes.usual[name] ?? "FFD629";
		const length = options.time ?? lengthOf(stream.layers);
		const camera = cameraFor(view, view * (kind === "burst" ? 0.24 : 0.3));
		const frame = stream.front ? [0, 1.5, 0, 0, 0, -1, -1, 0, 0, 0, 1, 0] : [0, kind === "air" ? 8 : 0.1, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1];
		if (stream.front) frame.splice(3, 9, 1, 0, 0, 0, 0, 1, 0, -1, 0); // seen from behind: +Y points away, along -Z
		const emitters = stream.layers.map((layer) => emitterOf(layer, frame, stream.box, tint, options["built-in"]));
		for (let column = 0; column < frames * grounds.length; column++) {
			const { sky, ground } = grounds[Math.floor(column / frames)];
			const time = ((column % frames) + 0.35) * (length / frames);
			const cell = { x: column * width, y: row * size, width, size };
			Object.assign(canvas, { left: cell.x, right: cell.x + width, top: cell.y, bottom: cell.y + size });
			const horizon = cell.y + size * 0.3;
			for (let y = canvas.top; y < canvas.bottom; y++) {
				for (let x = canvas.left; x < canvas.right; x++) {
					const edge = x === canvas.left || y === canvas.top ? 0.8 : 1;
					canvas.pixels.set((y < horizon ? sky : ground).map((c) => c * edge), (y * canvas.width + x) * 3);
				}
			}
			if (kind === "burst") drawBall(canvas, camera, cell);
			stream.layers.forEach((layer, index) => {
				const points = quads(layer, emitters[index], camera, time, `${name}${index}`);
				for (let i = 0; i < points.length; i += 4) {
					const corners = points.slice(i, i + 4).map(([x, y, z, , , color, alpha]) => ({ ...project([x, y, z], camera, cell), color, alpha }));
					drawQuad(canvas, corners, emitters[index].image, emitters[index].emission);
				}
			});
		}
	});
	const [small, across, down] = [[], canvas.width / FINE, canvas.height / FINE];
	for (let i = 0; i < across * down * 3; i++) {
		const [x, y] = [Math.floor(i / 3) % across, Math.floor(i / 3 / across)];
		let sum = 0;
		for (let n = 0; n < FINE * FINE; n++) {
			sum += canvas.pixels[((y * FINE + Math.floor(n / FINE)) * canvas.width + x * FINE + (n % FINE)) * 3 + (i % 3)];
		}
		small.push(sum / FINE / FINE);
	}
	const out = path.resolve(options.out ?? path.join(projectRoot, "build/render/fx.png"));
	fs.mkdirSync(path.dirname(out), { recursive: true });
	fs.writeFileSync(out, encodePng(Buffer.from(small), across, down, 3));
	console.log(out);
	console.log(`rows from the top: ${names.join(", ")}`);
}

try {
	main();
} catch (error) {
	if (!(error instanceof UsageError)) throw error;
	console.error(error.message);
	process.exitCode = 1;
}
