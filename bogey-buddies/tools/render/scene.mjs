// Draws only the 3D world of a dump of the running game: node tools/render/scene.mjs <file.scene.json> <out.png> [--size 1280x720]
// shot.mjs draws world and interface together and is what one usually wants.

import fs from "node:fs";
import path from "node:path";
import process from "node:process";

import { parseArguments, parseSize, UsageError } from "./lib/cli.mjs";
import { Content } from "./lib/content.mjs";
import { sceneJob } from "./lib/scene.mjs";
import { Studio } from "./lib/studio.mjs";

const { options, words } = parseArguments(process.argv.slice(2), { size: "text", assets: "text" });
if (words.length !== 2) {
	console.error("usage: node tools/render/scene.mjs <file.scene.json> <out.png> [--size 1280x720] [--assets folder]");
	process.exit(2);
}
let studio;
try {
	const [width, height] = parseSize(options.size, []);
	const { job } = sceneJob(new Content(options.assets), JSON.parse(fs.readFileSync(words[0], "utf8")), { width, height });
	studio = await Studio.open();
	fs.mkdirSync(path.dirname(path.resolve(words[1])), { recursive: true });
	fs.writeFileSync(words[1], await studio.draw(job));
	console.log(words[1]);
} catch (error) {
	console.error(error instanceof UsageError ? error.message : error);
	process.exitCode = 1;
} finally {
	await studio?.close();
}
