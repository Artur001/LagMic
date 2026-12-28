// Reads one cut of a film as tools/render/film/film.luau has recorded it and turns it into work for the drawing page: what stands still
// goes there once (openFilm in web/main.js), after that every picture only says which of the moving things are where.

import fs from "node:fs";

import { buildJob } from "./jobs.mjs";
import * as M from "./matrix.mjs";
import { beamSheet, emitterSheet, streamSheet, trailSheet } from "./particles.mjs";
import { addSceneParts, cameraOf, FARTHEST, lightingOf, pictureFile, skyPictures, surfacesOf } from "./scene.mjs";
import { terrainFromCalls } from "./voxels.mjs";
import { emptyWorld } from "./world.mjs";

const FPS = 30;
const REACH = 210; // shadows are worked out for what is nearer than this to the middle of the scene
const RARE = ["terrain", "lighting", "effects", "water", "lights"];
const JUMP = 9; // studs between two moments of a trail that only a ball makes that was put somewhere else

export class Take {
	constructor(content, file, { focus } = {}) {
		this.content = content;
		this.focus = focus;
		this.lines = fs.readFileSync(file, "utf8").split("\n").map((line) => JSON.parse(line));
		this.fillIn();
		this.sortThings();
		this.followStreams();
		this.followTrails();
	}

	get length() {
		return this.lines.length;
	}

	// What changes rarely is only written when it has changed.
	fillIn() {
		const known = {};
		for (const line of this.lines) {
			for (const name of RARE) {
				if (line[name] !== undefined) known[name] = line[name];
				line[name] = known[name] ?? (name === "lights" || name === "effects" ? [] : {});
			}
		}
	}

	// Every thing has a number. Whatever is in all pictures in the same place stands still.
	sortThings() {
		const camera = cameraOf(this.lines[0]);
		const things = this.lines.flatMap((line) => line.new);
		const seen = new Array(things.length + 1).fill(0);
		for (const line of this.lines) for (const id of line.parts) seen[id]++;
		this.still = emptyWorld();
		const all = emptyWorld();
		this.moving = things.map((part, i) => {
			const world = emptyWorld();
			if (M.length(M.subtract(part.cframe.slice(0, 3), camera.eye)) > FARTHEST + Math.max(...part.size)) return null;
			const look = part.look ? surfacesOf([part.look]) : new Map();
			addSceneParts(world, this.content, [part], look);
			all.parts.push(...world.parts);
			all.meshes.push(...world.meshes);
			all.missing.push(...world.missing);
			if (seen[i + 1] < this.lines.length) return { parts: world.parts, meshes: world.meshes };
			this.still.parts.push(...world.parts);
			this.still.meshes.push(...world.meshes);
			return null;
		});
		this.missing = [...new Set(all.missing)];
		const { terrain } = this.lines[0];
		this.still.terrain = all.terrain = terrain?.calls ? terrainFromCalls(terrain) : null;
		const middle = this.focus ?? camera.target;
		this.middle = middle;
		this.still.around = { center: middle, reach: REACH };
		this.all = all;
	}

	followStreams() {
		this.streams = new Map();
		for (const line of this.lines) {
			const count = {};
			for (const emitter of line.emitters) {
				if (emitter.burst !== undefined) {
					const born = line.time - emitter.age / emitter.timeScale;
					emitter.seed = `${emitter.name} ${emitter.burst} ${(emitter.at ?? emitter.cframe).slice(0, 3).map(Math.round)} ${born.toFixed(1)}`;
					continue;
				}
				count[emitter.name] = (count[emitter.name] ?? 0) + 1;
				const seed = `${emitter.name}#${count[emitter.name]}`;
				if (!this.streams.has(seed)) this.streams.set(seed, []);
				this.streams.get(seed).push({ time: line.time, cframe: emitter.cframe, age: emitter.age, emitter });
			}
		}
	}

