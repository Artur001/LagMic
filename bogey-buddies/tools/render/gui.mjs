// Draws the interface that client:dumpGui() describes, looking like the Roblox client would show it. shot.mjs uses it to put
// the interface over a picture of the 3D world.
//
//   node tools/render/gui.mjs dump.json out.png [options]
//     --backdrop file.png   picture of the 3D world to put behind the interface
//     --images map.json     {"rbxassetid://123": "path/to/picture.png"}, for our own images that are not uploaded yet
//     --scale 2             output pixels per interface pixel (default: 2 on phone sized screens, otherwise 1)
//     --no-topbar           leave out the platform's own buttons at the top left
//
// The positions of all lines and letters come from the simulation; this file only paints.

import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { fontFaceCss, hasFace } from "./gui_fonts.mjs";
import { drawAvatar, drawKnownImage, drawPlaceholder } from "./gui_images.mjs";
import { cssGradient, isPlain, svgGradient } from "./gui_paint.mjs";

const HUGE = 1e9;
const IMAGES = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../assets/images");

function parseArguments(list) {
	const options = { files: [], topbar: true };
	for (let index = 0; index < list.length; index++) {
		const word = list[index];
		if (word === "--no-topbar") {
			options.topbar = false;
		} else if (word.startsWith("--")) {
			options[word.slice(2)] = list[++index];
		} else {
			options.files.push(word);
		}
	}
	return options;
}

