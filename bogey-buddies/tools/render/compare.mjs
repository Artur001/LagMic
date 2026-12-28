// Two pictures side by side, for before and after: node tools/render/compare.mjs a.png b.png [--out file.png] [--difference]
// --difference adds a third picture that is black where both are the same.

import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import process from "node:process";

import { parseArguments } from "./lib/cli.mjs";

const { options, words } = parseArguments(process.argv.slice(2), { out: "text", difference: "flag" });
if (words.length < 2) {
	console.error("usage: node tools/render/compare.mjs a.png b.png [more.png ...] [--out file.png] [--difference]");
	process.exit(2);
}
const source = (file) => `data:image/png;base64,${fs.readFileSync(file).toString("base64")}`;
const card = (inner, label) => `<figure><figcaption>${label.replace(/[<&]/g, "_")}</figcaption>${inner}</figure>`;
const cards = words.map((file) => card(`<img src="${source(file)}">`, path.basename(file)));
if (options.difference) {
	const [a, b] = words.map(source);
	cards.push(card(`<div style="position:relative;filter:brightness(4);isolation:isolate"><img src="${a}"><img src="${b}" style="position:absolute;inset:0;mix-blend-mode:difference"></div>`, "difference x 4"));
}
const { chromium } = createRequire(import.meta.url)("playwright");
const browser = await chromium.launch();
try {
	const page = await browser.newPage({ viewport: { width: 100, height: 100 } });
	await page.setContent(`<style>*{margin:0}body{display:inline-flex;gap:6px;background:#1b1d22;color:#f3f4f6;font:600 13px system-ui}
		figcaption{height:22px;line-height:22px;padding-left:8px}img{display:block}</style>${cards.join("")}`);
	const out = path.resolve(options.out ?? "build/render/compare.png");
	fs.mkdirSync(path.dirname(out), { recursive: true });
	const size = await page.evaluate(() => ({ width: document.body.offsetWidth, height: document.body.offsetHeight }));
	await page.setViewportSize(size);
	await page.screenshot({ path: out });
	console.log(out);
} finally {
	await browser.close();
}
