// Reads meshes out of our .glb files. Only what our exporter writes: plain accessors, one primitive or several per node.

const COMPONENTS = { 5120: Int8Array, 5121: Uint8Array, 5122: Int16Array, 5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array };
const WIDTHS = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4 };
const LARGEST = { 5120: 127, 5121: 255, 5122: 32767, 5123: 65535 };

// Our files hold vertex colours as sRGB numbers, the way Studio takes them (docs/CONTENT_FORMAT.md); light is added up linearly.
function linearColors(colors) {
	for (let i = 0; i < colors.data.length; i++) {
		const v = colors.data[i];
		if (i % colors.width < 3) colors.data[i] = v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
	}
	return colors;
}

export class Glb {
	static async load(url) {
		const response = await fetch(url);
		if (!response.ok) throw new Error(`cannot read ${url}`);
		return new Glb(await response.arrayBuffer());
	}

	constructor(buffer) {
		const view = new DataView(buffer);
		if (view.getUint32(0, true) !== 0x46546c67) throw new Error("not a GLB file");
		const jsonLength = view.getUint32(12, true);
		this.json = JSON.parse(new TextDecoder().decode(new Uint8Array(buffer, 20, jsonLength)));
		this.buffer = buffer;
		this.start = 20 + jsonLength + 8;
		this.nodes = new Map((this.json.nodes ?? []).map((n) => [n.name, n]));
	}

	accessor(index) {
		const accessor = this.json.accessors[index];
		const view = this.json.bufferViews[accessor.bufferView];
		const Type = COMPONENTS[accessor.componentType];
		const width = WIDTHS[accessor.type];
		const stride = view.byteStride ?? width * Type.BYTES_PER_ELEMENT;
		const offset = this.start + (view.byteOffset ?? 0) + (accessor.byteOffset ?? 0);
		const out = new Float32Array(accessor.count * width);
		const data = new DataView(this.buffer, offset);
		const read = { 5120: "getInt8", 5121: "getUint8", 5122: "getInt16", 5123: "getUint16", 5125: "getUint32", 5126: "getFloat32" }[accessor.componentType];
		const divide = accessor.normalized ? LARGEST[accessor.componentType] : 1;
		if (accessor.componentType === 5126 && stride === width * 4 && offset % 4 === 0) {
			return { width, count: accessor.count, data: new Float32Array(this.buffer, offset, accessor.count * width) };
		}
		for (let i = 0; i < accessor.count; i++) {
			for (let k = 0; k < width; k++) out[i * width + k] = data[read](i * stride + k * Type.BYTES_PER_ELEMENT, true) / divide;
		}
		return { width, count: accessor.count, data: out };
	}

	// The primitives of a mesh around its own origin: [{ position, normal, uv, color (linear), index }].
	mesh(name) {
		const node = this.nodes.get(name);
		if (!node || node.mesh === undefined) return null;
		return this.json.meshes[node.mesh].primitives.map((p) => ({
			position: this.accessor(p.attributes.POSITION),
			normal: p.attributes.NORMAL === undefined ? null : this.accessor(p.attributes.NORMAL),
			uv: p.attributes.TEXCOORD_0 === undefined ? null : this.accessor(p.attributes.TEXCOORD_0),
			color: p.attributes.COLOR_0 === undefined ? null : linearColors(this.accessor(p.attributes.COLOR_0)),
			index: p.indices === undefined ? null : this.accessor(p.indices).data,
		}));
	}
}
