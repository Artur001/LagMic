// Where a mover is at a given time. Must stay equal to src/shared/Physics/Motion.luau.

import { chain, fromAxisAngle, scale, translation } from "./matrix.mjs";

const TAU = 2 * Math.PI;

function sample(mover, time) {
	const cycle = (((time / mover.period + (mover.phase ?? 0)) % 1) + 1) % 1;
	const amount = mover.amount ?? 0;
	if (mover.kind === "Spin") return { offset: [0, 0, 0], angle: cycle * TAU };
	if (mover.kind === "Swing") return { offset: [0, 0, 0], angle: amount * Math.sin(cycle * TAU) };
	if (mover.kind === "Flow") return { offset: scale(mover.axis, cycle), angle: 0 };
	if (mover.kind !== "Slide") throw new Error(`unknown mover kind "${mover.kind}"`);

	const wait = (mover.dwell ?? 0) * 0.5;
	const move = 0.5 - wait;
	let position;
	if (cycle < wait) position = 0;
	else if (cycle < 0.5) position = 0.5 - 0.5 * Math.cos((Math.PI * (cycle - wait)) / move);
	else if (cycle < 0.5 + wait) position = 1;
	else position = 0.5 + 0.5 * Math.cos((Math.PI * (cycle - 0.5 - wait)) / move);
	return { offset: scale(mover.axis, position), angle: 0 };
}

// The matrix that carries something from its rest position to where it is at `time`.
export function poseAt(mover, time) {
	const { offset, angle } = sample(mover, time);
	const [px, py, pz] = mover.pivot;
	const turn = angle === 0 ? null : fromAxisAngle(mover.axis, angle);
	return chain(translation(px + offset[0], py + offset[1], pz + offset[2]), turn, translation(-px, -py, -pz));
}
