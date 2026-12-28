// Pictures of a hole, a prop or the clubhouse. `node tools/render/hole.mjs --help` lists the options, README.md explains them.

import fs from "node:fs";
import path from "node:path";
import process from "node:process";

import { parseArguments, parseSize, UsageError } from "./lib/cli.mjs";
import { Content } from "./lib/content.mjs";
import { buildJob } from "./lib/jobs.mjs";
import * as M from "./lib/matrix.mjs";
import { Studio } from "./lib/studio.mjs";
import { addStudioFloor, propView, STUDIO_LIGHT } from "./lib/shelf.mjs";
import { viewsFor, VIEW_NAMES } from "./lib/views.mjs";
import { WorldBuilder } from "./lib/world.mjs";

const HELP = `node tools/render/hole.mjs <hole | hole.json | prop | clubhouse> [options]
  --version mesh|parts     sculpted meshes and own textures, or plain Roblox parts (default: mesh)
  --view <name>            ${VIEW_NAMES.join(" | ")} | orbit:<yaw>,<pitch>,<distance> | "x,y,z>x,y,z"
                           props: front | right | back | left | above | orbit:... (yaw 0 = the front); several with ;
  --all-views              one contact sheet with every view
  --time <seconds>         moment at which moving things are shown (default 0)
  --size 1280x720          size of one view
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
	const found = file ? content.read(path.resolve(file)) : content.hole(name) ?? content.prop(name);
	if (!found) {
		const known = [...content.names("holes"), ...content.names("props")];
		throw new UsageError(`there is no hole or prop called "${name}" in ${content.folder}${known.length ? ` (known: ${known.join(", ")})` : ""}`);
	}
	return found;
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
	const course = options.course ? (options.course.endsWith(".json") ? content.read(path.resolve(options.course)) : content.course(options.course)) : content.course(subject.course);
	const builder = new WorldBuilder(content, { version, time });
	const ball = options.ball?.map(Number);

	let names;
	if (isHole) {
		builder.hole(subject);
		builder.furniture(subject, course, { ball });
		names = options["all-views"] ? VIEW_NAMES.filter((v) => (v === "gallery" ? subject.gallery : v === "flyover" ? subject.flyover?.length : v === "tee" || v === "cup" ? subject.physics : true)) : (options.view ?? (subject.physics ? "tee" : "orbit:30,25,0")).split(";");
	} else {
		addStudioFloor(builder.world);
		builder.propDocument(subject, M.IDENTITY, {});
		names = options["all-views"] ? ["front", "right", "back", "above"] : (options.view ?? "front").split(";");
	}
	const views = names.flatMap((name) => (isHole ? viewsFor(name, subject, width / height) : propView(name, subject, width / height)));
	const single = views.length === 1;
	const stage = { world: builder.world, views: views.map((v) => ({ ...v, width, height, label: single ? undefined : v.label })) };
	const job = buildJob(content, [stage], { lighting: course?.lighting ?? (isHole ? undefined : STUDIO_LIGHT), terrainColors: course?.terrainColors, time });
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
