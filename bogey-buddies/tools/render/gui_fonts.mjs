// Free stand-ins for the fonts that ship with Roblox, for measuring text and for drawing interface screenshots.
// Where the client uses a free font (Montserrat, Fredoka One, Nunito...) this is the same typeface; Builder Sans, Builder Mono
// and a few others are not free and get a similar face. Files come from npm (@fontsource/*) on first use and are kept in
// build/gui-fonts, they are never part of the game.
//
//   node tools/render/gui_fonts.mjs     measures every face and rewrites sim/data/fonts.json

import { execFile } from "node:child_process";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

const run = promisify(execFile);
const here = path.dirname(fileURLToPath(import.meta.url));
const projectRoot = path.resolve(here, "../..");
const cacheFolder = path.join(projectRoot, "build/gui-fonts");
const tablePath = path.join(projectRoot, "sim/data/fonts.json");

// Key: the name in "rbxasset://fonts/families/<name>.json".
// lineHeight is only given where the real font is not free: its height in em is known from the platform's own interface code.
export const families = {
	AccanthisADFStd: { source: "eb-garamond@6.0.1", weights: [400] },
	AmaticSC: { source: "amatic-sc@6.0.1", weights: [400, 700] },
	Arimo: { source: "arimo@6.0.1", weights: [400, 700], italic: true },
	Balthazar: { source: "balthazar@6.0.0", weights: [400] },
	Bangers: { source: "bangers@6.0.1", weights: [400] },
	BuilderExtended: { source: "unbounded@6.0.1", weights: [400, 600, 700], ascent: 0.98, descent: 0.28 },
	BuilderMono: { source: "jetbrains-mono@6.0.1", weights: [300, 400, 700], ascent: 0.98, descent: 0.28 },
	BuilderSans: { source: "figtree@6.0.0", weights: [400, 500, 700, 800], ascent: 0.98, descent: 0.28 },
	ComicNeueAngular: { source: "comic-neue@6.0.0", weights: [400, 700] },
	Creepster: { source: "creepster@6.0.0", weights: [400] },
	DenkOne: { source: "denk-one@6.0.1", weights: [400] },
	Fondamento: { source: "fondamento@6.0.0", weights: [400], italic: true },
	FredokaOne: { source: "fredoka-one@6.0.1", weights: [400] },
	GrenzeGotisch: { source: "grenze-gotisch@6.0.1", weights: [400, 700] },
	HighwayGothic: { source: "overpass@6.0.1", weights: [600] },
	Inconsolata: { source: "inconsolata@6.0.1", weights: [400, 700] },
	IndieFlower: { source: "indie-flower@6.0.1", weights: [400] },
	JosefinSans: { source: "josefin-sans@6.0.1", weights: [400, 700] },
	Jura: { source: "jura@6.0.1", weights: [400, 700] },
	Kalam: { source: "kalam@6.0.0", weights: [400, 700] },
	LuckiestGuy: { source: "luckiest-guy@6.0.0", weights: [400] },
	Merriweather: { source: "merriweather@6.0.1", weights: [400, 700], italic: true },
	Michroma: { source: "michroma@6.0.1", weights: [400] },
	Montserrat: { source: "montserrat@6.0.1", weights: [400, 500, 600, 700, 800, 900], italic: true },
	Nunito: { source: "nunito@6.0.1", weights: [400, 600, 700, 800, 900] },
	Oswald: { source: "oswald@6.0.1", weights: [400, 700] },
	PatrickHand: { source: "patrick-hand@6.0.1", weights: [400] },
	PermanentMarker: { source: "permanent-marker@6.0.0", weights: [400] },
	PressStart2P: { source: "press-start-2p@6.0.0", weights: [400] },
	Roboto: { source: "roboto@6.0.1", weights: [400, 500, 700, 900], italic: true },
	RobotoCondensed: { source: "roboto-condensed@6.0.1", weights: [400, 700] },
	RobotoMono: { source: "roboto-mono@6.0.1", weights: [400, 700] },
	Sarpanch: { source: "sarpanch@6.0.0", weights: [400, 700, 900] },
	SourceSansPro: { source: "source-sans-pro@6.0.2", weights: [300, 400, 600, 700], italic: true },
	SpecialElite: { source: "special-elite@6.0.0", weights: [400] },
	TitilliumWeb: { source: "titillium-web@6.0.0", weights: [400, 700] },
	Ubuntu: { source: "ubuntu@6.0.0", weights: [400, 700], italic: true },
	Zekton: { source: "oxanium@6.0.0", weights: [400] },
};

export function hasFace(familyName, weight, italic) {
	const family = families[familyName];
	return family !== undefined && family.weights.includes(weight) && (!italic || family.italic === true);
}

const pendingPackages = new Map();