const px = (value) => `${Math.round(value * 1000) / 1000}px`;
const number = (value) => Math.round(value * 1000) / 1000;
const escapeHtml = (text) =>
	text.replace(/[&<>"]/g, (letter) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[letter]);

function rgba(hex, alpha) {
	const value = parseInt(hex.slice(1), 16);
	return `rgba(${value >> 16},${(value >> 8) & 255},${value & 255},${number(alpha)})`;
}

let nextId = 0;
const newId = (prefix) => `${prefix}${++nextId}`;

// ---------------------------------------------------------------- shapes

// Outline of a rectangle grown by `grow` on every side. Round corners grow with it; square corners follow the join mode.
function outline(width, height, corners, grow, join) {
	const left = -grow;
	const top = -grow;
	const right = width + grow;
	const bottom = height + grow;
	const limit = Math.max(0, Math.min(right - left, bottom - top) / 2);
	const radii = [0, 1, 2, 3].map((index) => {
		const own = corners ? corners[index] : 0;
		const radius = own > 0 ? own + grow : join === "Miter" ? 0 : Math.max(0, grow);
		return Math.min(limit, Math.max(0, radius));
	});
	const corner = (index, x, y) => {
		const radius = radii[index];
		const isCut = join === "Bevel" && !(corners && corners[index] > 0);
		return isCut ? `L${number(x)} ${number(y)}` : `A${number(radius)} ${number(radius)} 0 0 1 ${number(x)} ${number(y)}`;
	};
	const [a, b, c, d] = radii;
	return (
		`M${number(left + a)} ${number(top)}L${number(right - b)} ${number(top)}${corner(1, right, top + b)}` +
		`L${number(right)} ${number(bottom - c)}${corner(2, right - c, bottom)}` +
		`L${number(left + d)} ${number(bottom)}${corner(3, left, bottom - d)}L${number(left)} ${number(top + a)}${corner(0, left + a, top)}Z`
	);
}

const radiusCss = (corners, grow = 0) =>
	corners ? `border-radius:${corners.map((radius) => px(radius > 0 ? Math.max(0, radius + grow) : 0)).join(" ")};` : "";

function svgLayer(item, content) {
	return (
		`<svg style="position:absolute;left:0;top:0;overflow:visible" width="${number(item.width)}" height="${number(item.height)}" ` +
		`viewBox="0 0 ${number(item.width)} ${number(item.height)}">${content}</svg>`
	);
}

function paintOf(item, color, transparency, gradient, definitions) {
	if (!gradient) {
		return { paint: color, opacity: 1 - transparency };
	}
	const id = newId("gradient");
	definitions.push(svgGradient(id, gradient, item.width, item.height, color, 1 - transparency));
	return { paint: `url(#${id})`, opacity: 1 };
}

function drawBorderStrokes(item) {
	return (item.strokes ?? [])
		.map((stroke) => {
			const inner =
				stroke.offset + { Outer: 0, Center: -stroke.thickness / 2, Inner: -stroke.thickness }[stroke.position];
			const definitions = [];
			const { paint, opacity } = paintOf(item, stroke.color, stroke.transparency, stroke.gradient, definitions);
			const shape =
				outline(item.width, item.height, item.corners, inner + stroke.thickness, stroke.join) +
				outline(item.width, item.height, item.corners, inner, "Miter");
			return svgLayer(
				item,
				`<defs>${definitions.join("")}</defs><path fill-rule="evenodd" d="${shape}" fill="${paint}" fill-opacity="${number(opacity)}"/>`,
			);
		})
		.join("");
}

function drawShadow(item, shadow) {
	const [spreadX, spreadY] = shadow.spread;
	const color = rgba(shadow.color, 1 - shadow.transparency);
	if (shadow.inset) {
		return (
			`<div style="position:absolute;inset:0;${radiusCss(item.corners)}box-shadow:inset ${px(shadow.offset[0])} ` +
			`${px(shadow.offset[1])} ${px(shadow.blur)} ${px((spreadX + spreadY) / 2)} ${color}"></div>`
		);
	}
	const width = Math.max(0, item.width + 2 * spreadX);
	const height = Math.max(0, item.height + 2 * spreadY);
	const fill = shadow.gradient
		? cssGradient(shadow.gradient, width, height, shadow.color, 1 - shadow.transparency)
		: color;
	const body =
		`<div style="position:absolute;left:${px(shadow.offset[0] - spreadX)};top:${px(shadow.offset[1] - spreadY)};` +
		`width:${px(width)};height:${px(height)};${radiusCss(item.corners, (spreadX + spreadY) / 2)}` +
		`background:${fill};filter:blur(${px(shadow.blur / 2)})"></div>`;
	if (shadow.behindParent) {
		return body;
	}
	const hole = `M-9999 -9999H19999V19999H-9999Z${outline(item.width, item.height, item.corners, 0, "Miter")}`;
	return `<div style="position:absolute;inset:0;clip-path:path(evenodd,'${hole}')">${body}</div>`;
}

// ---------------------------------------------------------------- text

const COVERED_BY_TABLE = /^[\u0020-\u007e\u00a0-\u017f\u2013\u2014\u2018-\u201e\u2022\u2026\u2039\u203a\u20ac\u2122\u2212]*$/;

function textElement(item, piece, baseline, attributes) {
	const style =
		`font-family:'${piece.family}','Inter','WenQuanYi Zen Hei','Noto Color Emoji',sans-serif;font-weight:${piece.weight};` +
		`font-style:${piece.italic ? "italic" : "normal"};font-size:${px(piece.fontSize)}`;
	// Letters that come from another font are squeezed into the room the simulation gave them.
	const fitted = COVERED_BY_TABLE.test(piece.text)
		? ""
		: ` textLength="${number(piece.width)}" lengthAdjust="spacingAndGlyphs"`;
	return (
		`<text x="${number(piece.x - item.x)}" y="${number(baseline - item.y)}" style="${style}"${fitted} ${attributes}>` +
		`${escapeHtml(piece.text)}</text>`
	);
}

const strokeAttributes = (paint, opacity, thickness, join) =>
	`fill="none" stroke="${paint}" stroke-opacity="${number(opacity)}" stroke-width="${number(thickness * 2)}" ` +
	`stroke-linejoin="${join.toLowerCase()}"`;

function drawText(item) {
	const { text } = item;
	const definitions = [];
	const below = [];
	const above = [];
	const gradient = isPlain(item.gradient) ? null : item.gradient;
	const pieces = text.lines.flatMap((line) => line.pieces.filter((piece) => piece.text !== "").map((piece) => ({ line, piece })));

	for (const shadow of (item.shadows ?? []).filter((candidate) => candidate.onText)) {
		const id = newId("blur");
		definitions.push(
			`<filter id="${id}" x="-50%" y="-100%" width="200%" height="300%"><feGaussianBlur stdDeviation="${number(shadow.blur / 2)}"/></filter>`,
		);
		const copies = pieces.map(({ line, piece }) => textElement(item, piece, line.baseline, `fill="${shadow.color}"`));
		below.push(
			`<g filter="url(#${id})" opacity="${number(1 - shadow.transparency)}" ` +
				`transform="translate(${number(shadow.offset[0])} ${number(shadow.offset[1])})">${copies.join("")}</g>`,
		);
	}

	for (const { line, piece } of pieces) {
		const x = number(piece.x - item.x);
		if (piece.mark) {
			below.push(
				`<rect x="${x}" y="${number(line.top - item.y)}" width="${number(piece.width)}" height="${number(line.height)}" ` +
					`fill="${piece.mark.color}" fill-opacity="${number(1 - piece.mark.transparency)}"/>`,
			);
		}
		const strokes = piece.stroke ? [piece.stroke] : (text.strokes ?? []);
		for (const stroke of strokes) {
			const { paint, opacity } = paintOf(item, stroke.color, stroke.transparency, stroke.gradient, definitions);
			below.push(textElement(item, piece, line.baseline, strokeAttributes(paint, opacity, stroke.thickness, stroke.join)));
		}
		if (text.strokeTransparency < 1) {
			// The built-in text stroke is the same text drawn four times, one pixel off in every direction.
			for (const [dx, dy] of [[-1, 0], [1, 0], [0, -1], [0, 1]]) {
				const moved = { ...piece, x: piece.x + dx };
				const attributes = `fill="${text.strokeColor}" fill-opacity="${number(1 - text.strokeTransparency)}"`;
				below.push(textElement(item, moved, line.baseline + dy, attributes));
			}
		}
		if (piece.transparency < 1) {
			const { paint, opacity } = paintOf(item, piece.color, piece.transparency, gradient, definitions);
			const fill = `fill="${paint}" fill-opacity="${number(opacity)}"`;
			above.push(textElement(item, piece, line.baseline, fill));
			const rule = (y) =>
				`<rect x="${x}" y="${number(line.baseline - item.y + y)}" width="${number(piece.width)}" ` +
				`height="${number(Math.max(1, piece.fontSize * 0.06))}" ${fill}/>`;
			if (piece.underline) {
				above.push(rule(piece.fontSize * 0.1));
			}
			if (piece.strike) {
				above.push(rule(piece.fontSize * -0.3));
			}
		}
	}
	return svgLayer(item, `<defs>${definitions.join("")}</defs>${below.join("")}${above.join("")}`);
}

// ---------------------------------------------------------------- images

const imageFiles = new Map(); // source -> data URL and size

function loadImages(mapPath) {
	const folder = path.dirname(mapPath);
	for (const [source, file] of Object.entries(JSON.parse(fs.readFileSync(mapPath, "utf8")))) {
		const full = [path.resolve(folder, file), path.resolve(file)].find((candidate) => fs.existsSync(candidate));
		if (!full) {
			throw new Error(`--images: ${file} (for ${source}) does not exist`);
		}
		imageFiles.set(source, { url: pngUrl(full), ...pngSize(full) });
	}
}

const pngUrl = (file) => `data:image/png;base64,${fs.readFileSync(file).toString("base64")}`;

function pngSize(file) {
	const header = fs.readFileSync(file).subarray(16, 24);
	return { width: header.readUInt32BE(0), height: header.readUInt32BE(4) };
}

// Pictures of our art files (Shot.placeWithArt gives them these addresses) or of the --images map.
function pictureOf(source) {
	const own = /^bogey:\/\/image\/(\w+)$/.exec(source)?.[1];
	if (own && !imageFiles.has(source)) {
		const file = path.join(IMAGES, `${own}.png`);
		imageFiles.set(source, fs.existsSync(file) ? { url: pngUrl(file), ...pngSize(file) } : null);
	}
	return imageFiles.get(source);
}

const isWhite = (color) => color.toLowerCase() === "#ffffff";

// ImageColor3 multiplies the picture.
function tintFilter(color) {
	const id = newId("tint");
	const value = parseInt(color.slice(1), 16);
	const [red, green, blue] = [value >> 16, (value >> 8) & 255, value & 255].map((part) => number(part / 255));
	return {
		id,
		definition:
			`<filter id="${id}" color-interpolation-filters="sRGB" x="0" y="0" width="1" height="1">` +
			`<feColorMatrix type="matrix" values="${red} 0 0 0 0 0 ${green} 0 0 0 0 0 ${blue} 0 0 0 0 0 1 0"/></filter>`,
	};
}

function drawPicture(item, image, picture) {
	const width = item.width;
	const height = item.height;
	const crop = image.rectSize[0] > 0 && image.rectSize[1] > 0;
	const source = crop
		? { x: image.rectOffset[0], y: image.rectOffset[1], width: image.rectSize[0], height: image.rectSize[1] }
		: { x: 0, y: 0, width: picture.width, height: picture.height };
	const smoothing = image.pixelated ? "image-rendering:pixelated;" : "";
	// A nested svg shows exactly one part of the picture, stretched to one rectangle.
	const part = (from, to, fit = "none") =>
		to.width <= 0 || to.height <= 0 || from.width <= 0 || from.height <= 0
			? ""
			: `<svg x="${number(to.x)}" y="${number(to.y)}" width="${number(to.width)}" height="${number(to.height)}" ` +
				`viewBox="${number(from.x)} ${number(from.y)} ${number(from.width)} ${number(from.height)}" preserveAspectRatio="${fit}">` +
				`<image href="${picture.url}" width="${picture.width}" height="${picture.height}" style="${smoothing}"/></svg>`;
	const all = { x: 0, y: 0, width, height };

	if (image.scaleType === "Fit") {
		return part(source, all, "xMidYMid meet");
	} else if (image.scaleType === "Crop") {
		return part(source, all, "xMidYMid slice");
	} else if (image.scaleType === "Tile") {
		const tiles = [];
		const [tileWidth, tileHeight] = image.tile;
		for (let y = 0; tileHeight > 0 && y < height && tiles.length < 4000; y += tileHeight) {
			for (let x = 0; tileWidth > 0 && x < width; x += tileWidth) {
				tiles.push(part(source, { x, y, width: tileWidth, height: tileHeight }));
			}
		}
		return tiles.join("");
	} else if (image.scaleType === "Slice") {
		const [left, top, right, bottom] = image.slice;
		const scale = image.sliceScale;
		const shrink = Math.min(1, width / Math.max(1, (left + source.width - right) * scale), height / Math.max(1, (top + source.height - bottom) * scale));
		const columns = [0, left, right, source.width];
		const rows = [0, top, bottom, source.height];
		const targetX = [0, left * scale * shrink, width - (source.width - right) * scale * shrink, width];
		const targetY = [0, top * scale * shrink, height - (source.height - bottom) * scale * shrink, height];
		const parts = [];
		for (let row = 0; row < 3; row++) {
			for (let column = 0; column < 3; column++) {
				parts.push(
					part(
						{
							x: source.x + columns[column],
							y: source.y + rows[row],
							width: columns[column + 1] - columns[column],
							height: rows[row + 1] - rows[row],
						},
						{
							x: targetX[column],
							y: targetY[row],
							width: targetX[column + 1] - targetX[column],
							height: targetY[row + 1] - targetY[row],
						},
					),
				);
			}
		}
		return parts.join("");
	}
	return part(source, all);
}

function drawImage(item) {
	const { image } = item;
	const picture = pictureOf(image.source);
	let content;
	let tinted = true;
	if (picture) {
		content = drawPicture(item, image, picture);
	} else if (image.source.startsWith("rbxthumb://")) {
		content = drawAvatar(image.source, item.width, item.height);
	} else {
		content = drawKnownImage(image.source, item.width, item.height);
		if (!content) {
			content = drawPlaceholder(image.source, item.width, item.height, image.color);
			tinted = false;
		}
	}
	const definitions = [];
	const attributes = [`opacity="${number(1 - image.transparency)}"`];
	if (tinted && !isWhite(image.color)) {
		const tint = tintFilter(image.color);
		definitions.push(tint.definition);
		attributes.push(`filter="url(#${tint.id})"`);
	}
	if (item.gradient && !isPlain(item.gradient)) {
		const id = newId("fade");
		definitions.push(svgGradient(`${id}g`, item.gradient, item.width, item.height, "#ffffff", 1));
		definitions.push(
			`<mask id="${id}" style="mask-type:alpha"><rect width="${number(item.width)}" height="${number(item.height)}" fill="url(#${id}g)"/></mask>`,
		);
		attributes.push(`mask="url(#${id})"`);
	}
	return (
		`<div style="position:absolute;inset:0;overflow:hidden;${radiusCss(item.corners)}">` +
		svgLayer(item, `<defs>${definitions.join("")}</defs><g ${attributes.join(" ")}>${content}</g>`) +
		"</div>"
	);
}

// ---------------------------------------------------------------- elements

function drawBackground(item) {
	const { background, gradient } = item;
	if (!background) {
		return "";
	}
	const fill =
		gradient && !isPlain(gradient)
			? cssGradient(gradient, item.width, item.height, background.color, 1 - background.transparency)
			: rgba(background.color, 1 - background.transparency);
	return `<div style="position:absolute;inset:0;background:${fill};${radiusCss(item.corners)}"></div>`;
}

function drawBorder(item) {
	if (!item.border) {
		return "";
	}
	const { size, color, mode } = item.border;
	const outside = { Outline: size, Middle: size / 2, Inset: 0 }[mode];
	return `<div style="position:absolute;inset:${px(-outside)};box-sizing:border-box;border:${px(size)} solid ${color}"></div>`;
}

function drawScrollBars(item) {
	if (!item.scrollBars) {
		return "";
	}
	const { bars, color, transparency } = item.scrollBars;
	return bars
		.map(
			(bar) =>
				`<div style="position:absolute;left:${px(bar.x - item.x)};top:${px(bar.y - item.y)};width:${px(bar.width)};` +
				`height:${px(bar.height)};border-radius:${px(Math.min(bar.width, bar.height) / 2)};background:${rgba(color, 1 - transparency)}"></div>`,
		)
		.join("");
}

function drawGroup(item, clip) {
	const { group } = item;
	const styles = [`opacity:${number(1 - group.transparency)}`];
	let definitions = "";
	if (!isWhite(group.color)) {
		const tint = tintFilter(group.color);
		definitions = `<svg width="0" height="0" style="position:absolute"><defs>${tint.definition}</defs></svg>`;
		styles.push(`filter:url(#${tint.id})`);
	}
	if (item.gradient && !isPlain(item.gradient)) {
		styles.push(`mask-image:${cssGradient(item.gradient, item.width, item.height, "#ffffff", 1)}`);
	}
	const own = { ...item, shadows: [], strokes: [], group: undefined, gradient: undefined, rotation: 0 };
	const inner = drawElement(own, { left: -HUGE, top: -HUGE, right: HUGE, bottom: HUGE }, item.x, item.y);
	const children = group.children.map((child) => drawElement(child, clip, item.x, item.y)).join("");
	if (item.rotation) {
		// Children already carry the rotation in their positions, so only the visible area is turned.
		const angle = (item.rotation * Math.PI) / 180;
		const points = [[0, 0], [1, 0], [1, 1], [0, 1]].map(([x, y]) => {
			const dx = (x - 0.5) * item.width;
			const dy = (y - 0.5) * item.height;
			return `${px(item.width / 2 + dx * Math.cos(angle) - dy * Math.sin(angle))} ${px(item.height / 2 + dx * Math.sin(angle) + dy * Math.cos(angle))}`;
		});
		styles.push(`clip-path:polygon(${points.join(",")})`);
	} else {
		styles.push("overflow:hidden", radiusCss(item.corners));
	}
	return `${definitions}<div style="position:absolute;inset:0;${styles.join(";")}">${inner}${children}</div>`;
}

// One element at its place relative to the origin, cut off by its clipping rectangle.
function drawElement(item, outerClip, originX, originY) {
	const clip = {
		left: Math.max(outerClip.left, item.clip?.left ?? -HUGE),
		top: Math.max(outerClip.top, item.clip?.top ?? -HUGE),
		right: Math.min(outerClip.right, item.clip?.right ?? HUGE),
		bottom: Math.min(outerClip.bottom, item.clip?.bottom ?? HUGE),
	};
	if (clip.right <= clip.left || clip.bottom <= clip.top) {
		return "";
	}
	// Whole pixels give the crisp edges the client has.
	if (!item.rotation) {
		const x = Math.round(item.x);
		const y = Math.round(item.y);
		item = { ...item, x, y, width: Math.round(item.x + item.width) - x, height: Math.round(item.y + item.height) - y };
	}
	const shapeShadows = (item.shadows ?? []).filter((shadow) => !shadow.onText);
	const content = [
		...shapeShadows.filter((shadow) => !shadow.inset).map((shadow) => drawShadow(item, shadow)),
		item.group ? drawGroup(item, clip) : drawBackground(item),
		drawBorder(item),
		...shapeShadows.filter((shadow) => shadow.inset).map((shadow) => drawShadow(item, shadow)),
		item.image ? drawImage(item) : "",
		item.picture
			? `<img src="data:image/png;base64,${item.picture}" style="position:absolute;inset:0;width:100%;height:100%;opacity:${number(1 - (item.scene?.transparency ?? 0))}">`
			: "",
		item.placeholder && !item.picture
			? `<div style="position:absolute;inset:0;overflow:hidden;${radiusCss(item.corners)}">` +
				svgLayer(item, drawPlaceholder(item.placeholder, item.width, item.height, "#ffffff")) +
				"</div>"
			: "",
		drawBorderStrokes(item),
		item.text ? drawText(item) : "",
		drawScrollBars(item),
	].join("");
	const place = (left, top) =>
		`position:absolute;left:${px(item.x - left)};top:${px(item.y - top)};width:${px(item.width)};height:${px(item.height)};` +
		(item.rotation && !item.group ? `transform:rotate(${number(item.rotation)}deg);` : "");

	// Strokes, shadows and overflowing text reach outside the box, so "not clipped" needs some margin.
	const margin = 200;
	const isCut =
		clip.left > item.x - margin ||
		clip.top > item.y - margin ||
		clip.right < item.x + item.width + margin ||
		clip.bottom < item.y + item.height + margin;
	if (!isCut) {
		return `<div style="${place(originX, originY)}">${content}</div>`;
	}
	const left = Math.max(clip.left, item.x - 3000);
	const top = Math.max(clip.top, item.y - 3000);
	const width = Math.min(clip.right, item.x + item.width + 3000) - left;
	const height = Math.min(clip.bottom, item.y + item.height + 3000) - top;
	return (
		`<div style="position:absolute;overflow:hidden;left:${px(left - originX)};top:${px(top - originY)};width:${px(width)};height:${px(height)}">` +
		`<div style="${place(left, top)}">${content}</div></div>`
	);
}

// Moves a flat width x height page onto four screen points (top left, top right, bottom right, bottom left).
function perspectiveCss(width, height, points) {
	const [[x0, y0], [x1, y1], [x2, y2], [x3, y3]] = points;
	const dx1 = x1 - x2;
	const dx2 = x3 - x2;
	const dx3 = x0 - x1 + x2 - x3;
	const dy1 = y1 - y2;
	const dy2 = y3 - y2;
	const dy3 = y0 - y1 + y2 - y3;
	const determinant = dx1 * dy2 - dx2 * dy1;
	const g = (dx3 * dy2 - dx2 * dy3) / determinant;
	const h = (dx1 * dy3 - dx3 * dy1) / determinant;
	const matrix = [
		(x1 - x0 + g * x1) / width, (y1 - y0 + g * y1) / width, 0, g / width,
		(x3 - x0 + h * x3) / height, (y3 - y0 + h * y3) / height, 0, h / height,
		0, 0, 1, 0,
		x0, y0, 0, 1,
	];
	return `transform-origin:0 0;transform:matrix3d(${matrix.map((value) => Number(value.toPrecision(9))).join(",")})`;
}

function drawLayer(layer) {
	const everywhere = { left: -HUGE, top: -HUGE, right: HUGE, bottom: HUGE };
	const items = layer.items.map((item) => drawElement(item, everywhere, 0, 0)).join("\n");
	if (!layer.surface) {
		return items;
	}
	const { width, height, points } = layer.surface;
	return (
		`<div style="position:absolute;left:0;top:0;overflow:hidden;width:${px(width)};height:${px(height)};` +
		`${perspectiveCss(width, height, points)}">${items}</div>`
	);
}

const TOPBAR_ICONS = {
	menu: '<path d="M14 16H30M14 22H30M14 28H30"/>',
	chat: '<path d="M13 15H31V27H22L17 31V27H13Z"/>',
	more: '<path d="M14.5 22H14.6M22 22H22.1M29.5 22H29.6" stroke-width="4.6"/>',
};

// The buttons every experience has at the top left, as neutral shapes.
function drawTopbar({ y, height, menu, pill }) {
	const capsule = (x, width, icons) => {
		const drawn = icons
			.map(
				(icon, index) =>
					`<svg style="position:absolute;left:${px((width / icons.length) * (index + 0.5) - 22)};top:0" width="44" height="44" ` +
					`fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round">${TOPBAR_ICONS[icon]}</svg>`,
			)
			.join("");
		return (
			`<div style="position:absolute;left:${px(x)};top:${px(y + (height - 44) / 2)};width:${px(width)};height:44px;` +
			`border-radius:22px;background:rgba(18,18,21,.88)">${drawn}</div>`
		);
	};
	return capsule(menu.x, menu.width, ["menu"]) + (pill ? capsule(pill.x, pill.width, pill.icons) : "");
}

function collectFonts(items, fonts) {
	for (const item of items) {
		for (const line of item.text?.lines ?? []) {
			for (const piece of line.pieces) {
				const italic = piece.italic && hasFace(piece.family, piece.weight, true);
				fonts.set(`${piece.family}|${piece.weight}|${italic}`, [piece.family, piece.weight, italic]);
			}
		}
		collectFonts(item.group?.children ?? [], fonts);
	}
}

const PLAIN_CSS = `*{margin:0;padding:0}
	text{white-space:pre;font-kerning:none;font-variant-ligatures:none;text-rendering:geometricPrecision}`;

// The fonts of a dump, one rule each, and its elements as they stand in the body of a page.
async function markup(dump, options) {
	const fonts = new Map();
	for (const layer of dump.layers) {
		collectFonts(layer.items, fonts);
	}
	const css = [];
	for (const [family, weight, italic] of fonts.values()) {
		if (hasFace(family, weight, italic)) {
			css.push(await fontFaceCss(family, weight, italic));
		}
	}
	return { css, body: dump.layers.map(drawLayer).join("\n") + (options.topbar && dump.topbar ? drawTopbar(dump.topbar) : "") };
}

async function buildPage(dump, options) {
	const { width, height } = dump.viewport;
	const { css, body } = await markup(dump, options);
	const backdrop = options.backdrop
		? `<img src="${pngUrl(options.backdrop)}" style="position:absolute;left:0;top:0;width:100%;height:100%;object-fit:cover">`
		: "";
	return `<!doctype html><meta charset="utf-8"><style>${css.join("\n")}
		${PLAIN_CSS}
		body{width:${width}px;height:${height}px;overflow:hidden;position:relative;background:linear-gradient(#86bbdc,#a9cfe0 45%,#6ea763 55%,#4f8a4c)}
	</style><body>${backdrop}${body}</body>`;
}

// For films: one tab that stays open and draws the interface alone, everything else transparent.
export class GuiTab {
	static async open(browser, { width, height }, scale) {
		const tab = new GuiTab();
		tab.page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: scale });
		tab.known = new Set();
		await tab.page.setContent(`<!doctype html><meta charset="utf-8"><style>${PLAIN_CSS}
			html,body{background:transparent}body{width:${width}px;height:${height}px;overflow:hidden;position:relative}</style><body></body>`);
		return tab;
	}

	async addFonts(rules) {
		const css = rules.filter((rule) => !this.known.has(rule));
		if (!css.length) return;
		css.forEach((rule) => this.known.add(rule));
		await this.page.addStyleTag({ content: css.join("\n") });
	}

	// Returns a PNG buffer.
	async draw(dump, { topbar = false } = {}) {
		const { css, body } = await markup(dump, { topbar });
		await this.addFonts(css);
		return this.drawBody(body);
	}

	async drawBody(body) {
		await this.page.evaluate(async (html) => {
			document.body.innerHTML = html;
			await document.fonts.ready;
			await Promise.all([...document.images].map((image) => image.decode().catch(() => {})));
		}, body);
		return this.page.screenshot({ omitBackground: true });
	}
}

