// Stand-ins for pictures that only exist on the platform: player portraits, controller buttons and uploaded images.
// Every function returns SVG content that fills a width x height box.

const number = (value) => Math.round(value * 100) / 100;
const escapeXml = (text) => text.replace(/[&<>"]/g, (letter) => `&#${letter.charCodeAt(0)};`);

const SKIN = ["#f3c9a5", "#e2a97e", "#c98a5e", "#9c6440", "#6e452c", "#f6d7bd"];
const HAIR = ["#2b2024", "#5a3825", "#8c5a2b", "#d9b063", "#b5473a", "#3c4a66"];
const SHIRT = ["#4f8df5", "#ef6a5a", "#58b368", "#f0a63c", "#9a6ee0", "#2fb3b8", "#e65f9c", "#64748b"];

const HAIR_SHAPES = [
	"M27 47V37Q27 21 50 21T73 37V47L67 38Q50 33 33 38Z",
	"M26 58V38Q26 19 50 19T74 38V58L68 56V41Q58 30 32 43V56Z",
	"M28 44Q24 26 40 23Q46 16 56 20Q74 20 72 44Q66 32 50 34T28 44Z",
];

function hash(text) {
	let value = 2166136261;
	for (const letter of text) {
		value = Math.imul(value ^ letter.charCodeAt(0), 16777619) >>> 0;
	}
	return value;
}

// A friendly portrait whose colours depend on the user id, so players are told apart but nobody looks real.
export function drawAvatar(source, width, height) {
	const id = /[?&/]id=(-?\d+)/.exec(source)?.[1] ?? "0";
	const seed = hash(`player ${id}`);
	const pick = (list, shift) => list[(seed >>> shift) % list.length];
	const skin = pick(SKIN, 0);
	const eyes = '<ellipse cx="42" cy="51" rx="3" ry="4.4"/><ellipse cx="58" cy="51" rx="3" ry="4.4"/>';
	return (
		`<svg width="${number(width)}" height="${number(height)}" viewBox="0 0 100 100" preserveAspectRatio="none">` +
		`<path d="M14 100V92Q14 76 32 76H68Q86 76 86 92V100Z" fill="${pick(SHIRT, 9)}"/>` +
		`<path d="M42 66H58V77Q50 83 42 77Z" fill="${skin}"/><path d="M42 68Q50 76 58 68V72Q50 79 42 72Z" fill="#000" opacity=".16"/>` +
		`<rect x="29" y="26" width="42" height="46" rx="15" fill="${skin}"/><g fill="#241d22">${eyes}</g>` +
		`<path d="M42 60Q50 67 58 60" fill="none" stroke="#241d22" stroke-width="2.6" stroke-linecap="round"/>` +
		`<path d="${pick(HAIR_SHAPES, 5)}" fill="${pick(HAIR, 13)}"/></svg>`
	);
}

const BUTTON_COLORS = { A: "#6cc04a", B: "#e2504a", X: "#4a90e2", Y: "#f2c037" };

// Controller button pictures that ship with the client (UserInputService:GetImageForKeyCode).
export function drawKnownImage(source, width, height) {
	const button = /^rbxasset:\/\/textures\/ui\/Controls\/(?:xbox|PlayStation|Default)?(?:Controller\/)?(?:Button)?(\w+?)(?:@\dx)?\.png$/i.exec(source)?.[1];
	if (!button) {
		return null;
	}
	const size = Math.min(width, height);
	const isRound = button.length === 1;
	const middleX = number(width / 2);
	const middleY = number(height / 2);
	const halfWidth = number(isRound ? size * 0.46 : Math.min(width / 2, size * 0.5));
	const halfHeight = number(isRound ? size * 0.46 : size * 0.34);
	const fontSize = number(isRound ? size * 0.56 : Math.min(size * 0.38, (halfWidth * 3) / button.length));
	return (
		`<rect x="${middleX - halfWidth}" y="${middleY - halfHeight}" width="${halfWidth * 2}" height="${halfHeight * 2}" ` +
		`rx="${isRound ? halfWidth : number(halfHeight * 0.55)}" fill="#24262b" stroke="#fff" stroke-width="${number(size * 0.04)}"/>` +
		`<text x="${middleX}" y="${number(middleY + fontSize * 0.36)}" text-anchor="middle" style="font:700 ${fontSize}px Inter,sans-serif" ` +
		`fill="${BUTTON_COLORS[button] ?? "#fff"}">${escapeXml(button)}</text>`
	);
}

// A box that says which picture belongs here.
export function drawPlaceholder(source, width, height, color) {
	const label = source.replace(/^rbxassetid:\/\//, "image ").replace(/^.*\//, "");
	const fontSize = number(Math.min(12, height * 0.28, (width * 1.7) / Math.max(4, label.length)));
	const line = Math.min(1.5, Math.min(width, height) * 0.06);
	return (
		`<rect width="${number(width)}" height="${number(height)}" fill="${color}" fill-opacity=".22"/>` +
		`<path d="M0 0L${number(width)} ${number(height)}M${number(width)} 0L0 ${number(height)}" stroke="${color}" stroke-opacity=".25" stroke-width="${number(line)}"/>` +
		`<rect x="${number(line / 2)}" y="${number(line / 2)}" width="${number(width - line)}" height="${number(height - line)}" fill="none" ` +
		`stroke="${color}" stroke-opacity=".7" stroke-width="${number(line)}" stroke-dasharray="${number(line * 3)} ${number(line * 2)}"/>` +
		(fontSize >= 4
			? `<text x="${number(width / 2)}" y="${number(height / 2 + fontSize * 0.36)}" text-anchor="middle" ` +
				`style="font:600 ${fontSize}px Inter,sans-serif" fill="#fff" stroke="#000" stroke-opacity=".55" stroke-width="2.5" paint-order="stroke">${escapeXml(label)}</text>`
			: "")
	);
}