// Downloads one npm package (no install scripts run) and unpacks only the Latin font files and the licence.
async function ensurePackage(source) {
	const folder = path.join(cacheFolder, source);
	if (fs.existsSync(path.join(folder, "package/files"))) {
		return folder;
	}
	const work = `${folder}.partial-${process.pid}`;
	fs.rmSync(work, { recursive: true, force: true });
	fs.mkdirSync(work, { recursive: true });
	try {
		const { stdout } = await run("npm", ["pack", `@fontsource/${source}`, "--silent"], { cwd: work });
		const archive = stdout.trim().split("\n").pop();
		const wanted = ["package/files/*-latin-*.woff2", "package/LICENSE"];
		await run("tar", ["-xzf", archive, "--wildcards", ...wanted], { cwd: work });
		fs.rmSync(path.join(work, archive));
		fs.rmSync(folder, { recursive: true, force: true });
		fs.renameSync(work, folder);
	} catch (problem) {
		fs.rmSync(work, { recursive: true, force: true });
		throw new Error(`font package @fontsource/${source} could not be fetched: ${problem.message}`);
	}
	return folder;
}

// CSS @font-face rules (with the font data inside) for one face.
export async function fontFaceCss(familyName, weight, italic) {
	const { source } = families[familyName];
	if (!pendingPackages.has(source)) {
		pendingPackages.set(source, ensurePackage(source));
	}
	const folder = path.join(await pendingPackages.get(source), "package/files");
	const packageName = source.split("@")[0];
	const style = italic ? "italic" : "normal";
	const rules = [];
	for (const [subset, range] of [
		["latin-ext", "U+100-2BA, U+2BD-2C5, U+2C7-2CC, U+2CE-2D7, U+2DD-2FF, U+1E00-1EFF, U+20A0-20AB, U+20AD-20C0"],
		["latin", "U+0-FF, U+131, U+152-153, U+2BB-2BC, U+2C6, U+2DA, U+2DC, U+2000-206F, U+20AC, U+2122, U+2190-2193, U+2212"],
	]) {
		const file = path.join(folder, `${packageName}-${subset}-${weight}-${style}.woff2`);
		if (fs.existsSync(file)) {
			const data = fs.readFileSync(file).toString("base64");
			rules.push(
				`@font-face{font-family:"${familyName}";font-weight:${weight};font-style:${style};unicode-range:${range};` +
					`src:url(data:font/woff2;base64,${data}) format("woff2")}`,
			);
		}
	}
	return rules.join("\n");
}

function measuredCharacters() {
	const codes = [];
	const addRange = (first, last) => {
		for (let code = first; code <= last; code++) {
			codes.push(code);
		}
	};
	addRange(0x20, 0x7e);
	addRange(0xa0, 0x17f);
	codes.push(0x2013, 0x2014, 0x2018, 0x2019, 0x201a, 0x201c, 0x201d, 0x201e, 0x2022, 0x2026, 0x2039, 0x203a, 0x20ac, 0x2122, 0x2212);
	return codes;
}

async function exportTable() {
	const { chromium } = createRequire(import.meta.url)("playwright");
	const faces = [];
	for (const [family, { weights, italic }] of Object.entries(families)) {
		for (const weight of weights) {
			faces.push({ family, weight, italic: false });
			if (italic) {
				faces.push({ family, weight, italic: true });
			}
		}
	}
	const css = [];
	for (const face of faces) {
		css.push(await fontFaceCss(face.family, face.weight, face.italic));
	}
	const codes = measuredCharacters();
	const browser = await chromium.launch();
	const page = await browser.newPage();
	await page.setContent(`<style>${css.join("\n")}</style><canvas></canvas>`);
	const measured = await page.evaluate(
		async ({ faces, codes }) => {
			const context = document.querySelector("canvas").getContext("2d");
			const text = String.fromCodePoint(...codes);
			const results = [];
			for (const face of faces) {
				const font = `${face.italic ? "italic" : "normal"} ${face.weight} 1000px "${face.family}"`;
				const loaded = await document.fonts.load(font, text);
				if (loaded.length === 0) {
					throw new Error(`no font data for ${font}`);
				}
				context.font = `${font}, "Arimo"`;
				context.fontKerning = "none";
				const line = context.measureText("Hg");
				results.push({
					ascent: line.fontBoundingBoxAscent,
					descent: line.fontBoundingBoxDescent,
					widths: codes.map((code) => Math.round(context.measureText(String.fromCodePoint(code)).width)),
				});
			}
			return results;
		},
		{ faces, codes },
	);
	await browser.close();

	const table = { characters: String.fromCodePoint(...codes), families: {} };
	faces.forEach((face, index) => {
		const { source, ascent, descent } = families[face.family];
		const result = measured[index];
		const entry = (table.families[face.family] ??= {
			source: `@fontsource/${source}`,
			ascent: ascent !== undefined ? ascent * 1000 : result.ascent,
			descent: descent !== undefined ? descent * 1000 : result.descent,
			normal: {},
		});
		const style = face.italic ? "italic" : "normal";
		entry[style] ??= {};
		entry[style][face.weight] = result.widths;
	});
	const lines = Object.entries(table.families).map(([name, entry]) => `${JSON.stringify(name)}:${JSON.stringify(entry)}`);
	fs.writeFileSync(
		tablePath,
		`{"characters":${JSON.stringify(table.characters)},\n"families":{\n${lines.join(",\n")}\n}}\n`,
	);
	console.log(`${faces.length} faces, ${codes.length} characters each, ${fs.statSync(tablePath).size} bytes: ${tablePath}`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
	await exportTable();
}
