// The trailer: plays the scenes in tools/render/film/scenes in the simulated game, draws every picture, cuts them to our own music with the
// sounds the game would play, and writes promo/trailer.mp4 and docs/pictures/play.gif. `node tools/render/film.mjs --help`

import { execFile, execFileSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { promisify } from "node:util";

import { caption, devices, SCREENS, title } from "./film/words.mjs";
import { mixSound } from "./film/sound.mjs";
import { FILM, GIF, SCENES } from "./film/cutlist.mjs";
import { GuiTab } from "./gui.mjs";
import { fontFaceCss } from "./gui_fonts.mjs";
import { parseArguments, UsageError } from "./lib/cli.mjs";
import { Content, projectRoot } from "./lib/content.mjs";
import { viewportJob } from "./lib/scene.mjs";
import { Studio } from "./lib/studio.mjs";
import { Take } from "./lib/take.mjs";

const HELP = `node tools/render/film.mjs [options]     makes the whole trailer; started again, it goes on where it stopped
  --draft            640 x 360, 15 pictures per second: build/film/draft.mp4
  --scene <name>     only this scene, without cutting: ${SCENES.join(", ")}
  --cut-only         only cuts and mixes what has been drawn
  --jobs <n>         so many browsers at the same time (default 1)
  --still <cut:t>    one picture of a cut (seconds) as build/film/<cut>_<t>.png, 1920 x 1080, --bare without the interface`;

const FPS = 30;
const BEAT = 60 / 128;
const WORK = path.join(projectRoot, "build/film");
const POINTS = { width: 1280, height: 720 };
const run = promisify(execFile);
const inWork = (...parts) => path.join(WORK, ...parts);
const digest = (...parts) => parts.reduce((hash, part) => hash.update(part), crypto.createHash("sha1")).digest("hex");
const readJson = (file) => JSON.parse(fs.readFileSync(file, "utf8"));
const readIf = (file) => (fs.existsSync(file) ? fs.readFileSync(file, "utf8") : null);

// Playing ---------------------------------------------------------------------------------------------------------------

// Plays the scenes that have changed; the same scene in the same game always goes the same way.
async function record(scenes) {
	execFileSync("bash", ["tools/test_place.sh", "--real"], { cwd: projectRoot, stdio: "inherit" });
	const game = digest(
		...["build/real_place.json", "tools/render/film/film.luau", "tools/render/film/flight.luau", "sim/lib/shot.luau"].map((file) => fs.readFileSync(path.join(projectRoot, file))),
		...fs.readdirSync(path.join(projectRoot, "assets/art/index")).map((file) => fs.readFileSync(path.join(projectRoot, "assets/art/index", file))),
	);
	for (const scene of scenes) {
		const script = `tools/render/film/scenes/${scene}.luau`;
		const key = digest(game, fs.readFileSync(path.join(projectRoot, script)));
		if (readIf(inWork(scene, "key")) === key) continue;
		fs.mkdirSync(inWork(scene), { recursive: true });
		const start = Date.now();
		const { stdout } = await run("rosim", [script, scene], { cwd: projectRoot, maxBuffer: 1 << 26 });
		if (stdout) console.log(stdout.trim());
		fs.writeFileSync(inWork(scene, "key"), key);
		console.log(`${scene}: played in ${((Date.now() - start) / 1000).toFixed(0)} s`);
	}
}

// Every cut of the film: where it begins and ends in pictures, what goes over it, and which recordings it is made of.
function timeline() {
	let beat = 0;
	return FILM.map((entry) => {
		const cuts = readJson(inWork(entry.scene, "cuts.json"));
		const takes = cuts.filter((cut) => cut.name === entry.cut || (entry.screens && Object.values(entry.screens).includes(cut.name)));
		if (!takes.length) throw new Error(`scene ${entry.scene} has no cut ${entry.cut}`);
		const beats = entry.beats ?? takes[0].beats;
		if (beats > takes[0].beats) throw new Error(`${entry.cut} is only ${takes[0].beats} beats long`);
		const [first, last] = [beat, (beat += beats)].map((b) => Math.round(b * BEAT * FPS));
		return { ...entry, takes, first, last, start: first / FPS, id: entry.cut };
	});
}

// Drawing ---------------------------------------------------------------------------------------------------------------

const numbered = (folder, kind, n, ending) => path.join(folder, `${kind}${String(n).padStart(4, "0")}.${ending}`);

// Changes with everything that decides how a recording looks: the art, the pictures and the renderer itself.
function artKey() {
	const files = ["assets/art", "assets/textures", "assets/images", "tools/render/lib", "tools/render/web"].flatMap((folder) =>
		fs.readdirSync(path.join(projectRoot, folder), { recursive: true }).map((file) => path.join(projectRoot, folder, file)),
	);
	const hash = crypto.createHash("sha1").update(fs.readFileSync(path.join(projectRoot, "assets/looks.json")));
	for (const file of files.sort()) if (fs.statSync(file).isFile()) hash.update(fs.readFileSync(file));
	return hash.digest("hex");
}

// One job per recording: which of its pictures are needed at what size.
function plan(cuts, options) {
	const step = options.draft ? 2 : 1;
	const art = artKey();
	return cuts.flatMap((cut) =>
		cut.takes.map((take) => {
			const screen = cut.screens && Object.entries(cut.screens).find(([, name]) => name === take.name)[0];
			const share = options.draft ? 0.5 : 1;
			const even = (value) => 2 * Math.round((value * share) / 2);
			const size = screen ? { width: even(SCREENS[screen][2]), height: even(SCREENS[screen][3]) } : { width: 1280 * share, height: 720 * share };
			const pictures = [];
			for (let at = Math.ceil(cut.first / step) * step; at < cut.last; at += step) pictures.push(at - cut.first);
			const folder = inWork(options.draft ? "draft" : "full", take.name);
			return { file: inWork(cut.scene, `${take.name}.jsonl`), folder, pictures, size, screen, focus: take.focus, cut, art, name: take.name };
		}),
	);
}

// The small 3D windows of the interface, such as hats and balls on buttons. Same window, same picture.
async function drawWindows(studio, content, items, scale, known) {
	for (const item of items ?? []) {
		await drawWindows(studio, content, item.group?.children, scale, known);
		if (!item.scene || item.width < 1 || item.height < 1) continue;
		const size = { width: Math.round(item.width * scale), height: Math.round(item.height * scale) };
		const key = digest(JSON.stringify([item.scene, size]));
		if (!known.has(key)) known.set(key, (await studio.draw(viewportJob(content, item.scene, size).job)).toString("base64"));
		item.picture = known.get(key);
	}
}

async function drawTake(studio, content, work) {
	const { folder, pictures, size } = work;
	const stamp = digest(fs.readFileSync(work.file), work.art, JSON.stringify([size, pictures.length]));
	if (readIf(path.join(folder, "stamp")) !== stamp) {
		fs.rmSync(folder, { recursive: true, force: true });
		fs.mkdirSync(folder, { recursive: true });
		fs.writeFileSync(path.join(folder, "stamp"), stamp);
	}
	const left = pictures.map((at, n) => ({ at, n })).filter(({ n }) => !fs.existsSync(numbered(folder, "world", n, "jpg")));
	if (!left.length) return 0;
	const take = new Take(content, work.file, { focus: work.focus });
	if (take.missing.length) console.log(`${work.name}: not in assets/art: ${take.missing.slice(0, 6).join(", ")}`);
	const guis = take.lines[0].gui;
	const points = guis?.viewport;
	const scale = points && size.width / points.width;
	if (guis) {
		const known = new Map();
		for (const { at } of left) for (const layer of take.lines[at].gui.layers) await drawWindows(studio, content, layer.items, scale, known);
	}
	await studio.openFilm(take.opening());
	const tab = guis && (await GuiTab.open(studio.browser, points, scale));
	let last = {};
	for (const { at, n } of left) {
		if (tab) {
			const { gui } = take.lines[at];
			const text = JSON.stringify(gui.layers);
			if (last.text !== text) last = { text, picture: await tab.draw(gui) };
			fs.writeFileSync(numbered(folder, "gui", n, "png"), last.picture);
		}
		// The world comes last: a picture counts as done when it is there.
		const file = numbered(folder, "world", n, "jpg");
		fs.writeFileSync(`${file}.part`, await studio.drawFilm(take.picture(at, size), 0.95));
		fs.renameSync(`${file}.part`, file);
	}
	await tab?.page.close();
	return left.length;
}

async function draw(jobs, count) {
	const content = new Content();
	const queue = [...jobs].sort((a, b) => b.pictures.length * b.size.width - a.pictures.length * a.size.width);
	const worker = async () => {
		let studio = null;
		try {
			for (let work = queue.shift(); work; work = queue.shift()) {
				const start = Date.now();
				studio ??= await Studio.open();
				const drawn = await drawTake(studio, content, work);
				if (drawn) console.log(`${work.name}: ${drawn} pictures, ${((Date.now() - start) / drawn / 1000).toFixed(2)} s each`);
			}
		} finally {
			await studio?.close();
		}
	};
	await Promise.all(Array.from({ length: Math.min(count, jobs.length) }, worker));
}

// Cutting ---------------------------------------------------------------------------------------------------------------

const ffmpeg = (...words) => run("ffmpeg", ["-hide_banner", "-loglevel", "error", "-y", ...words.map(String)], { maxBuffer: 1 << 26 });

// Captions, devices and the title of one cut as transparent pictures.
async function drawWords(browser, cut, works, options) {
	if (!cut.caption && !cut.title && !cut.screens) return null;
	const folder = inWork(options.draft ? "draft" : "full", `${cut.id}_words`);
	fs.rmSync(folder, { recursive: true, force: true });
	fs.mkdirSync(folder, { recursive: true });
	const tab = await GuiTab.open(browser, POINTS, options.draft ? 0.5 : 1);
	await tab.addFonts([await fontFaceCss("FredokaOne", 400, false)]);
	let last = {};
	for (const [n, at] of works[0].pictures.entries()) {
		const t = at / FPS;
		const body = (cut.screens ? devices() : "") + (cut.caption ? caption(cut.caption, t) : "") + (cut.title ? title(cut.title, t) : "");
		if (last.body !== body) last = { body, picture: await tab.drawBody(body) };
		fs.writeFileSync(numbered(folder, "words", n, "png"), last.picture);
	}
	await tab.page.close();
	return folder;
}

async function assemble(browser, cut, works, options) {
	const rate = options.draft ? 15 : 30;
	const share = options.draft ? 0.5 : 1;
	const inputs = [];
	const add = (file) => inputs.push("-framerate", rate, "-i", file) && inputs.length / 4 - 1;
	const steps = [];
	const layered = (work) => {
		const world = add(path.join(work.folder, "world%04d.jpg"));
		if (!fs.existsSync(numbered(work.folder, "gui", 0, "png"))) return `[${world}:v]format=gbrp`;
		const gui = add(path.join(work.folder, "gui%04d.png"));
		// Fractions of points can make the interface a pixel larger than the world.
		steps.push(`[${gui}:v]scale=${work.size.width}:${work.size.height}[g${gui}]`);
		return `[${world}:v][g${gui}]overlay=format=gbrp`;
	};
	let now;
	if (cut.screens) {
		steps.push(`gradients=s=${1280 * share}x${720 * share}:r=${rate}:c0=0x7fd0f5:c1=0x5b6ee8:x0=0:y0=0:x1=${1280 * share}:y1=${720 * share}:speed=0.00001,format=gbrp[ground]`);
		now = "ground";
		works.forEach((work, i) => {
			const [x, y] = SCREENS[work.screen];
			steps.push(`${layered(work)}[s${i}]`, `[${now}][s${i}]overlay=${Math.round(x * share)}:${Math.round(y * share)}:format=gbrp:shortest=1[d${i}]`);
			now = `d${i}`;
		});
	} else {
		steps.push(`${layered(works[0])}[whole]`);
		now = "whole";
	}
	const over = await drawWords(browser, cut, works, options);
	if (over) {
		const n = add(path.join(over, "words%04d.png"));
		steps.push(`[${now}][${n}:v]overlay=format=gbrp:shortest=1[done]`);
		now = "done";
	}
	const file = inWork(options.draft ? "draft" : "full", `${cut.id}.mkv`);
	await ffmpeg(...inputs, "-filter_complex", steps.join(";"), "-map", `[${now}]`, "-frames:v", works[0].pictures.length, "-c:v", "libx264rgb", "-crf", 6, "-preset", "ultrafast", file);
	return file;
}

async function cutFilm(cuts, jobs, options) {
	const kind = options.draft ? "draft" : "full";
	const studio = await Studio.open();
	const files = [];
	try {
		for (const cut of cuts) files.push(await assemble(studio.browser, cut, jobs.filter((work) => work.cut === cut), options));
	} finally {
		await studio.close();
	}
	const list = inWork(`${kind}.txt`);
	fs.writeFileSync(list, files.map((file) => `file '${file}'`).join("\n"));
	const sound = inWork("sound.wav");
	await mixSound(cuts, sound);
	const film = options.draft ? inWork("draft.mp4") : path.join(projectRoot, "promo/trailer.mp4");
	fs.mkdirSync(path.dirname(film), { recursive: true });
	const picture = [
		"-f", "concat", "-safe", 0, "-i", list, "-i", sound,
		"-vf", "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
		"-c:v", "libx264", "-maxrate", "4.5M", "-bufsize", "9M", "-profile:v", "high", "-g", 120,
	];
	const file = ["-c:a", "aac", "-b:a", "160k", "-ar", 48000, "-movflags", "+faststart", "-shortest", film];
	if (options.draft) {
		await ffmpeg(...picture, "-crf", 20, "-preset", "fast", ...file);
	} else {
		// Two runs, so that the film stays below 10 MB: that is what chats let everybody send to friends.
		const rate = ["-b:v", "2380k", "-preset", "slower", "-passlogfile", inWork("passes")];
		await ffmpeg(...picture, ...rate, "-pass", 1, "-an", "-f", "null", "/dev/null");
		await ffmpeg(...picture, ...rate, "-pass", 2, ...file);
	}
	const gif = options.draft ? inWork("draft.gif") : path.join(projectRoot, "docs/pictures/play.gif");
	fs.mkdirSync(path.dirname(gif), { recursive: true });
	const from = cuts.find((cut) => cut.id === GIF.from).start;
	await ffmpeg("-f", "concat", "-safe", 0, "-ss", from, "-t", GIF.seconds, "-i", list, "-filter_complex",
		`fps=${GIF.fps},scale=480:-2:flags=lanczos,split[a][b];[a]palettegen=max_colors=${GIF.colors}:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle`, gif);
	for (const made of [film, gif]) console.log(`${path.relative(projectRoot, made)}  ${(fs.statSync(made).size / 1e6).toFixed(1)} MB`);
}

// One large picture out of the film.
async function still(cuts, wish, bare) {
	const [name, seconds] = wish.split(":");
	const cut = cuts.find((c) => c.takes.some((take) => take.name === name));
	if (!cut) throw new UsageError(`there is no cut ${name}`);
	const content = new Content();
	const take = new Take(content, inWork(cut.scene, `${name}.jsonl`), { focus: cut.takes.find((t) => t.name === name).focus });
	const line = Math.min(take.length - 1, Math.round(Number(seconds) * FPS));
	const size = { width: 1920, height: 1080 };
	const studio = await Studio.open();
	try {
		const { gui } = take.lines[line];
		const scale = gui && size.width / gui.viewport.width;
		if (gui && !bare) for (const layer of gui.layers) await drawWindows(studio, content, layer.items, scale, new Map());
		await studio.openFilm(take.opening());
		const base = inWork(`${name}_${seconds}`);
		fs.writeFileSync(`${base}.jpg`, await studio.drawFilm(take.picture(line, size), 0.98));
		const over = [];
		if (gui && !bare) {
			const tab = await GuiTab.open(studio.browser, gui.viewport, scale);
			fs.writeFileSync(`${base}_gui.png`, await tab.draw(gui));
			over.push("-i", `${base}_gui.png`, "-filter_complex", "[0:v][1:v]overlay=format=gbrp");
		}
		await ffmpeg("-i", `${base}.jpg`, ...over, `${base}.png`);
		console.log(`${base}.png`);
	} finally {
		await studio.close();
	}
}

async function main() {
	const kinds = { draft: "flag", scene: "text", "cut-only": "flag", jobs: "number", still: "text", bare: "flag", help: "flag" };
	const { options, words } = parseArguments(process.argv.slice(2), kinds);
	if (options.help || words.length) throw new UsageError(HELP);
	if (options.scene && !SCENES.includes(options.scene)) throw new UsageError(`there is no scene ${options.scene}\n${HELP}`);
	if (!options["cut-only"] && !options.still) await record(options.scene ? [options.scene] : SCENES);
	const cuts = options.scene ? null : timeline();
	if (options.still) return still(cuts, options.still, options.bare);
	const wanted = cuts ?? sceneCuts(options.scene);
	const jobs = plan(wanted, options);
	if (!options["cut-only"]) await draw(jobs, options.jobs ?? 1);
	if (cuts) await cutFilm(cuts, jobs, options);
}

// A scene alone: its cuts one after the other, as if the film began with them.
function sceneCuts(scene) {
	return FILM.filter((entry) => entry.scene === scene).map((entry) => {
		const takes = readJson(inWork(scene, "cuts.json")).filter((cut) => cut.name === entry.cut || Object.values(entry.screens ?? {}).includes(cut.name));
		return { ...entry, id: entry.cut, takes, first: 0, last: Math.round((entry.beats ?? takes[0].beats) * BEAT * FPS), start: 0 };
	});
}

main().catch((error) => {
	console.error(error instanceof UsageError ? error.message : error);
	process.exit(1);
});
