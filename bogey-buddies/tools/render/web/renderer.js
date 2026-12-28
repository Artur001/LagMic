// Draws a prepared scene into pictures: shadow map, ambient occlusion, the picture itself with four samples per pixel in high
// dynamic range, bloom, and at last exposure, tone curve and colour correction in the order the engine uses.

import * as THREE from "three";

import * as GLSL from "./shaders.js";

const SHADOW_PIXELS = 4096;
const OPEN_PIXELS = 400;
const SKY_PIXELS = 64;
const LAMP_PER_BRIGHTNESS = 0.3;

// Straight up and two rings of four.
const OPEN_DIRECTIONS = [[0, 90], [0, 64], [90, 64], [180, 64], [270, 64], [45, 40], [135, 40], [225, 40], [315, 40]].map(([yaw, pitch]) => {
	const [y, p] = [yaw * (Math.PI / 180), pitch * (Math.PI / 180)];
	return new THREE.Vector3(Math.cos(y) * Math.cos(p), Math.sin(p), Math.sin(y) * Math.cos(p));
});

function depthTarget(pixels) {
	const depthTexture = new THREE.DepthTexture(pixels, pixels, THREE.UnsignedIntType);
	depthTexture.compareFunction = THREE.LessEqualCompare;
	depthTexture.minFilter = depthTexture.magFilter = THREE.LinearFilter;
	return new THREE.WebGLRenderTarget(pixels, pixels, { depthTexture, format: THREE.RedFormat, generateMipmaps: false });
}

// Turns -1..1 of a camera's picture into 0..1.
const TO_TEXTURE = new THREE.Matrix4().set(0.5, 0, 0, 0.5, 0, 0.5, 0, 0.5, 0, 0, 0.5, 0.5, 0, 0, 0, 1);

// A camera far out in this direction that sees the whole sphere.
function outsideCamera(sphere, direction) {
	const { radius, center } = sphere;
	const camera = new THREE.OrthographicCamera(-radius, radius, radius, -radius, 0, radius * 4);
	camera.position.copy(center).addScaledVector(direction, radius * 2);
	const steep = Math.abs(direction.y) > 0.99;
	camera.up.set(steep ? 1 : 0, steep ? 0 : 1, 0);
	camera.lookAt(center);
	camera.updateMatrixWorld();
	return camera;
}

const colorTarget = (width, height, options = {}) =>
	new THREE.WebGLRenderTarget(width, height, { type: THREE.HalfFloatType, depthBuffer: false, generateMipmaps: false, ...options });

