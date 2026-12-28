// Pictures of the running game. sim/lib/shot.luau writes build/shots/<name>.scene.json and .gui.json; this draws the world, puts the
// interface over it and saves build/shots/<name>.png. `node tools/render/shot.mjs --help`

import fs from "node:fs";
import path from "node:path";
import process from "node:process";

import { drawGui, usualScale } from "./gui.mjs";
import { parseArguments, UsageError } from "./lib/cli.mjs";
import { Content, projectRoot } from "./lib/content.mjs";
import { sceneJob, viewportJob } from "./lib/scene.mjs";
import { Studio } from "./lib/studio.mjs";

const FOLDER = path.join(projectRoot, "build/shots");
const HELP = `node tools/render/shot.mjs <name ...> [options]     names like Shot.take() got them, or paths without ending
  --world          without the interface
  --gui            the interface alone, on a plain background
  --scale <n>      pixels per point (default: 2 on phones, otherwise 1)
  --no-topbar      without the platform's own buttons
  --assets <dir>   content from here instead of assets/`;

// Small 3D windows in the interface: each gets its picture, except those that are cut off anyway.
async function drawViewports(studio, content, items, scale, missing) {
	for (const item of items ?? []) {
		await drawViewports(studio, content, item.group?.children, scale, missing);
		const { scene, clip } = item;
		const hidden = clip && ((clip.right ?? 1e9) <= item.x || (clip.left ?? -1e9) >= item.x + item.width || (clip.bottom ?? 1e9) <= item.y || (clip.top ?? -1e9) >= item.y + item.height);
		if (!scene || hidden || item.width < 1 || item.height < 1) continue;
		const planned = viewportJob(content, scene, { width: Math.round(item.width * scale), height: Math.round(item.height * scale) });
		missing.push(...planned.missing);
		item.picture = (await studio.draw(planned.job)).toString("base64");
	}
}

async function drawShot(studio, content, base, options) {
	const read = (ending) => {
		const file = `${base}.${ending}.json`;
		if (!fs.existsSync(file)) throw new UsageError(`${file} does not exist: Shot.take(client, "${path.basename(base)}") writes it`);
		return JSON.parse(fs.readFileSync(file, "utf8"));
	};
	const scene = read("scene");
	const gui = options.world ? null : read("gui");
	const [width, height] = scene.camera.viewport;
	const scale = options.scale ?? usualScale({ width, height });
	let picture;
	let missing = [];
	if (!options.gui) {
		const planned = sceneJob(content, scene, { width: Math.round(width * scale), height: Math.round(height * scale) });
		missing = planned.missing;
		picture = await studio.draw(planned.job);
	}
	if (gui) {
		for (const layer of gui.layers) await drawViewports(studio, content, layer.items, scale, missing);
		const world = `${base}.world.png`;
		if (picture) fs.writeFileSync(world, picture);
		picture = await drawGui(studio.browser, gui, { scale, topbar: !options["no-topbar"], backdrop: picture && world });
		fs.rmSync(world, { force: true });
	}
	fs.writeFileSync(`${base}.png`, picture);
	return [...new Set(missing)];
}

async function main() {
	const kinds = { world: "flag", gui: "flag", scale: "number", "no-topbar": "flag", assets: "text", help: "flag" };
	const { options, words } = parseArguments(process.argv.slice(2), kinds);
	if (options.help || !words.length) throw new UsageError(HELP);
	const content = new Content(options.assets);
	const studio = await Studio.open();
	try {
		for (const word of words) {
			const start = Date.now();
			const name = word.replace(/\.(scene|gui)?\.?(json|png)$/, "");
			const base = name.includes("/") ? path.resolve(name) : path.join(FOLDER, name);
			const missing = await drawShot(studio, content, base, options);
			if (missing.length) console.log(`meshes that are not in assets/art: ${missing.slice(0, 8).join(", ")}`);
			console.log(`${base}.png  ${((Date.now() - start) / 1000).toFixed(1)} s`);
		}
	} finally {
		await studio.close();
	}
}

main().catch((error) => {
	console.error(error instanceof UsageError ? error.message : error);
	process.exit(1);
});
