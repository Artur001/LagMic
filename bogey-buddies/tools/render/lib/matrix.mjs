// Rigid transforms with an optional uniform scale, written like Roblox's CFrame:GetComponents():
// [x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22]. Columns are the right, up and back directions.

export const IDENTITY = [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1];

const RADIANS = Math.PI / 180;

// A frame of the content format: position and angles in degrees, CFrame.new(x, y, z) * CFrame.fromOrientation(rx, ry, rz).
export function fromFrame(frame) {
	const [x, y, z, rx = 0, ry = 0, rz = 0] = frame;
	const cx = Math.cos(rx * RADIANS);
	const sx = Math.sin(rx * RADIANS);
	const cy = Math.cos(ry * RADIANS);
	const sy = Math.sin(ry * RADIANS);
	const cz = Math.cos(rz * RADIANS);
	const sz = Math.sin(rz * RADIANS);
	return [
		x, y, z,
		cy * cz + sy * sx * sz, -cy * sz + sy * sx * cz, sy * cx,
		cx * sz, cx * cz, -sx,
		-sy * cz + cy * sx * sz, sy * sz + cy * sx * cz, cy * cx,
	];
}

export function translation(x, y, z) {
	return [x, y, z, 1, 0, 0, 0, 1, 0, 0, 0, 1];
}

export function scaling(s) {
	return [0, 0, 0, s, 0, 0, 0, s, 0, 0, 0, s];
}

export function multiply(a, b) {
	const out = new Array(12);
	for (let row = 0; row < 3; row++) {
		const [r0, r1, r2] = [a[3 + row * 3], a[4 + row * 3], a[5 + row * 3]];
		out[row] = r0 * b[0] + r1 * b[1] + r2 * b[2] + a[row];
		for (let col = 0; col < 3; col++) out[3 + row * 3 + col] = r0 * b[3 + col] + r1 * b[6 + col] + r2 * b[9 + col];
	}
	return out;
}

export function chain(...matrices) {
	return matrices.filter(Boolean).reduce(multiply);
}

export function apply(m, [x, y, z]) {
	return [
		m[3] * x + m[4] * y + m[5] * z + m[0],
		m[6] * x + m[7] * y + m[8] * z + m[1],
		m[9] * x + m[10] * y + m[11] * z + m[2],
	];
}

export function fromAxisAngle([x, y, z], angle) {
	const length = Math.hypot(x, y, z) || 1;
	const [ax, ay, az] = [x / length, y / length, z / length];
	const c = Math.cos(angle);
	const s = Math.sin(angle);
	const t = 1 - c;
	return [
		0, 0, 0,
		t * ax * ax + c, t * ax * ay - s * az, t * ax * az + s * ay,
		t * ax * ay + s * az, t * ay * ay + c, t * ay * az - s * ax,
		t * ax * az - s * ay, t * ay * az + s * ax, t * az * az + c,
	];
}

// From a part's right and up vectors, as solids and zones store them.
export function fromAxes(position, right, up) {
	const back = cross(right, up);
	return [...position, right[0], up[0], back[0], right[1], up[1], back[1], right[2], up[2], back[2]];
}

export const add = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
export const subtract = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
export const scale = (a, s) => [a[0] * s, a[1] * s, a[2] * s];
export const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
export const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
export const length = (a) => Math.hypot(...a);
export function normalize(a) {
	const l = length(a);
	return l > 1e-9 ? scale(a, 1 / l) : [0, 0, 0];
}
