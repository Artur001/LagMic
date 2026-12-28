// Geometry of the five Roblox part shapes, with texture positions in studs so that materials keep their real size.
// Every function calls triangle(a, b, c, na, nb, nc, ta, tb, tc) with corners counter-clockwise seen from outside.

const SEGMENTS = 32;

// Roblox maps materials onto each side of a part separately, starting at the middle of the side.
function planar(normal, point) {
	const [ax, ay, az] = normal.map(Math.abs);
	if (ay >= ax && ay >= az) return [point[0], normal[1] > 0 ? point[2] : -point[2]];
	if (ax >= az) return [normal[0] > 0 ? -point[2] : point[2], -point[1]];
	return [normal[2] > 0 ? point[0] : -point[0], -point[1]];
}

function face(corners, normal, triangle) {
	const uv = corners.map((c) => planar(normal, c));
	for (let i = 2; i < corners.length; i++) {
		triangle(corners[0], corners[i - 1], corners[i], normal, normal, normal, uv[0], uv[i - 1], uv[i]);
	}
}

function unit(v) {
	const l = Math.hypot(...v) || 1;
	return v.map((x) => x / l);
}

export function block([sx, sy, sz], triangle) {
	const [x, y, z] = [sx / 2, sy / 2, sz / 2];
	face([[-x, y, z], [x, y, z], [x, y, -z], [-x, y, -z]], [0, 1, 0], triangle);
	face([[-x, -y, -z], [x, -y, -z], [x, -y, z], [-x, -y, z]], [0, -1, 0], triangle);
	face([[x, -y, z], [x, -y, -z], [x, y, -z], [x, y, z]], [1, 0, 0], triangle);
	face([[-x, -y, -z], [-x, -y, z], [-x, y, z], [-x, y, -z]], [-1, 0, 0], triangle);
	face([[-x, -y, z], [x, -y, z], [x, y, z], [-x, y, z]], [0, 0, 1], triangle);
	face([[x, -y, -z], [-x, -y, -z], [-x, y, -z], [x, y, -z]], [0, 0, -1], triangle);
}

// Tall side at the back (+Z), slope facing up and to the front.
export function wedge([sx, sy, sz], triangle) {
	const [x, y, z] = [sx / 2, sy / 2, sz / 2];
	face([[-x, y, z], [x, y, z], [x, -y, -z], [-x, -y, -z]], unit([0, sz, -sy]), triangle);
	face([[-x, -y, -z], [x, -y, -z], [x, -y, z], [-x, -y, z]], [0, -1, 0], triangle);
	face([[-x, -y, z], [x, -y, z], [x, y, z], [-x, y, z]], [0, 0, 1], triangle);
	face([[x, -y, z], [x, -y, -z], [x, y, z]], [1, 0, 0], triangle);
	face([[-x, -y, -z], [-x, -y, z], [-x, y, z]], [-1, 0, 0], triangle);
}

// Tall corner at the right front (+X, -Z).
export function cornerWedge([sx, sy, sz], triangle) {
	const [x, y, z] = [sx / 2, sy / 2, sz / 2];
	const top = [x, y, -z];
	face([[-x, -y, -z], [x, -y, -z], [x, -y, z], [-x, -y, z]], [0, -1, 0], triangle);
	face([[x, -y, z], [x, -y, -z], top], [1, 0, 0], triangle);
	face([[x, -y, -z], [-x, -y, -z], top], [0, 0, -1], triangle);
	face([[-x, -y, z], [x, -y, z], top], unit([0, sz, sy]), triangle);
	face([[-x, -y, -z], [-x, -y, z], top], unit([-sy, sx, 0]), triangle);
}

// Axis along X.
export function cylinder([sx, sy, sz], triangle) {
	const [x, y, z] = [sx / 2, sy / 2, sz / 2];
	const around = Math.PI * (y + z);
	for (let i = 0; i < SEGMENTS; i++) {
		const ring = [i, i + 1].map((k) => {
			const angle = (k / SEGMENTS) * 2 * Math.PI;
			const [c, s] = [Math.cos(angle), Math.sin(angle)];
			return { point: [c * y, s * z], normal: unit([0, c / y, s / z]), along: (k / SEGMENTS) * around };
		});
		const [a, b] = ring;
		const [la, ra] = [[-x, ...a.point], [x, ...a.point]];
		const [lb, rb] = [[-x, ...b.point], [x, ...b.point]];
		triangle(la, rb, ra, a.normal, b.normal, a.normal, [-x, a.along], [x, b.along], [x, a.along]);
		triangle(la, lb, rb, a.normal, b.normal, b.normal, [-x, a.along], [-x, b.along], [x, b.along]);
		const [right, left] = [[1, 0, 0], [-1, 0, 0]];
		triangle([x, 0, 0], ra, rb, right, right, right, planar(right, [x, 0, 0]), planar(right, ra), planar(right, rb));
		triangle([-x, 0, 0], lb, la, left, left, left, planar(left, [-x, 0, 0]), planar(left, lb), planar(left, la));
	}
}

// Ball or ellipsoid: a cube blown up to a sphere, so that materials have no poles.
export function ball(size, triangle) {
	const half = size.map((s) => s / 2);
	const steps = Math.max(...size) > 3 ? 12 : 8;
	const faces = [
		[[1, 0, 0], [0, 0, -1], [0, 1, 0]], [[-1, 0, 0], [0, 0, 1], [0, 1, 0]],
		[[0, 1, 0], [1, 0, 0], [0, 0, -1]], [[0, -1, 0], [1, 0, 0], [0, 0, 1]],
		[[0, 0, 1], [1, 0, 0], [0, 1, 0]], [[0, 0, -1], [-1, 0, 0], [0, 1, 0]],
	];
	for (const [out, right, up] of faces) {
		const at = (i, j) => {
			const u = Math.tan((i / steps - 0.5) * (Math.PI / 2));
			const v = Math.tan((j / steps - 0.5) * (Math.PI / 2));
			const d = unit([0, 1, 2].map((k) => out[k] + right[k] * u + up[k] * v));
			const point = d.map((c, k) => c * half[k]);
			return { point, normal: unit(d.map((c, k) => c / half[k])), uv: [u * half[0], -v * half[1]] };
		};
		for (let i = 0; i < steps; i++) {
			for (let j = 0; j < steps; j++) {
				const [a, b, c, d] = [at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)];
				triangle(a.point, b.point, c.point, a.normal, b.normal, c.normal, a.uv, b.uv, c.uv);
				triangle(a.point, c.point, d.point, a.normal, c.normal, d.normal, a.uv, c.uv, d.uv);
			}
		}
	}
}

export const SHAPES = { B: block, W: wedge, K: cornerWedge, C: cylinder, S: ball };
