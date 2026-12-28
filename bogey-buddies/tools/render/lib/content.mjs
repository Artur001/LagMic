// Reads the generated files in assets/ (see docs/CONTENT_FORMAT.md).

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

export const projectRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../..");

export class Content {
	constructor(assets = "assets") {
		this.folder = path.resolve(projectRoot, assets);
		this.cache = new Map();
	}

	// The parsed file, or null when it does not exist (yet).
	read(relative) {
		const file = path.resolve(this.folder, relative);
		if (!this.cache.has(file)) {
			let value = null;
			if (fs.existsSync(file)) {
				try {
					value = JSON.parse(fs.readFileSync(file, "utf8"));
				} catch (error) {
					throw new Error(`${file} is not valid JSON: ${error.message}`);
				}
			}
			this.cache.set(file, value);
		}
		return this.cache.get(file);
	}

	names(kind) {
		const folder = path.join(this.folder, kind);
		if (!fs.existsSync(folder)) return [];
		return fs.readdirSync(folder).filter((f) => f.endsWith(".json")).map((f) => f.slice(0, -5)).sort();
	}

	hole(name) {
		return this.read(`holes/${name}.json`);
	}

	prop(name) {
		return this.read(`props/${name}.json`);
	}

	course(name) {
		return this.read(`courses/${name}.json`);
	}

	get looks() {
		return this.read("looks.json") ?? {};
	}

	get index() {
		return this.read("art/index.json") ?? { files: {}, meshes: {}, looks: {}, images: {} };
	}

	// Path of the art file that contains a mesh, or null when it has not been built.
	artFile(mesh) {
		const entry = this.index.meshes[mesh];
		const root = entry && this.index.files[entry.file]?.root;
		if (!root) return null;
		const file = path.join(this.folder, "art", `${root}.glb`);
		return fs.existsSync(file) ? file : null;
	}

	// The picture files of a texture: { color, normal, rough, metal, emissive }, only what exists.
	texture(name) {
		const maps = {};
		for (const map of ["color", "normal", "rough", "metal", "emissive"]) {
			for (const ending of ["png", "jpg", "jpeg", "webp"]) {
				const file = path.join(this.folder, "textures", `${name}_${map}.${ending}`);
				if (fs.existsSync(file)) maps[map] = file;
			}
		}
		if (!maps.color) {
			for (const ending of ["png", "jpg"]) {
				const file = path.join(this.folder, "textures", `${name}.${ending}`);
				if (fs.existsSync(file)) maps.color = file;
			}
		}
		return maps.color ? maps : null;
	}

	image(name) {
		const files = ["png", "jpg"].map((ending) => path.join(this.folder, "images", `${name}.${ending}`));
		return files.find((file) => fs.existsSync(file)) ?? null;
	}
}
