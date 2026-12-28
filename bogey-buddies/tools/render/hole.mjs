// Pictures of a hole, a prop or the clubhouse. `node tools/render/hole.mjs --help` lists the options, README.md explains them.

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";

import { parseArguments, parseSize, UsageError } from "./lib/cli.mjs";
import { Content, projectRoot } from "./lib/content.mjs";
import { buildJob, moodOf } from "./lib/jobs.mjs";
import * as M from "./lib/matrix.mjs";
import { OVERLAY_NAMES, overlayFor } from "./lib/overlay.mjs";
import { Studio } from "./lib/studio.mjs";
import { addStudioFloor, boundsOfWorld, propView, STUDIO_LIGHT } from "./lib/shelf.mjs";
import { viewsFor, VIEW_NAMES } from "./lib/views.mjs";
import { frameOn, WorldBuilder } from "./lib/world.mjs";

const HELP = `node tools/render/hole.mjs <hole | hole.json | prop | clubhouse> [options]
  --version mesh|parts     sculpted meshes and own textures, or plain Roblox parts (default: mesh)
  --view <name>            ${VIEW_NAMES.join(" | ")} | orbit:<yaw>,<pitch>,<distance> | "x,y,z>x,y,z" (add @45 for another field of view)
                           props: front | right | back | left | above | orbit:... (yaw 0 = the front); several with ;
  --all-views              one contact sheet with every view
  --time <seconds>         moment at which moving things are shown (default 0)
  --size 1280x720          size of one view
  --overlay <names>        ${OVERLAY_NAMES.join(",")}: what the physics sees, over the picture
  --ball x,y,z             where the own ball lies (default: on the tee)
  --course <id|file.json>  light and colours of another course
  --assets <folder>        read content from here instead of assets/
  --out <file.png>         default: build/render/<name>.png`;

const OPTIONS = {
	version: "text", view: "text", "all-views": "flag", time: "number", size: "text", overlay: "list", ball: "list", course: "text",
	assets: "text", out: "text", help: "flag",
};

function loadSubject(content, name) {
	const file = name.endsWith(".json") ? name : null;
	const found = file ? content.openHole(content.read(path.resolve(file))) : content.hole(name) ?? content.prop(name);
	if (!found) {
		const known = [...content.names("holes"), ...content.names("props")];
		throw new UsageError(`there is no hole or prop called "${name}" in ${content.folder}${known.length ? ` (known: ${known.join(", ")})` : ""}`);
	}
	return found;
}

// The light of the clubhouse is not in assets/ but in the game's own code.
function evening() {
	return JSON.parse(execFileSync("rosim", ["tools/render/lib/evening.luau"], { cwd: projectRoot, encoding: "utf8" }));
}

export function planPicture(argv) {
	const { options, words } = parseArguments(argv, OPTIONS);
	if (options.help || words.length !== 1) throw new UsageError(HELP);
	const content = new Content(options.assets);
	const subject = loadSubject(content, words[0]);
	const version = options.version ?? "mesh";
	if (!["mesh", "parts"].includes(version)) throw new UsageError(`--version is mesh or parts, got "${version}"`);
	const [width, height] = parseSize(options.size);
	const time = options.time ?? 0;
	const isHole = Boolean(subject.art);
	const course = options.course ? (options.course.endsWith(".json") ? content.read(path.resolve(options.course)) : content.course(options.course)) : subject.course === "clubhouse" ? evening() : content.course(subject.course);
	const builder = new WorldBuilder(content, { version, time });
	const ball = options.ball?.map(Number);

	let names;
	let bounds;
	if (isHole) {
		builder.hole(subject);
		builder.furniture(subject, course, { ball });
		names = options["all-views"] ? VIEW_NAMES.filter((v) => (v === "gallery" ? subject.gallery : v === "flyover" ? subject.flyover?.length : v === "tee" || v === "cup" ? subject.physics : true)) : (options.view ?? (subject.physics ? "tee" : "orbit:30,25,0")).split(";");
	} else {
		builder.propDocument(subject, M.IDENTITY, {});
		bounds = boundsOfWorld(content, builder.world);
		addStudioFloor(builder.world, bounds);
		names = options["all-views"] ? ["front", "right", "back", "above"] : (options.view ?? "front").split(";");
	}
	const views = names.flatMap((name) => (isHole ? viewsFor(name, subject, width / height) : propView(name, bounds, width / height)));
	const single = views.length === 1;
	const wrong = (options.overlay ?? []).find((name) => !OVERLAY_NAMES.includes(name));
	if (wrong) throw new UsageError(`unknown overlay "${wrong}" (known: ${OVERLAY_NAMES.join(", ")})`);
	const overlay = options.overlay && isHole ? overlayFor(subject, options.overlay, frameOn, time) : undefined;
	const stage = { world: builder.world, overlay, views: views.map((v) => ({ ...v, width, height, label: single ? undefined : v.label })) };
	// Whoever sees plain parts has not imported the pictures of the sky either.
	const { lighting = isHole ? undefined : STUDIO_LIGHT, skyPictures } = moodOf(content, course, version === "mesh");
	const job = buildJob(content, [stage], { lighting, terrainColors: course?.terrainColors, skyPictures, time });
	const out = path.resolve(options.out ?? `build/render/${subject.id ?? subject.name}.png`);
	return { job, out, missing: builder.world.missing };
}

async function main() {
	const start = Date.now();
	const plan = planPicture(process.argv.slice(2));
	const studio = await Studio.open();
	try {
		const png = await studio.draw(plan.job);
		fs.mkdirSync(path.dirname(plan.out), { recursive: true });
		fs.writeFileSync(plan.out, png);
	} finally {
		await studio.close();
	}
	const missing = [...new Set(plan.missing)];
	if (missing.length) console.log(`not built yet, shown as parts or left out: ${missing.slice(0, 12).join(", ")}${missing.length > 12 ? ` and ${missing.length - 12} more` : ""}`);
	console.log(`${plan.out}  ${((Date.now() - start) / 1000).toFixed(1)} s`);
}

if (process.argv[1] && import.meta.url.endsWith(path.basename(process.argv[1]))) {
	main().catch((error) => {
		console.error(error instanceof UsageError ? error.message : error);
		process.exit(1);
	});
}