// Phones have two pixels or more per point.
export const usualScale = ({ width, height }) => (Math.min(width, height) < 500 ? 2 : 1);

// Returns the picture as a PNG buffer. options: { backdrop: file, images: map file, scale, topbar }, all optional.
export async function drawGui(browser, dump, options = {}) {
	if (options.images) loadImages(options.images);
	const { width, height } = dump.viewport;
	const scale = Number(options.scale ?? usualScale(dump.viewport));
	const page = await buildPage(dump, { topbar: true, ...options });
	const tab = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: scale });
	try {
		await tab.setContent(page);
		await tab.evaluate(() => document.fonts.ready);
		return await tab.screenshot();
	} finally {
		await tab.close();
	}
}

async function main() {
	const options = parseArguments(process.argv.slice(2));
	const [input, output] = options.files;
	if (!input || !output) {
		console.error("usage: node tools/render/gui.mjs dump.json out.png [--backdrop file.png] [--images map.json] [--scale 2] [--no-topbar]");
		process.exit(2);
	}
	const { chromium } = createRequire(import.meta.url)("playwright");
	const browser = await chromium.launch();
	try {
		fs.writeFileSync(output, await drawGui(browser, JSON.parse(fs.readFileSync(input, "utf8")), options));
		console.log(output);
	} finally {
		await browser.close();
	}
}

if (process.argv[1] && import.meta.url.endsWith(path.basename(process.argv[1]))) await main();
