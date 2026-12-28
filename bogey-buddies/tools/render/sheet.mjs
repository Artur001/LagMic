// A contact sheet of props: sculpted version on the left, plain Roblox parts on the right, with sizes and counts.

import fs from "node:fs";
import path from "node:path";
import process from "node:process";

import { parseArguments, parseSize, UsageError } from "./lib/cli.mjs";
import { Content } from "./lib/content.mjs";
import { buildJob, moodOf } from "./lib/jobs.mjs";
import * as M from "./lib/matrix.mjs";
import { addStudioFloor, boundsOfWorld, propView, STUDIO_LIGHT } from "./lib/shelf.mjs";
import { Studio } from "./lib/studio.mjs";
import { WorldBuilder } from "./lib/world.mjs";

const HELP = `node tools/render/sheet.mjs <props... | --file core | --all> [options]
  --file <art file>        every prop with a mesh in this art file (core, clover, ...)
  --all                    every prop there is
  --size 260x260           size of one picture
  --columns <n>            props per row (default 4)
  --view <name>            front | right | back | left | above | orbit:<yaw>,<pitch>,<distance>
  --time <seconds>         moment at which moving things are shown
  --course <id>            light of a course instead of the studio
  --assets <folder>        read content from here instead of assets/
  --out <sheet.png>        default: build/render/sheet.png`;

const OPTIONS = { file: "text", all: "flag", size: "text", columns: "number", view: "text", time: "number", course: "text", assets: "text", out: "text", help: "flag" };

function chooseProps(content, options, words) {
	const names = content.names("props");
	if (options.all) return names;
	if (options.file) {
		const { meshes } = content.index;
		return names.filter((name) => content.prop(name).pieces.some((p) => p.mesh && meshes[p.mesh]?.file === options.file));
	}
	const matching = words.flatMap((word) => {
		const pattern = new RegExp(`^${word.replace(/[.+^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*")}$`);
		const found = names.filter((name) => pattern.test(name));
		if (!found.length) throw new UsageError(`there is no prop called "${word}" in ${content.folder}`);
		return found;
	});
	return [...new Set(matching)];
}

function countParts(prop) {
	return prop.pieces.reduce((sum, piece) => sum + (piece.parts?.length ?? 0), 0);
}

function countTriangles(content, prop) {
	return prop.pieces.reduce((sum, piece) => sum + (content.index.meshes[piece.mesh]?.tris ?? 0), 0);
}

async function main() {
	const start = Date.now();
	const { options, words } = parseArguments(process.argv.slice(2), OPTIONS);
	if (options.help || (!words.length && !options.all && !options.file)) throw new UsageError(HELP);
	const content = new Content(options.assets);
	const names = chooseProps(content, options, words);
	if (!names.length) throw new UsageError("no props match");
	const [width, height] = parseSize(options.size, [260, 260]);
	const mood = options.course ? moodOf(content, content.course(options.course)) : { lighting: STUDIO_LIGHT };

	const stages = [];
	for (const name of names) {
		const prop = content.prop(name);
		for (const version of ["mesh", "parts"]) {
			const builder = new WorldBuilder(content, { version, time: options.time ?? 0 });
			builder.propDocument(prop, M.IDENTITY, {});
			const bounds = boundsOfWorld(content, builder.world);
			const built = version === "parts" || builder.world.meshes.length > 0;
			const size = prop.size.map((v) => Math.round(v * 10) / 10).join(" x ");
			const label = version === "mesh" ? `${name}  ${built ? `${countTriangles(content, prop)} tris` : "(no mesh yet)"}` : `${size}  ${countParts(prop)} parts`;
			const [view] = propView(options.view ?? "front", bounds, width / height);
			addStudioFloor(builder.world, bounds);
			stages.push({ world: builder.world, views: [{ ...view, width, height, label }] });
		}
	}
	const columns = Math.min(options.columns ?? 4, names.length) * 2;
	const job = buildJob(content, stages, { ...mood, columns, time: options.time ?? 0 });
	const out = path.resolve(options.out ?? "build/render/sheet.png");
	const studio = await Studio.open();
	try {
		const png = await studio.draw(job);
		fs.mkdirSync(path.dirname(out), { recursive: true });
		fs.writeFileSync(out, png);
	} finally {
		await studio.close();
	}
	console.log(`${out}  ${names.length} props  ${((Date.now() - start) / 1000).toFixed(1)} s`);
}

main().catch((error) => {
	console.error(error instanceof UsageError ? error.message : error);
	process.exit(1);
});