export class Renderer {
	constructor() {
		this.gl = new THREE.WebGLRenderer({ antialias: false, preserveDrawingBuffer: true, alpha: false });
		this.gl.autoClear = false;
		this.gl.sortObjects = true;
		this.gl.info.autoReset = false;
		document.body.append(this.gl.domElement);

		const uniform = (value) => ({ value });
		// Shared by every material that is lit; the objects are referenced, not copied.
		this.shared = {
			sunDirection: uniform(new THREE.Vector3()), dayAmount: uniform(1), lowSun: uniform(0), twilight: uniform(0),
			hazeColor: uniform(new THREE.Vector3()), hazeDecay: uniform(new THREE.Vector3()), hazeParams: uniform(new THREE.Vector4()),
			cloudParams: uniform(new THREE.Vector4()), cloudColor: uniform(new THREE.Vector3()), bodies: uniform(new THREE.Vector4()),
			skyImage: uniform(null), skyImageOn: uniform(0),
			lightDirection: uniform(new THREE.Vector3(0, 1, 0)), sunLight: uniform(new THREE.Vector3()), backLight: uniform(new THREE.Vector3()),
			ambientLight: uniform(new THREE.Vector3()), outdoorLight: uniform(new THREE.Vector3()), environment: uniform(new THREE.Vector4()),
			skyIrradiance: uniform(Array.from({ length: 9 }, () => new THREE.Vector3())), skyReflection: uniform(null),
			shadowMap: uniform(null), shadowMatrix: uniform(new THREE.Matrix4()), shadowSize: uniform(new THREE.Vector4()),
			occlusionMap: uniform(null), geometryMap: uniform(null),
			lampPosition: uniform(Array.from({ length: GLSL.MAX_LAMPS }, () => new THREE.Vector4())),
			lampColor: uniform(Array.from({ length: GLSL.MAX_LAMPS }, () => new THREE.Vector4())), lampCount: uniform(0),
			lampAim: uniform(Array.from({ length: GLSL.MAX_LAMPS }, () => new THREE.Vector4())),
			shadeMaps: uniform(null), reliefMaps: uniform(null),
		};

		this.triangle = new THREE.BufferGeometry();
		this.triangle.setAttribute("position", new THREE.BufferAttribute(new Float32Array([-1, -1, 0, 3, -1, 0, -1, 3, 0]), 3));
		this.screenCamera = new THREE.Camera();
		this.screenScene = new THREE.Scene();
		this.screenMesh = new THREE.Mesh(this.triangle);
		this.screenMesh.frustumCulled = false;
		this.screenScene.add(this.screenMesh);

		this.rays = uniform(new THREE.Matrix3());
		this.eye = uniform(new THREE.Vector3());
		this.open = {
			openMap: uniform(null), openMatrix: uniform(OPEN_DIRECTIONS.map(() => new THREE.Matrix4())), openDirection: uniform(OPEN_DIRECTIONS), openWidth: uniform(0),
		};
		this.materials = {
			sky: this.screenMaterial(GLSL.SKY_FRAGMENT, { ...this.shared, viewRays: this.rays }, { depthTest: true, depthFunc: THREE.LessEqualDepth }),
			skyFace: this.screenMaterial(GLSL.SKY_FACE_FRAGMENT, { ...this.shared, viewRays: this.rays }),
			occlusion: this.screenMaterial(GLSL.OCCLUSION_FRAGMENT, {
				...this.open, geometryMap: this.shared.geometryMap, viewRays: this.rays, cameraPosition: this.eye,
				lens: uniform(new THREE.Vector4()), turnToWorld: uniform(new THREE.Matrix3()),
			}),
			occlusionBlur: this.screenMaterial(GLSL.OCCLUSION_BLUR_FRAGMENT, { source: uniform(null), geometryMap: this.shared.geometryMap }),
			bloom: this.screenMaterial(GLSL.BLOOM_FRAGMENT, { source: uniform(null), pixel: uniform(new THREE.Vector2()), mode: uniform(new THREE.Vector2()) }),
			final: this.screenMaterial(GLSL.FINAL_FRAGMENT, {
				source: uniform(null), bloomMaps: uniform([]), bloomWeights: uniform(new THREE.Vector4()), bloomWeightLast: uniform(0),
				exposure: uniform(1), grading: uniform(new THREE.Vector4()), tint: uniform(new THREE.Vector3(1, 1, 1)),
			}),
			depth: this.solidMaterial(GLSL.DEPTH_VERTEX, GLSL.DEPTH_FRAGMENT, {}),
			shadow: this.solidMaterial(GLSL.DEPTH_VERTEX, GLSL.SHADOW_FRAGMENT, {}, { side: THREE.DoubleSide, colorWrite: false }),
		};

		this.shadowTarget = depthTarget(SHADOW_PIXELS);
		this.shared.shadowMap.value = this.shadowTarget.depthTexture;
		this.openTarget = depthTarget(OPEN_PIXELS * 3);
		this.open.openMap.value = this.openTarget.depthTexture;
		this.skyTarget = new THREE.WebGLCubeRenderTarget(SKY_PIXELS, {
			type: THREE.HalfFloatType, generateMipmaps: true, minFilter: THREE.LinearMipmapLinearFilter, depthBuffer: false,
		});
		this.shared.skyReflection.value = this.skyTarget.texture;
	}

	screenMaterial(fragmentShader, uniforms, options = {}) {
		return new THREE.RawShaderMaterial({
			glslVersion: THREE.GLSL3, vertexShader: GLSL.SKY_VERTEX, fragmentShader, uniforms, depthTest: false, depthWrite: false, ...options,
		});
	}

	solidMaterial(vertexShader, fragmentShader, uniforms, options = {}) {
		return new THREE.RawShaderMaterial({ glslVersion: THREE.GLSL3, vertexShader, fragmentShader, uniforms, ...options });
	}

	litMaterial(vertexShader, fragmentShader, uniforms = {}, options = {}) {
		return this.solidMaterial(vertexShader, fragmentShader, { ...this.shared, ...uniforms }, options);
	}

	screenPass(material, target) {
		this.screenMesh.material = material;
		this.gl.setRenderTarget(target);
		this.gl.render(this.screenScene, this.screenCamera);
	}

