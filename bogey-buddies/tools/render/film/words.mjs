// The few words and the picture frames that are not part of the game: captions, the three devices, the title. Everything is a piece of
// a web page of 1280 x 720 points, drawn by the same tab as the interface.

import fs from "node:fs";
import path from "node:path";

import { projectRoot } from "../lib/content.mjs";

const clamp = (x) => Math.min(1, Math.max(0, x));
// Jumps a little too far and swings back.
const pop = (x) => (x <= 0 ? 0 : x >= 1 ? 1 : 1 + 2.2 * (x - 1) ** 3 + 1.2 * (x - 1) ** 2);
const image = (file) => `data:image/png;base64,${fs.readFileSync(path.join(projectRoot, file)).toString("base64")}`;
let logo = null;

const LETTERS = "font-family:'Fredoka One';font-weight:400;color:#fff;-webkit-text-stroke:14px #2b2540;paint-order:stroke fill;text-align:center;white-space:nowrap";

// A line of words that hops in letter by letter (seconds since it began) and leaves before `end`.
function words(text, y, size, t, end = Infinity) {
	if (t < 0 || t > end) return "";
	const leave = clamp((end - t) / 0.12);
	const letters = [...text].map((letter, i) => {
		const x = pop((t - i * 0.018) / 0.3);
		const swing = (1 - clamp((t - i * 0.018) / 0.3)) * 50;
		return `<span style="display:inline-block;white-space:pre;transform:translateY(${swing.toFixed(1)}px) scale(${Math.max(x, 0.001).toFixed(3)})">${letter}</span>`;
	});
	return `<div style="position:absolute;left:0;width:1280px;top:${y}px;font-size:${size}px;line-height:1.2;opacity:${leave.toFixed(2)};${LETTERS};filter:drop-shadow(0 5px 0 rgba(43,37,64,.55))">${letters.join("")}</div>`;
}

export function caption({ text, from = 0.1, until = Infinity, y = 585, size = 62 }, t) {
	return words(text, y, size, t - from, until - from);
}

export function title({ text, from = 0, second = 0.94 }, t) {
	logo ??= image("assets/images/logo.png");
	const size = Math.max(0.001, pop((t - from) / 0.42));
	const breath = 1 + 0.008 * Math.sin((t - from) * 2.6);
	const sign = `<img src="${logo}" style="position:absolute;left:260px;top:86px;width:760px;transform:scale(${(size * breath).toFixed(4)}) rotate(${((1 - clamp((t - from) / 0.42)) * -9).toFixed(2)}deg);filter:drop-shadow(0 14px 18px rgba(20,16,40,.45))">`;
	return (t < from ? "" : sign) + words(text, 500, 76, t - from - second);
}

// Where the screens of the three devices are, in points: [x, y, width, height].
export const SCREENS = { tv: [340, 40, 600, 337.5], laptop: [64, 372, 464, 261], phone: [742, 418, 476, 220] };

// The devices themselves, with holes where the pictures of the game go.
export function devices() {
	const shell = ([x, y, w, h], edge, round, color, inner = 4) =>
		`<div style="position:absolute;left:${x - edge}px;top:${y - edge}px;width:${w}px;height:${h}px;border:${edge}px solid ${color};border-radius:${round}px;box-shadow:0 16px 26px rgba(20,16,40,.4)"></div>` +
		`<div style="position:absolute;left:${x - inner}px;top:${y - inner}px;width:${w}px;height:${h}px;border:${inner}px solid #15121f;border-radius:${Math.max(4, round - edge + inner)}px"></div>`;
	const box = (x, y, w, h, color, round) => `<div style="position:absolute;left:${x}px;top:${y}px;width:${w}px;height:${h}px;background:${color};border-radius:${round}"></div>`;
	const { tv, laptop, phone } = SCREENS;
	const [lx, ly, lw, lh] = laptop;
	return (
		shell(tv, 13, 16, "#2b2540") +
		shell(laptop, 12, 14, "#e9e4da") + box(lx - 52, ly + lh + 12, lw + 104, 17, "#d5cec0", "4px 4px 16px 16px") + box(lx + lw / 2 - 45, ly + lh + 12, 90, 6, "#b9b0a0", "0 0 8px 8px") +
		shell(phone, 14, 34, "#ff5d5d", 8)
	);
}
