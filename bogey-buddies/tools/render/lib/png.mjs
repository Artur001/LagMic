// Writes PNG files without any library.

import zlib from "node:zlib";

const crcTable = new Int32Array(256).map((_, n) => {
	let c = n;
	for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
	return c;
});

function chunk(type, data) {
	const body = Buffer.concat([Buffer.from(type, "ascii"), data]);
	let crc = -1;
	for (const byte of body) crc = crcTable[(crc ^ byte) & 255] ^ (crc >>> 8);
	const out = Buffer.alloc(body.length + 8);
	out.writeUInt32BE(data.length, 0);
	body.copy(out, 4);
	out.writeUInt32BE((crc ^ -1) >>> 0, body.length + 4);
	return out;
}

// pixels: rows from the top, `channels` bytes each (3 = RGB, 4 = RGBA).
export function encodePng(pixels, width, height, channels = 4) {
	const header = Buffer.alloc(13);
	header.writeUInt32BE(width, 0);
	header.writeUInt32BE(height, 4);
	header.set([8, channels === 4 ? 6 : 2, 0, 0, 0], 8);
	const stride = width * channels;
	const raw = Buffer.alloc((stride + 1) * height);
	for (let y = 0; y < height; y++) {
		raw[y * (stride + 1)] = 1; // each byte as difference to its left neighbour, compresses well
		for (let x = 0; x < stride; x++) {
			const at = y * stride + x;
			raw[y * (stride + 1) + 1 + x] = pixels[at] - (x >= channels ? pixels[at - channels] : 0);
		}
	}
	const signature = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
	return Buffer.concat([signature, chunk("IHDR", header), chunk("IDAT", zlib.deflateSync(raw, { level: 6 })), chunk("IEND", Buffer.alloc(0))]);
}