	// light: result of lighting.resolve(); lamps: [{ at, color (linear), range, brightness }]
	setLight(light, lamps, { fogStart = 0, skyPictures = null } = {}) {
		const u = this.shared;
		u.skyImage.value = skyPictures;
		u.skyImageOn.value = skyPictures ? 1 : 0;
		u.sunDirection.value.fromArray(light.sun);
		u.dayAmount.value = light.day;
		u.lowSun.value = light.low;
		u.twilight.value = light.twilight;
		u.hazeColor.value.fromArray(light.haze.color);
		u.hazeDecay.value.fromArray(light.haze.decay);
		const air = light.Atmosphere;
		u.hazeParams.value.set(air.Density, air.Offset, air.Glare, air.Haze);
		const { Clouds: clouds, Sky: sky, Lighting: general } = light;
		u.cloudParams.value.set(clouds.Cover, clouds.Density, clouds.Enabled ? 1 : 0, sky.CelestialBodiesShown ? sky.StarCount / 60000 : 0);
		u.cloudColor.value.fromArray(light.cloudColor);
		const radius = (size) => Math.cos((size / 2) * (Math.PI / 180));
		const shown = sky.CelestialBodiesShown ? 1 : 0;
		u.bodies.value.set(radius(sky.SunAngularSize), radius(sky.MoonAngularSize * 0.6), sky.SunAngularSize > 0 ? 12 * shown : 0, sky.MoonAngularSize > 0 ? 0.9 * shown : 0);
		u.lightDirection.value.fromArray(light.direction);
		u.sunLight.value.fromArray(light.sunColor);
		u.backLight.value.fromArray(light.backColor);
		u.ambientLight.value.fromArray(light.ambient);
		u.outdoorLight.value.fromArray(light.outdoorAmbient);
		u.environment.value.set(general.EnvironmentDiffuseScale, general.EnvironmentSpecularScale, general.ShadowSoftness, fogStart);
		this.setLamps(lamps);
		this.light = light;
		this.drawSky();
	}

	setLamps(lamps) {
		const u = this.shared;
		u.lampCount.value = Math.min(lamps.length, GLSL.MAX_LAMPS);
		lamps.slice(0, GLSL.MAX_LAMPS).forEach((lamp, i) => {
			u.lampPosition.value[i].set(...lamp.at, lamp.range);
			u.lampColor.value[i].set(...lamp.color.map((c) => c * lamp.brightness * LAMP_PER_BRIGHTNESS), 0);
			u.lampAim.value[i].set(...(lamp.aim ?? [0, 0, 0]), lamp.aim ? Math.cos((lamp.angle / 2) * (Math.PI / 180)) : -2);
		});
	}

	// The sky as a small cube picture for reflections, and as light from all sides.
	drawSky() {
		const faces = [
			[0, 0, -1, 0, -1, 0, 1, 0, 0], [0, 0, 1, 0, -1, 0, -1, 0, 0], [1, 0, 0, 0, 0, 1, 0, 1, 0],
			[1, 0, 0, 0, 0, -1, 0, -1, 0], [1, 0, 0, 0, -1, 0, 0, 0, 1], [-1, 0, 0, 0, -1, 0, 0, 0, -1],
		];
		const reflection = this.shared.skyReflection.value;
		this.shared.skyReflection.value = null; // a picture cannot be read while it is drawn
		const sums = Array.from({ length: 9 }, () => [0, 0, 0]);
		let total = 0;
		const pixels = new Uint16Array(SKY_PIXELS * SKY_PIXELS * 4);
		faces.forEach((m, face) => {
			this.rays.value.fromArray(m);
			this.screenMesh.material = this.materials.skyFace;
			this.gl.setRenderTarget(this.skyTarget, face);
			this.gl.render(this.screenScene, this.screenCamera);
			this.gl.readRenderTargetPixels(this.skyTarget, 0, 0, SKY_PIXELS, SKY_PIXELS, pixels, face);
			for (let y = 0; y < SKY_PIXELS; y += 2) {
				for (let x = 0; x < SKY_PIXELS; x += 2) {
					const s = ((x + 0.5) / SKY_PIXELS) * 2 - 1;
					const t = ((y + 0.5) / SKY_PIXELS) * 2 - 1;
					const length = Math.sqrt(1 + s * s + t * t);
					const weight = 1 / length ** 3;
					const [dx, dy, dz] = [0, 1, 2].map((r) => (m[r] * s + m[3 + r] * t + m[6 + r]) / length);
					const basis = [1, dy, dz, dx, dx * dy, dy * dz, 3 * dz * dz - 1, dx * dz, dx * dx - dy * dy];
					const at = (y * SKY_PIXELS + x) * 4;
					const color = [0, 1, 2].map((c) => THREE.DataUtils.fromHalfFloat(pixels[at + c]));
					basis.forEach((b, i) => color.forEach((c, k) => (sums[i][k] += c * b * weight)));
					total += weight;
				}
			}
		});
		this.shared.skyReflection.value = reflection;
		// Squares of the spherical harmonics' factors times the cosine lobe's share of each band.
		const factors = [0.0795775, 0.159155, 0.159155, 0.159155, 0.298416, 0.298416, 0.0248680, 0.298416, 0.0746039];
		sums.forEach((sum, i) => {
			this.shared.skyIrradiance.value[i].fromArray(sum.map((v) => (v * 4 * Math.PI * factors[i]) / total));
		});
	}

