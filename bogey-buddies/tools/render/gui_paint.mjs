// UIGradient as CSS and as SVG. The colours of a gradient multiply the colour of the element, the transparencies its opacity.

const number = (value) => Math.round(value * 10000) / 10000;

function parseHex(hex) {
	const value = parseInt(hex.slice(1), 16);
	return [value >> 16, (value >> 8) & 255, value & 255];
}

// Value of a sequence [[time, value], ...] at a time. Values are numbers or arrays of numbers.
function sample(keypoints, time) {
	if (time <= keypoints[0][0]) {
		return keypoints[0][1];
	}
	for (let index = 1; index < keypoints.length; index++) {
		const [endTime, endValue] = keypoints[index];
		const [startTime, startValue] = keypoints[index - 1];
		if (time <= endTime) {
			const part = endTime > startTime ? (time - startTime) / (endTime - startTime) : 1;
			return Array.isArray(endValue)
				? endValue.map((value, channel) => startValue[channel] + (value - startValue[channel]) * part)
				: startValue + (endValue - startValue) * part;
		}
	}
	return keypoints[keypoints.length - 1][1];
}

// Colour stops {time, color, alpha} after multiplying with the element's own colour and opacity.
function stopsOf(gradient, baseColor, baseAlpha) {
	const colors = gradient.colors.map(([time, hex]) => [time, parseHex(hex)]);
	const base = parseHex(baseColor);
	const times = [...new Set([...colors, ...gradient.transparencies].map(([time]) => time))].sort((a, b) => a - b);
	return times.map((time) => ({
		time,
		color: sample(colors, time).map((value, channel) => Math.round((value * base[channel]) / 255)),
		alpha: number(baseAlpha * (1 - sample(gradient.transparencies, time))),
	}));
}

// A gradient that changes nothing: all white and opaque.
export function isPlain(gradient) {
	return (
		!gradient ||
		(gradient.colors.every(([, hex]) => hex.toLowerCase() === "#ffffff") &&
			gradient.transparencies.every(([, value]) => value === 0))
	);
}

// The line a linear gradient runs along: its middle, direction and length. It is long enough for the corners to get
// the first and last colour.
function lineOf(gradient, width, height) {
	const angle = (gradient.rotation * Math.PI) / 180;
	const directionX = Math.cos(angle);
	const directionY = Math.sin(angle);
	const length = Math.abs(width * directionX) + Math.abs(height * directionY);
	return {
		directionX,
		directionY,
		length,
		centerX: width / 2 + gradient.offset[0] * width,
		centerY: height / 2 + gradient.offset[1] * height,
	};
}

export function cssGradient(gradient, width, height, baseColor, baseAlpha) {
	let stops = stopsOf(gradient, baseColor, baseAlpha);
	const scale = Math.max(0.001, gradient.scale);
	const repeats = gradient.tile !== "Clamp";
	let spans = 1;
	if (gradient.tile === "Mirror") {
		spans = 2;
		stops = [...stops, ...stops.toReversed().map((stop) => ({ ...stop, time: 2 - stop.time }))];
	}
	const list = (position) =>
		stops.map(({ time, color, alpha }) => `rgba(${color.join(",")},${alpha}) ${position(time)}`).join(",");
	const line = lineOf(gradient, width, height);
	const center = `${number(line.centerX)}px ${number(line.centerY)}px`;

	if (gradient.type === "Linear") {
		// CSS measures from where its own line starts, so the offset moves the stops along the line.
		const shift =
			gradient.offset[0] * width * line.directionX +
			gradient.offset[1] * height * line.directionY +
			(line.length * (1 - scale)) / 2;
		const position = (time) => `${number(shift + time * line.length * scale)}px`;
		return `${repeats ? "repeating-" : ""}linear-gradient(${number(90 + gradient.rotation)}deg,${list(position)})`;
	}
	if (gradient.type === "Conical") {
		const position = (time) => `${number(time * 360 * Math.min(1, scale))}deg`;
		return `${repeats ? "repeating-" : ""}conic-gradient(from ${number(90 + gradient.rotation)}deg at ${center},${list(position)})`;
	}
	const isCircle = gradient.type === "Radial";
	const radiusX = (isCircle ? (width + height) / 4 : width / 2) * scale * spans;
	const radiusY = (isCircle ? (width + height) / 4 : height / 2) * scale * spans;
	const position = (time) => `${number((time / spans) * 100)}%`;
	return `${repeats ? "repeating-" : ""}radial-gradient(ellipse ${number(radiusX)}px ${number(radiusY)}px at ${center},${list(position)})`;
}

export function svgGradient(id, gradient, width, height, baseColor, baseAlpha) {
	const stops = stopsOf(gradient, baseColor, baseAlpha)
		.map(({ time, color, alpha }) => `<stop offset="${number(time)}" stop-color="rgb(${color.join(",")})" stop-opacity="${alpha}"/>`)
		.join("");
	const spread = { Clamp: "pad", Repeat: "repeat", Mirror: "reflect" }[gradient.tile];
	const scale = Math.max(0.001, gradient.scale);
	const line = lineOf(gradient, width, height);
	if (gradient.type === "Radial" || gradient.type === "Elliptical") {
		const isCircle = gradient.type === "Radial";
		const radiusX = (isCircle ? (width + height) / 4 : width / 2) * scale;
		const radiusY = (isCircle ? (width + height) / 4 : height / 2) * scale;
		return (
			`<radialGradient id="${id}" gradientUnits="userSpaceOnUse" spreadMethod="${spread}" cx="0" cy="0" r="1" ` +
			`gradientTransform="translate(${number(line.centerX)} ${number(line.centerY)}) scale(${number(radiusX)} ${number(radiusY)})">${stops}</radialGradient>`
		);
	}
	const half = (line.length * scale) / 2;
	return (
		`<linearGradient id="${id}" gradientUnits="userSpaceOnUse" spreadMethod="${spread}" ` +
		`x1="${number(line.centerX - line.directionX * half)}" y1="${number(line.centerY - line.directionY * half)}" ` +
		`x2="${number(line.centerX + line.directionX * half)}" y2="${number(line.centerY + line.directionY * half)}">${stops}</linearGradient>`
	);
}