	followTrails() {
		this.trails = new Map();
		for (const { trails } of this.lines) {
			for (const { id, look, points } of trails ?? []) {
				const trail = this.trails.get(id) ?? { looks: null, points: [] };
				trail.look = look ?? trail.look;
				for (const [time, a, b] of points) {
					const before = trail.points.at(-1);
					// A ball that was put back, or a trail that was switched off for a while, begins a new ribbon.
					const breaks = before && (time - before.time > 0.09 || M.length(M.subtract(a, before.a)) > JUMP);
					trail.points.push({ time, a, b, piece: before ? before.piece + (breaks ? 1 : 0) : 0 });
				}
				this.trails.set(id, trail);
			}
		}
	}

	// What the page needs once.
	opening() {
		const line = this.lines[0];
		const lighting = lightingOf(line);
		const job = buildJob(this.content, [{ world: this.all, views: [] }], {
			lighting, terrainColors: this.all.terrain?.colors, skyPictures: skyPictures(this.content, lighting.Sky), time: line.time,
		});
		return { ...job, stages: undefined, world: this.still, moving: this.moving };
	}

	sheets(line, camera) {
		const sheets = [];
		for (const emitter of line.emitters) {
			if (emitter.burst !== undefined && emitter.cframe) sheets.push(emitterSheet(emitter, camera, emitter.seed));
		}
		for (const [seed, whole] of this.streams) {
			const history = whole.filter((h) => h.time <= line.time + 1e-6);
			if (!history.length) continue;
			const last = history.at(-1);
			if (line.time - last.time > last.emitter.lifetime[1] / last.emitter.timeScale) continue;
			// Gaps stay gaps: the history is looked up by its number of pictures since the first.
			const filled = [];
			for (const h of history) filled[Math.round((h.time - history[0].time) * FPS)] = h;
			sheets.push(streamSheet(last.emitter, camera, seed, line.time, filled, 1 / FPS));
		}
		for (const beam of line.beams ?? []) sheets.push(beamSheet(beam, camera, line.time));
		for (const { look, points } of this.trails.values()) {
			if (!look) continue;
			const pieces = new Map();
			for (const point of points) {
				const age = line.time - point.time;
				if (age < -1e-6 || age > look.lifetime) continue;
				if (!pieces.has(point.piece)) pieces.set(point.piece, []);
				pieces.get(point.piece).push({ a: point.a, b: point.b, age: Math.max(age, 0) });
			}
			for (const history of pieces.values()) if (history.length > 1) sheets.push(trailSheet({ ...look, history }, camera));
		}
		return sheets
			.filter((sheet) => sheet.points.length)
			.sort((a, b) => b.depth - a.depth)
			.map(({ texture, depth, ...sheet }) => ({ ...sheet, ...pictureFile(this.content, texture) }));
	}

	// What the page needs for one picture.
	picture(i, { width, height }) {
		const line = this.lines[i];
		const camera = cameraOf(line);
		const lights = line.lights
			.map((lamp) => ({ lamp, away: M.length(M.subtract(lamp.cframe.slice(0, 3), this.middle)) }))
			.filter(({ lamp, away }) => away < 400 + lamp.Range)
			.sort((a, b) => a.away - b.away)
			.map(({ lamp }) => {
				const m = lamp.cframe;
				const cone = lamp.class === "PointLight" ? {} : { aim: [-m[5], -m[8], -m[11]], angle: lamp.Angle ?? 90 };
				return { at: m.slice(0, 3), color: lamp.Color, range: lamp.Range, brightness: lamp.Brightness, ...cone };
			});
		return {
			moving: line.parts.map((id) => id - 1).filter((n) => this.moving[n]),
			sheets: this.sheets(line, camera), lights, lighting: lightingOf(line), time: line.time,
			view: { eye: camera.eye, target: camera.target, up: camera.up, fov: camera.fov, width, height },
		};
	}
}
