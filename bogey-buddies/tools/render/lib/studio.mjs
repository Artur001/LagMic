// The browser in which pictures are drawn: Chromium with WebGL2 on the processor, one page, and a tiny file server for it.

import { createRequire } from "node:module";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { materialFolder } from "./materials.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const toolFolder = path.resolve(here, "..");
const { chromium } = createRequire(import.meta.url)("playwright");

const TYPES = { ".js": "text/javascript", ".mjs": "text/javascript", ".html": "text/html", ".json": "application/json", ".png": "image/png", ".jpg": "image/jpeg" };

// GET /web/... and /three/... are the page's own code, /file/<absolute path> is any content file the job refers to.
function serve() {
	const roots = { "/web/": path.join(toolFolder, "web"), "/lib/": here, "/three/": path.join(toolFolder, "node_modules/three") };
	const server = http.createServer((request, response) => {
		const url = decodeURIComponent(new URL(request.url, "http://localhost").pathname);
		let file = null;
		if (url.startsWith("/file/")) file = url.slice("/file".length);
		for (const [prefix, folder] of Object.entries(roots)) {
			if (url.startsWith(prefix)) file = path.join(folder, path.normalize(url.slice(prefix.length)));
		}
		if (!file || !fs.existsSync(file) || !fs.statSync(file).isFile()) {
			response.writeHead(404).end();
			return;
		}
		response.writeHead(200, { "content-type": TYPES[path.extname(file)] ?? "application/octet-stream", "cache-control": "no-store" });
		fs.createReadStream(file).pipe(response);
	});
	return new Promise((resolve) => server.listen(0, "127.0.0.1", () => resolve(server)));
}

export class Studio {
	static async open() {
		if (!fs.existsSync(path.join(toolFolder, "node_modules/three"))) {
			throw new Error("three.js is missing: run `npm install` in tools/render once");
		}
		const studio = new Studio();
		studio.server = await serve();
		studio.browser = await chromium.launch({
			args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--no-proxy-server"],
		});
		studio.page = await studio.browser.newPage();
		studio.problems = [];
		studio.page.on("console", (message) => {
			if (["error", "warning"].includes(message.type())) studio.problems.push(message.text());
			else if (process.env.RENDER_LOG) console.error(message.text());
		});
		studio.page.on("pageerror", (error) => studio.problems.push(String(error)));
		await studio.page.goto(`http://127.0.0.1:${studio.server.address().port}/web/index.html`);
		await studio.page.waitForFunction(() => window.ready === true, null, { timeout: 20000 }).catch(() => {
			throw new Error(`the drawing page did not start: ${studio.problems.join("\n")}`);
		});
		return studio;
	}

	// Draws a job (see web/main.js) and returns the picture as a PNG buffer.
	async draw(job) {
		this.problems.length = 0;
		const png = await this.page.evaluate((j) => window.draw(j), { ...job, materialFolder: materialFolder() });
		const serious = this.problems.filter((p) => !/GPU stall|swiftshader/i.test(p));
		if (serious.length) console.error(serious.slice(0, 8).join("\n"));
		return Buffer.from(png, "base64");
	}

	// Films: see openFilm and drawFilm in web/main.js. The picture is a JPEG buffer.
	async openFilm(job) {
		await this.page.evaluate((j) => window.openFilm(j), { ...job, materialFolder: materialFolder() });
	}

	async drawFilm(picture, quality) {
		this.problems.length = 0;
		const jpeg = await this.page.evaluate(([p, q]) => window.drawFilm(p, q), [picture, quality]);
		const serious = this.problems.filter((p) => !/GPU stall|swiftshader/i.test(p));
		if (serious.length) console.error(serious.slice(0, 8).join("\n"));
		return Buffer.from(jpeg, "base64");
	}

	async close() {
		await this.browser?.close();
		this.server?.close();
	}
}