	// Shadow map and sky visibility for the whole scene: `sphere` must contain everything that throws shadows.
	drawShadows(scene, sphere) {
		const on = this.light.Lighting.GlobalShadows !== false;
		const u = this.shared;
		u.shadowSize.value.set(1 / SHADOW_PIXELS, (sphere.radius * 2) / SHADOW_PIXELS, on ? 1 : 0, 0);
		this.open.openWidth.value = on ? sphere.radius * 2 : 0;
		if (!on) return;
		const casts = (mesh) => mesh.userData.shadow;
		const take = (target, direction, matrix) => {
			const camera = outsideCamera(sphere, direction);
			this.gl.setRenderTarget(target);
			this.renderWith(scene, camera, this.materials.shadow, casts);
			matrix.copy(TO_TEXTURE).multiply(camera.projectionMatrix).multiply(camera.matrixWorldInverse);
		};
		for (const target of [this.shadowTarget, this.openTarget]) {
			this.gl.setRenderTarget(target);
			this.gl.clear(true, true, false);
		}
		take(this.shadowTarget, u.lightDirection.value, u.shadowMatrix.value);
		OPEN_DIRECTIONS.forEach((direction, i) => {
			this.openTarget.viewport.set((i % 3) * OPEN_PIXELS, Math.floor(i / 3) * OPEN_PIXELS, OPEN_PIXELS, OPEN_PIXELS);
			take(this.openTarget, direction, this.open.openMatrix.value[i]);
		});
		this.openTarget.viewport.set(0, 0, OPEN_PIXELS * 3, OPEN_PIXELS * 3);
	}

	// For films: the shadows of everything that stands still, kept for all pictures ...
	keepShadows(scene, sphere) {
		this.drawShadows(scene, sphere);
		this.keptTarget ??= depthTarget(SHADOW_PIXELS);
		this.gl.initRenderTarget(this.keptTarget);
		this.copyShadows(this.shadowTarget, this.keptTarget);
	}

	// ... and those of the moving things on top of them.
	addShadows(moving, sphere) {
		if (!this.shared.shadowSize.value.z) return;
		this.copyShadows(this.keptTarget, this.shadowTarget);
		this.gl.setRenderTarget(this.shadowTarget);
		this.renderWith(moving, outsideCamera(sphere, this.shared.lightDirection.value), this.materials.shadow, (mesh) => mesh.userData.shadow);
	}

