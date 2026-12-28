// The sound of the trailer: our own music, and on top of it what the filmed clients played, at the moments at which they played it.

import { execFile } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { promisify } from "node:util";

import { projectRoot } from "../lib/content.mjs";
import { MUSIC } from "./cutlist.mjs";

const run = promisify(execFile);
const RATE = 48000;
const TRACK = { file: "music_podium", start: 0.25, bar: 1.875 };
const MUSIC_GAIN = 10 ** (-8 / 20);
const EFFECTS_GAIN = 0.65;
const DUCK = 0.35; // the part of the music that goes away under a loud sound
const RING_OUT = 0.45; // seconds in which a sound may outlast its cut
const ON_SCREEN = new Set(["notify", "coin", "vote"]); // belong to cards that only the pictures with the whole interface show
const LOUDNESS = -14; // LUFS
const audio = (name) => path.join(projectRoot, "audio/out", name);
const ffmpeg = (...words) => run("ffmpeg", ["-hide_banner", "-y", ...words.map(String)], { maxBuffer: 1 << 29, encoding: "buffer" });

async function decode(name) {
	const { stdout } = await ffmpeg("-loglevel", "error", "-i", audio(`${name}.ogg`), "-f", "f32le", "-ac", 2, "-ar", RATE, "-");
	return new Float32Array(stdout.buffer.slice(stdout.byteOffset, stdout.byteOffset + stdout.byteLength));
}

// Adds a piece of `source` (seconds from..to) at the time `at`. Goes over the end of the sound with a short fade.
function lay(mix, source, { from, to, at, gain, speed = 1, until = Infinity, fade = 0.012 }) {
	const first = Math.round(at * RATE);
	const count = Math.floor(Math.min((to - from) / speed, until - at) * RATE);
	const soft = Math.min(until < Infinity ? 0.25 : fade, count / RATE) * RATE;
	for (let i = 0; i < count; i++) {
		const n = first + i;
		if (n < 0 || n * 2 >= mix.length) continue;
		const place = from * RATE + i * speed;
		const left = Math.floor(place);
		const part = place - left;
		const loud = gain * Math.min(1, (count - i) / soft, (i + 1) / 48);
		for (const side of [0, 1]) {
			const a = source[left * 2 + side] ?? 0;
			mix[n * 2 + side] += loud * (a + ((source[(left + 1) * 2 + side] ?? 0) - a) * part);
		}
	}
}

async function loudness(file) {
	const { stderr } = await ffmpeg("-nostats", "-i", file, "-af", "ebur128=peak=true", "-f", "null", "-");
	const text = stderr.toString();
	return { lufs: Number(/I:\s+(-?[\d.]+) LUFS(?![\s\S]*I:\s)/.exec(text)[1]), peak: Number(/Peak:\s+(-?[\d.]+) dBFS/.exec(text)[1]) };
}

// cuts: { start (seconds), first, last (pictures), takes: [{ sounds }], crowd (more sounds) }
export async function mixSound(cuts, out) {
	const length = cuts.at(-1).last / 30;
	const index = JSON.parse(fs.readFileSync(audio("sfx_index.json"), "utf8")).sounds;
	const files = new Map();
	const sounds = new Float32Array(Math.ceil(length * RATE) * 2);
	const music = new Float32Array(sounds.length);
	for (const cut of cuts) {
		const end = cut.last / 30;
		// Several devices play the same moment: once is enough.
		const played = cut.takes[0].sounds.filter(({ name, region }) => region && (cut.screens || !ON_SCREEN.has(name)));
		const crowd = (cut.crowd ?? []).map((sound) => ({ speed: 1, region: index[sound.name].regions[0], ...sound }));
		for (const { at, name, region, volume, speed } of [...played, ...crowd]) {
			if (cut.start + at >= end) continue;
			const { file } = index[name];
			if (!files.has(file)) files.set(file, await decode(file));
			lay(sounds, files.get(file), { from: region[0], to: region[1], at: cut.start + at, gain: volume * EFFECTS_GAIN, speed, until: end + (end < length ? RING_OUT : 0) });
		}
	}
	const track = await decode(TRACK.file);
	let bar = 0;
	for (const piece of MUSIC) {
		const from = TRACK.start + piece.bar * TRACK.bar;
		lay(music, track, { from, to: from + piece.bars * TRACK.bar + 0.012, at: bar * TRACK.bar, gain: MUSIC_GAIN });
		bar += piece.bars;
	}

	// The music makes a little room for loud sounds, and everything ends softly.
	const mix = Buffer.alloc(sounds.length * 4);
	let level = 0;
	for (let i = 0; i < sounds.length; i += 2) {
		const now = Math.max(Math.abs(sounds[i]), Math.abs(sounds[i + 1]));
		level = Math.max(now, level * (1 - 1 / (0.12 * RATE)));
		const room = 1 - DUCK * Math.min(1, level / 0.35);
		const end = Math.min(1, (sounds.length - i) / 2 / RATE / 0.7);
		for (const side of [0, 1]) mix.writeFloatLE((sounds[i + side] + music[i + side] * room) * end, (i + side) * 4);
	}
	const raw = `${out}.raw`;
	fs.writeFileSync(raw, mix);
	const master = (gain) =>
		ffmpeg("-loglevel", "error", "-f", "f32le", "-ar", RATE, "-ac", 2, "-i", raw, "-af", `volume=${gain.toFixed(2)}dB,alimiter=limit=0.82:attack=4:release=60:level=false`, "-c:a", "pcm_s24le", out);
	let gain = 0;
	for (let round = 0; round < 4; round++) {
		await master(gain);
		const { lufs, peak } = await loudness(out);
		if (Math.abs(lufs - LOUDNESS) < 0.2) {
			console.log(`sound: ${lufs} LUFS, peak ${peak} dB`);
			break;
		}
		gain += LOUDNESS - lufs;
	}
	fs.rmSync(raw);
}