	copyShadows(from, to) {
		const gl = this.gl.getContext();
		const buffer = (target) => this.gl.properties.get(target).__webglFramebuffer;
		gl.bindFramebuffer(gl.READ_FRAMEBUFFER, buffer(from));
		gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, buffer(to));
		gl.blitFramebuffer(0, 0, SHADOW_PIXELS, SHADOW_PIXELS, 0, 0, SHADOW_PIXELS, SHADOW_PIXELS, gl.DEPTH_BUFFER_BIT, gl.NEAREST);
		this.gl.resetState();
	}

	renderWith(scene, camera, material, wanted) {
		const hidden = [];
		scene.traverse((node) => {
			if (node.isMesh || node.isLineSegments) {
				if (node.visible && !wanted(node)) {
					node.visible = false;
					hidden.push(node);
				}
			}
		});
		scene.overrideMaterial = material;
		this.gl.render(scene, camera);
		scene.overrideMaterial = null;
		for (const node of hidden) node.visible = true;
	}

	resize(width, height) {
		if (this.size?.[0] === width && this.size?.[1] === height) return;
		this.size = [width, height];
		this.gl.setSize(width, height, false);
		for (const target of this.targets ?? []) target.dispose();
		const half = [Math.ceil(width / 2), Math.ceil(height / 2)];
		this.picture = colorTarget(width, height, { depthBuffer: true, samples: 4 });
		this.geometry = colorTarget(...half, { depthBuffer: true, minFilter: THREE.NearestFilter, magFilter: THREE.NearestFilter });
		this.occlusion = [0, 1].map(() => colorTarget(...half, { type: THREE.UnsignedByteType }));
		this.bloom = [1, 2, 3, 4, 5].map((n) => colorTarget(Math.max(2, width >> n), Math.max(2, height >> n)));
		this.targets = [this.picture, this.geometry, ...this.occlusion, ...this.bloom];
	}

	// Draws one view into the canvas. camera: a THREE camera; overlay: optional second scene drawn on top without effects.
	draw(scene, camera, width, height, overlay) {
		this.resize(width, height);
		camera.updateMatrixWorld();

		this.gl.setRenderTarget(this.geometry);
		this.gl.setClearColor(0x000000, 0);
		this.gl.clear(true, true, false);
		this.renderWith(scene, camera, this.materials.depth, (mesh) => mesh.userData.solid);
		const tangent = Math.tan((camera.fov / 2) * (Math.PI / 180));
		const wide = tangent * (width / height);
		const m = camera.matrixWorld.elements;
		this.rays.value.set(m[0] * wide, m[4] * tangent, -m[8], m[1] * wide, m[5] * tangent, -m[9], m[2] * wide, m[6] * tangent, -m[10]);
		this.eye.value.setFromMatrixPosition(camera.matrixWorld);
		const { occlusion, occlusionBlur } = this.materials;
		this.shared.geometryMap.value = this.geometry.texture;
		occlusion.uniforms.lens.value.set(wide, tangent, 1.4, 0.9);
		occlusion.uniforms.turnToWorld.value.setFromMatrix4(camera.matrixWorld);
		this.screenPass(occlusion, this.occlusion[0]);
		occlusionBlur.uniforms.source.value = this.occlusion[0].texture;
		this.screenPass(occlusionBlur, this.occlusion[1]);
		this.shared.occlusionMap.value = this.occlusion[1].texture;

		this.sky ??= this.makeSky();
		if (!scene.getObjectByName("sky") && scene.userData.sky !== false) scene.add(this.sky);
		if (scene.userData.background) this.gl.setClearColor(scene.userData.background, 1);
		this.gl.setRenderTarget(this.picture);
		this.gl.clear(true, true, false);
		this.gl.render(scene, camera);
		this.finish(width, height);
		if (overlay) {
			this.gl.setRenderTarget(null);
			this.gl.render(overlay, camera);
		}
	}

	// Darkens everything drawn before it.
	dimmer(amount) {
		const material = this.screenMaterial(GLSL.DIM_FRAGMENT, { amount: { value: amount } }, { transparent: true });
		const mesh = new THREE.Mesh(this.triangle.clone(), material);
		mesh.frustumCulled = false;
		mesh.renderOrder = -1;
		return mesh;
	}

	makeSky() {
		const mesh = new THREE.Mesh(this.triangle, this.materials.sky);
		mesh.name = "sky";
		mesh.frustumCulled = false;
		mesh.renderOrder = 1; // after everything solid, before water and glass
		return mesh;
	}

	finish() {
		const { bloom, final } = this.materials;
		const { Bloom, ColorCorrection } = this.light;
		let source = this.picture;
		this.bloom.forEach((target, i) => {
			bloom.uniforms.source.value = source.texture;
			bloom.uniforms.pixel.value.set(0.5 / source.width, 0.5 / source.height);
			bloom.uniforms.mode.value.set(Bloom.Threshold, i === 0 ? 1 : 0);
			this.screenPass(bloom, target);
			source = target;
		});
		const u = final.uniforms;
		u.source.value = this.picture.texture;
		u.bloomMaps.value = this.bloom.map((t) => t.texture);
		const strength = Bloom.Enabled === false ? 0 : Bloom.Intensity;
		const spread = Math.min(1, Bloom.Size / 56);
		const weights = [0.5 - 0.3 * spread, 0.3, 0.2 + 0.05 * spread, 0.05 + 0.25 * spread, 0.3 * spread * spread].map((w) => w * strength * 0.5);
		u.bloomWeights.value.set(...weights.slice(0, 4));
		u.bloomWeightLast.value = weights[4];
		u.exposure.value = this.light.exposure;
		const on = ColorCorrection.Enabled === false ? 0 : 1;
		u.grading.value.set(ColorCorrection.Brightness * on, ColorCorrection.Contrast * on, ColorCorrection.Saturation * on, this.light.flat ? 1 : 0);
		u.tint.value.set(...(on ? this.light.tint : [1, 1, 1]));
		this.screenPass(final, null);
	}
}
