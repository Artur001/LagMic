// The GLSL behind every picture. One lighting model for parts, meshes, land and water, so that they always match.

export const SKY = /* glsl */ `
uniform vec3 sunDirection;
uniform float dayAmount;
uniform float lowSun;
uniform float twilight;
uniform vec3 hazeColor;
uniform vec3 hazeDecay;
uniform vec4 hazeParams; // density, offset, glare, haze
uniform vec4 cloudParams; // cover, density, enabled, stars
uniform vec3 cloudColor;
uniform vec4 bodies; // cosine of the sun's and moon's radius, brightness of both
uniform sampler2DArray skyImage; // the six pictures of the Sky object: front, left, back, right, up, down
uniform float skyImageOn;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

float cloudShape(vec3 p) {
	return noise3(p) * 0.5 + noise3(p * 2.1 + 3.1) * 0.27 + noise3(p * 4.3 + 7.7) * 0.15 + noise3(p * 9.1) * 0.08;
}

// The default sky without sun, clouds and stars. Its day colours were read off official pictures: elevation in degrees.
vec3 skyGradient(vec3 d) {
	float e = degrees(asin(clamp(d.y, -1.0, 1.0)));
	float up = max(e, 0.0);
	vec3 day = vec3(0.016 + 0.316 * exp(-up / 11.6), 0.075 + 0.46 * exp(-pow(up / 18.0, 1.25)), 0.68 - 0.27 * smoothstep(15.0, 80.0, up));
	day = mix(day, vec3(0.45, 0.61, 0.70), smoothstep(0.0, -4.0, e));
	vec3 night = mix(vec3(0.013, 0.022, 0.050), vec3(0.003, 0.005, 0.018), smoothstep(0.0, 45.0, up));
	float side = 0.5 + 0.5 * dot(normalize(d.xz + 1e-5), normalize(sunDirection.xz + 1e-5));
	vec3 glow = mix(vec3(0.16, 0.13, 0.24), vec3(0.75, 0.33, 0.16), side) * exp(-up / 14.0);
	return mix(night, day, dayAmount) + glow * twilight;
}

// Colour of the air itself: Color, away from the sun turning into Decay (only with Glare), orange around a low sun.
vec3 hazeTint(vec3 d) {
	float s = dot(d, sunDirection);
	float away = smoothstep(0.6, -0.5, s) * min(1.0, hazeParams.z);
	vec3 tint = mix(hazeColor, hazeDecay, away);
	vec3 sunset = mix(vec3(1.0), vec3(0.62, 0.66, 0.85), lowSun * (1.0 - smoothstep(-0.2, 0.9, s)));
	vec3 level = mix(vec3(0.05, 0.055, 0.07), 0.95 * sunset, dayAmount);
	float lobe = pow(max(s, 0.0), 14.0) * 0.55 + pow(max(s, 0.0), 90.0) * 0.8;
	vec3 warm = mix(vec3(1.0, 0.95, 0.85), vec3(1.0, 0.52, 0.16), lowSun);
	return tint * level + warm * lobe * dayAmount * (0.35 + 0.5 * hazeParams.z) * min(1.0, hazeParams.w);
}

// How much of the sky the haze covers in this direction.
float hazeCover(vec3 d) {
	return 1.0 - exp(-1.1 * hazeParams.w * exp(-max(d.y, 0.0) * 12.0 / max(0.4, hazeParams.w * hazeParams.w)));
}

vec3 withClouds(vec3 color, vec3 d) {
	if (cloudParams.z < 0.5 || d.y < 0.01) return color;
	vec2 plane = d.xz / (d.y + 0.12) * 1.6;
	float shape = cloudShape(vec3(plane, 1.7));
	float edge = 1.0 - cloudParams.x;
	float cover = smoothstep(edge, edge + 0.34, shape + 0.12) * clamp(cloudParams.y * 1.5, 0.0, 1.0) * smoothstep(0.01, 0.18, d.y);
	float relief = 0.72 + 0.5 * noise3(vec3(plane * 2.0 + sunDirection.xz * 0.4, 5.0));
	vec3 sunny = mix(vec3(0.95), vec3(1.0, 0.70, 0.52), max(twilight, lowSun * lowSun * 0.6)) * mix(0.035, 1.0, dayAmount);
	return mix(color, cloudColor * sunny * relief, cover);
}

// The engine's order: whoever looks along -Z sees the front and, turning right, left, back and right. The bottom edge of the
// upper picture and the top edge of the lower one touch the left picture (+X).
vec3 skyPicture(vec3 d, float blur) {
	vec3 a = abs(d);
	vec3 at; // right, down and forward as seen in the picture
	float face;
	if (a.y > max(a.x, a.z)) {
		face = d.y > 0.0 ? 4.0 : 5.0;
		at = vec3(d.z, d.y > 0.0 ? d.x : -d.x, a.y);
	} else if (a.z > a.x) {
		face = d.z < 0.0 ? 0.0 : 2.0;
		at = vec3(d.z < 0.0 ? d.x : -d.x, -d.y, a.z);
	} else {
		face = d.x > 0.0 ? 1.0 : 3.0;
		at = vec3(d.x > 0.0 ? d.z : -d.z, -d.y, a.x);
	}
	vec3 texel = textureLod(skyImage, vec3(at.xy / at.z * 0.5 + 0.5, face), blur).rgb;
	return pow(texel, vec3(2.2));
}

vec3 skyColor(vec3 d) {
	vec3 color = skyImageOn > 0.5 ? skyPicture(d, 0.0) : skyGradient(d);
	return mix(withClouds(color, d), hazeTint(d), hazeCover(d));
}

// The colour things fade into: the sky behind them, without the cost of clouds.
vec3 skyBehind(vec3 d) {
	vec3 color = skyImageOn > 0.5 ? skyPicture(d, 5.0) : skyGradient(d);
	return mix(color, hazeTint(d), hazeCover(d));
}

vec3 skyWithBodies(vec3 d) {
	vec3 color = skyColor(d);
	float horizon = smoothstep(-0.02, 0.02, d.y);
	float s = dot(d, sunDirection);
	float veil = 1.0 - 0.6 * hazeCover(d);
	color += vec3(1.0, 0.97, 0.90) * smoothstep(bodies.x - 0.0007, bodies.x + 0.0007, s) * bodies.z * horizon * veil;
	color += mix(vec3(1.0, 0.98, 0.95), vec3(1.0, 0.7, 0.4), lowSun) * pow(max(s, 0.0), 160.0) * 0.35 * dayAmount * min(1.0, bodies.z);
	color += vec3(0.85, 0.9, 1.0) * smoothstep(bodies.y - 0.0004, bodies.y + 0.0004, -s) * bodies.w * horizon * veil;
	if (cloudParams.w > 0.0 && dayAmount < 0.9) {
		vec3 cell = floor(d * 190.0);
		float star = hash13(cell + 0.5);
		vec3 inside = fract(d * 190.0) - 0.5;
		float bright = step(1.0 - cloudParams.w, star) * smoothstep(0.32, 0.05, length(inside));
		color += vec3(0.9, 0.95, 1.0) * bright * (0.3 + 0.9 * fract(star * 977.0)) * (1.0 - dayAmount) * horizon;
	}
	return color;
}
`;

const LIGHTS = 24;
export const SKY_DIRECTIONS = 9;

export const SHADING = /* glsl */ `
uniform vec3 cameraPosition;
uniform vec3 lightDirection;
uniform vec3 sunLight;
uniform vec3 backLight;
uniform vec3 ambientLight;
uniform vec3 outdoorLight;
uniform vec4 environment; // diffuse scale, specular scale, shadow softness, fog start
uniform vec3 skyIrradiance[9];
uniform samplerCube skyReflection;
uniform highp sampler2DShadow shadowMap;
uniform mat4 shadowMatrix;
uniform vec4 shadowSize; // 1 / pixels, studs per pixel, on or off, 0
uniform sampler2D occlusionMap;
uniform sampler2D geometryMap;
uniform vec4 lampPosition[${LIGHTS}];
uniform vec4 lampColor[${LIGHTS}];
uniform vec4 lampAim[${LIGHTS}]; // direction, cosine of the cone's edge (-2 = shines everywhere)
uniform int lampCount;

vec3 irradiance(vec3 n) {
	return max(vec3(0.0), skyIrradiance[0] + skyIrradiance[1] * n.y + skyIrradiance[2] * n.z + skyIrradiance[3] * n.x
		+ skyIrradiance[4] * (n.x * n.y) + skyIrradiance[5] * (n.y * n.z) + skyIrradiance[6] * (3.0 * n.z * n.z - 1.0)
		+ skyIrradiance[7] * (n.x * n.z) + skyIrradiance[8] * (n.x * n.x - n.y * n.y));
}

float sunlit(vec3 position, vec3 normal) {
	if (shadowSize.z < 0.5) return 1.0;
	float slope = 1.0 - clamp(dot(normal, lightDirection), 0.0, 1.0);
	vec4 p = shadowMatrix * vec4(position + normal * shadowSize.y * (1.0 + 2.5 * slope), 1.0);
	if (any(greaterThan(abs(p.xyz - 0.5), vec3(0.5)))) return 1.0;
	float radius = max(1.0, (0.06 + environment.z * 0.7) / shadowSize.y) * shadowSize.x;
	float lit = 0.0;
	for (int i = 0; i < 12; i++) {
		float r = sqrt((float(i) + 0.5) / 12.0);
		float a = float(i) * 2.39996;
		lit += texture(shadowMap, vec3(p.xy + vec2(cos(a), sin(a)) * r * radius, p.z));
	}
	return lit / 12.0;
}

// Occlusion (x) and visible share of the sky (y), from the picture of half size: the four texels around, without those that
// belong to something nearer or further away.
vec2 surroundings() {
	vec2 at = gl_FragCoord.xy * 0.5 - 0.5;
	ivec2 corner = ivec2(floor(at));
	vec2 f = at - vec2(corner);
	ivec2 last = textureSize(occlusionMap, 0) - 1;
	float depth = 1.0 / gl_FragCoord.w;
	vec2 sum = vec2(0.0);
	float total = 0.0;
	for (int i = 0; i < 4; i++) {
		ivec2 step = ivec2(i & 1, i >> 1);
		ivec2 texel = clamp(corner + step, ivec2(0), last);
		float near = max(1.0 - abs(texelFetch(geometryMap, texel, 0).w - depth) / (0.02 * depth + 0.15), 0.002);
		float w = (step.x == 1 ? f.x : 1.0 - f.x) * (step.y == 1 ? f.y : 1.0 - f.y) * near + 1e-5;
		sum += texelFetch(occlusionMap, texel, 0).xy * w;
		total += w;
	}
	return sum / total;
}

vec3 fresnel(vec3 f0, float rough, float nv) {
	vec4 c = rough * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
	float a = min(c.x * c.x, exp2(-9.28 * nv)) * c.x + c.y;
	vec2 ab = vec2(-1.04, 1.04) * a + c.zw;
	return f0 * ab.x + ab.y;
}

float highlight(vec3 n, vec3 v, vec3 l, float rough) {
	vec3 h = normalize(l + v);
	float a = max(rough * rough, 0.02);
	float nh = max(dot(n, h), 0.0);
	float lh = max(dot(l, h), 0.05);
	float d = nh * nh * (a * a - 1.0) + 1.0;
	return min(a * a / (3.14159 * d * d) / (4.0 * lh * lh * (rough + 0.5)), 60.0);
}

struct Surface {
	vec3 color;
	vec3 normal;
	vec3 flatNormal;
	float rough;
	float metal;
	float reflectance;
	vec3 glow;
	float shade;
};

vec3 lit(Surface s, vec3 position) {
	vec3 v = normalize(cameraPosition - position);
	float nv = max(dot(s.normal, v), 0.001);
	vec2 around = surroundings();
	float occlusion = around.x * s.shade;
	float sky = around.y;
	float facing = dot(s.normal, lightDirection);
	float open = dot(s.flatNormal, lightDirection) > 0.0 ? sunlit(position, s.flatNormal) : 0.0;
	vec3 sun = sunLight * open;
	// Covered places only get Ambient, open ones OutdoorAmbient and the light of the sky picture.
	vec3 ambient = mix(ambientLight, outdoorLight, sky) * (1.0 + 0.2 * s.normal.y) + irradiance(s.normal) * (environment.x * 0.7 * sky);
	vec3 diffuse = sun * max(facing, 0.0) + backLight * max(-facing, 0.0) * sky + ambient * occlusion;
	vec3 f0 = mix(vec3(0.04), s.color, s.metal);
	vec3 shine = sun * max(facing, 0.0) * highlight(s.normal, v, lightDirection, s.rough) * f0;
	for (int i = 0; i < lampCount; i++) {
		vec3 d = lampPosition[i].xyz - position;
		float distance = length(d);
		float reach = clamp(1.0 - distance / lampPosition[i].w, 0.0, 1.0);
		if (reach <= 0.0) continue;
		d /= max(distance, 0.001);
		vec3 lamp = lampColor[i].rgb * pow(reach, 1.35);
		if (lampAim[i].w > -1.5) lamp *= smoothstep(lampAim[i].w - 0.06, lampAim[i].w + 0.06, dot(-d, lampAim[i].xyz));
		diffuse += lamp * max(dot(s.normal, d) * 0.9 + 0.1, 0.0) * occlusion;
		shine += lamp * max(dot(s.normal, d), 0.0) * highlight(s.normal, v, d, s.rough) * f0;
	}
	vec3 mirror = reflect(-v, s.normal);
	vec3 reflected = textureLod(skyReflection, mirror, s.rough * 6.0).rgb * occlusion * mix(0.25, 1.0, sky);
	shine += reflected * fresnel(f0, s.rough, nv) * environment.y;
	vec3 color = s.color * (1.0 - s.metal * 0.85) * diffuse + shine;
	color = mix(color, reflected, clamp(s.reflectance, 0.0, 1.0));
	return color + s.glow;
}

// Distance haze of the Atmosphere object: things fade into the sky behind them, with a high Offset into the plain air colour.
vec3 fogged(vec3 color, vec3 position) {
	if (hazeParams.x < 0.001) return color;
	vec3 ray = position - cameraPosition;
	float distance = max(length(ray) - environment.w, 0.0);
	float amount = 1.0 - exp(-distance * 0.00054 * pow(hazeParams.x / 0.3, 4.7));
	vec3 d = normalize(ray);
	return mix(color, mix(skyBehind(d), hazeTint(d) * 0.6, smoothstep(0.0, 1.0, hazeParams.y)), amount);
}

vec3 bump(vec3 n, vec3 position, vec2 uv, vec3 texel) {
	vec3 dp1 = dFdx(position);
	vec3 dp2 = dFdy(position);
	vec2 du1 = dFdx(uv);
	vec2 du2 = dFdy(uv);
	vec3 a = cross(dp2, n);
	vec3 b = cross(n, dp1);
	vec3 t = a * du1.x + b * du2.x;
	vec3 s = a * du1.y + b * du2.y;
	float size = max(dot(t, t), dot(s, s));
	if (size < 1e-20) return n;
	float k = inversesqrt(size);
	return normalize(t * k * texel.x - s * k * texel.y + n * texel.z);
}
`;

const HEADER = /* glsl */ `precision highp float;
precision highp int;
precision highp sampler2DArray;
precision highp samplerCube;
`;

export const PART_VERTEX = /* glsl */ `
uniform mat4 projectionMatrix;
uniform mat4 viewMatrix;
in vec3 position;
in vec3 normal;
in vec2 uv;
in vec4 color;
in vec4 surface;
in float glow;
out vec3 vPosition;
out vec3 vNormal;
out vec2 vUv;
out vec4 vColor;
flat out vec4 vSurface;
flat out float vGlow;
void main() {
	vPosition = position;
	vNormal = normal;
	vUv = uv;
	vColor = color;
	vSurface = surface;
	vGlow = glow;
	gl_Position = projectionMatrix * viewMatrix * vec4(position, 1.0);
}
`;

// surface: picture number (-1 = none), roughness, metalness, reflectance
export const PART_FRAGMENT = /* glsl */ `${HEADER}
in vec3 vPosition;
in vec3 vNormal;
in vec2 vUv;
in vec4 vColor;
flat in vec4 vSurface;
flat in float vGlow;
out vec4 outColor;
uniform sampler2DArray shadeMaps;
uniform sampler2DArray reliefMaps;
${SKY}
${SHADING}
void main() {
	Surface s;
	s.flatNormal = normalize(vNormal);
	s.normal = s.flatNormal;
	s.color = vColor.rgb;
	s.rough = vSurface.y;
	s.metal = vSurface.z;
	s.reflectance = vSurface.w;
	s.shade = 1.0;
	s.glow = vec3(0.0);
	if (vSurface.x >= 0.0) {
		vec4 shade = texture(shadeMaps, vec3(vUv, vSurface.x));
		vec3 relief = texture(reliefMaps, vec3(vUv, vSurface.x)).xyz;
		vec2 slope = relief.xy * 2.0 - 1.0;
		s.normal = bump(s.flatNormal, vPosition, vUv, vec3(slope, sqrt(max(1.0 - dot(slope, slope), 0.05))));
		s.color *= shade.r;
		s.rough = relief.z;
		s.glow = vColor.rgb * shade.b * vGlow;
	} else if (vGlow > 0.0) {
		outColor = vec4(fogged(vColor.rgb * vGlow, vPosition), vColor.a);
		return;
	}
	outColor = vec4(fogged(lit(s, vPosition), vPosition), vColor.a);
}
`;

export const LOOK_FRAGMENT = /* glsl */ `${HEADER}
in vec3 vPosition;
in vec3 vNormal;
in vec2 vUv;
in vec4 vColor;
flat in vec4 vSurface;
flat in float vGlow;
out vec4 outColor;
uniform sampler2D colorMap;
uniform sampler2D normalMap;
uniform sampler2D roughMap;
uniform sampler2D metalMap;
uniform sampler2D emissiveMap;
uniform vec4 mapsOn; // normal, rough, metal, emissive
${SKY}
${SHADING}
void main() {
	vec4 texel = texture(colorMap, vUv);
	float alpha = texel.a * vColor.a;
	if (alpha < 0.01) discard;
	Surface s;
	s.flatNormal = normalize(vNormal);
	s.normal = s.flatNormal;
	if (mapsOn.x > 0.5) s.normal = bump(s.flatNormal, vPosition, vUv, texture(normalMap, vUv).xyz * 2.0 - 1.0);
	s.color = texel.rgb * vColor.rgb;
	s.rough = mapsOn.y > 0.5 ? texture(roughMap, vUv).g : vSurface.y;
	s.metal = mapsOn.z > 0.5 ? texture(metalMap, vUv).g : vSurface.z;
	s.reflectance = vSurface.w;
	s.shade = 1.0;
	s.glow = mapsOn.w > 0.5 ? texture(emissiveMap, vUv).rgb * 2.0 : vec3(0.0);
	outColor = vec4(fogged(lit(s, vPosition), vPosition), alpha);
}
`;

export const LAND_VERTEX = /* glsl */ `
uniform mat4 projectionMatrix;
uniform mat4 viewMatrix;
in vec3 position;
in vec3 normal;
in vec3 weight;
in vec3 layers;
in vec3 axes;
out vec3 vPosition;
out vec3 vNormal;
out vec3 vWeight;
flat out vec3 vLayers;
flat out vec3 vAxes;
void main() {
	vPosition = position;
	vNormal = normal;
	vWeight = weight;
	vLayers = layers;
	vAxes = axes;
	gl_Position = projectionMatrix * viewMatrix * vec4(position, 1.0);
}
`;

// Every corner of a triangle brings its own material and projection; they blend softly towards each other.
export const LAND_FRAGMENT = /* glsl */ `${HEADER}
in vec3 vPosition;
in vec3 vNormal;
in vec3 vWeight;
flat in vec3 vLayers;
flat in vec3 vAxes;
out vec4 outColor;
uniform sampler2DArray shadeMaps;
uniform sampler2DArray reliefMaps;
uniform vec3 landColor[24];
uniform vec4 landFinish[24]; // tiles per stud, metal, glow, 0
${SKY}
${SHADING}
vec2 project(float axis) {
	if (axis < 0.5) return vec2(vPosition.z, -vPosition.y);
	if (axis < 1.5) return vec2(vPosition.x, vPosition.z);
	return vec2(vPosition.x, -vPosition.y);
}
void main() {
	Surface s;
	s.flatNormal = normalize(vNormal);
	vec3 color = vec3(0.0);
	vec3 normal = vec3(0.0);
	vec3 glow = vec3(0.0);
	float rough = 0.0;
	float total = 0.0;
	for (int i = 0; i < 3; i++) {
		int layer = int(vLayers[i] + 0.5);
		vec2 uv = project(vAxes[i]) * landFinish[layer].x;
		vec4 shade = texture(shadeMaps, vec3(uv, float(layer)));
		vec3 relief = texture(reliefMaps, vec3(uv, float(layer))).xyz;
		float w = vWeight[i] * (0.35 + shade.r);
		w = w * w;
		vec2 slope = relief.xy * 2.0 - 1.0;
		normal += w * bump(s.flatNormal, vPosition, uv, vec3(slope, sqrt(max(1.0 - dot(slope, slope), 0.05))));
		color += w * landColor[layer] * shade.r;
		glow += w * landColor[layer] * shade.b * landFinish[layer].z;
		rough += w * relief.z;
		total += w;
	}
	s.color = color / total;
	s.normal = normalize(normal);
	s.rough = rough / total;
	s.metal = 0.0;
	s.reflectance = 0.0;
	s.shade = 1.0;
	s.glow = glow / total;
	outColor = vec4(fogged(lit(s, vPosition), vPosition), 1.0);
}
`;

export const WATER_FRAGMENT = /* glsl */ `${HEADER}
in vec3 vPosition;
out vec4 outColor;
uniform vec3 waterColor;
uniform vec4 waterParams; // transparency, reflectance, wave size, time
${SKY}
${SHADING}
float wave(vec2 p) {
	float t = waterParams.w * 0.7;
	return noise3(vec3(p * 0.16, t * 0.3)) + 0.5 * noise3(vec3(p * 0.37 + 9.0, t * 0.5)) + 0.22 * noise3(vec3(p * 0.9 + 4.0, t));
}
void main() {
	vec2 p = vPosition.xz;
	float size = 0.12 + waterParams.z * 1.1;
	float h = wave(p);
	vec3 n = normalize(vec3((h - wave(p + vec2(0.35, 0.0))) * size, 0.35, (h - wave(p + vec2(0.0, 0.35))) * size));
	vec3 v = normalize(cameraPosition - vPosition);
	float nv = max(dot(n, v), 0.0);
	float f = 0.03 + 0.97 * pow(1.0 - nv, 5.0);
	vec3 mirror = reflect(-v, n);
	mirror.y = abs(mirror.y);
	vec3 reflected = textureLod(skyReflection, mirror, 1.0).rgb * environment.y;
	float open = sunlit(vPosition, vec3(0.0, 1.0, 0.0));
	vec3 body = waterColor * (sunLight * open * max(lightDirection.y, 0.0) * 0.8 + outdoorLight + irradiance(n) * environment.x);
	vec3 color = mix(body, reflected, clamp(f * waterParams.y, 0.0, 1.0));
	color += sunLight * open * min(highlight(n, v, lightDirection, 0.18), 12.0) * 0.05 * waterParams.y;
	float alpha = mix(1.0 - waterParams.x * 0.85, 1.0, f);
	outColor = vec4(fogged(color, vPosition), alpha);
}
`;

export const SKY_VERTEX = /* glsl */ `
in vec3 position;
out vec2 vScreen;
void main() {
	vScreen = position.xy;
	gl_Position = vec4(position.xy, 1.0, 1.0);
}
`;

export const SKY_FRAGMENT = /* glsl */ `${HEADER}
in vec2 vScreen;
out vec4 outColor;
uniform mat3 viewRays;
${SKY}
void main() {
	outColor = vec4(skyWithBodies(normalize(viewRays * vec3(vScreen, 1.0))), 1.0);
}
`;

// One side of the small sky picture for reflections and light from all sides.
export const SKY_FACE_FRAGMENT = /* glsl */ `${HEADER}
in vec2 vScreen;
out vec4 outColor;
uniform mat3 viewRays;
${SKY}
void main() {
	outColor = vec4(skyColor(normalize(viewRays * vec3(vScreen, 1.0))), 1.0);
}
`;

export const DEPTH_VERTEX = /* glsl */ `
uniform mat4 projectionMatrix;
uniform mat4 viewMatrix;
in vec3 position;
in vec3 normal;
out vec3 vNormal;
out float vDepth;
void main() {
	vec4 p = viewMatrix * vec4(position, 1.0);
	vNormal = mat3(viewMatrix) * normal;
	vDepth = -p.z;
	gl_Position = projectionMatrix * p;
}
`;

export const DEPTH_FRAGMENT = /* glsl */ `precision highp float;
in vec3 vNormal;
in float vDepth;
out vec4 outColor;
void main() {
	outColor = vec4(normalize(vNormal), vDepth);
}
`;

export const SHADOW_FRAGMENT = /* glsl */ `precision highp float;
out vec4 outColor;
void main() {
	outColor = vec4(1.0);
}
`;

const SCREEN = /* glsl */ `precision highp float;
in vec2 vScreen;
out vec4 outColor;
`;

// Works on the picture of half size with the normals and depths of everything solid. x: occlusion by what is within about
// 1.5 studs. y: share of the sky that can be seen. The engine works that out on a coarse grid of 4 stud cells, so covered
// places get dark softly; here it comes from depth pictures taken from nine directions. Directions behind the surface do
// not count (a free standing wall is not darker than a floor), except for undersides.
export const OCCLUSION_FRAGMENT = /* glsl */ `${SCREEN}
precision highp sampler2DShadow;
uniform sampler2D geometryMap;
uniform vec4 lens; // tangent of half the field of view (x, y), radius in studs, strength
uniform mat3 viewRays;
uniform vec3 cameraPosition;
uniform mat3 turnToWorld;
uniform sampler2DShadow openMap; // 3 x 3 depth pictures
uniform mat4 openMatrix[${SKY_DIRECTIONS}];
uniform vec3 openDirection[${SKY_DIRECTIONS}];
uniform float openWidth; // studs across one of them, 0 = off
const float REACH = 2.2; // studs over which the edge of a covered place is spread

float occlusion(vec2 uv, vec4 g, float turn) {
	vec3 p = vec3(vScreen * lens.xy, -1.0) * g.w;
	float reach = clamp(lens.z / (g.w * lens.y) * 0.5, 0.002, 0.12);
	float sum = 0.0;
	for (int i = 0; i < 12; i++) {
		float r = sqrt((float(i) + 0.5) / 12.0) * reach;
		float a = float(i) * 2.39996 + turn;
		vec2 at = uv + vec2(cos(a) * lens.y / lens.x, sin(a)) * r;
		float depth = textureLod(geometryMap, at, 0.0).w;
		if (depth <= 0.0) continue;
		vec3 d = vec3((at * 2.0 - 1.0) * lens.xy, -1.0) * depth - p;
		float l = length(d);
		sum += max(dot(g.xyz, d) / max(l, 0.001) - 0.12, 0.0) * smoothstep(lens.z * 1.6, lens.z * 0.3, l);
	}
	return clamp(1.0 - sum / 12.0 * lens.w, 0.0, 1.0);
}

float openness(vec3 position, vec3 normal, float turn) {
	if (openWidth == 0.0) return 1.0;
	float open = 0.0;
	float total = 0.0;
	float under = clamp(-normal.y * 2.0, 0.0, 1.0);
	float c = cos(turn);
	float s = sin(turn);
	for (int i = 0; i < ${SKY_DIRECTIONS}; i++) {
		vec3 d = openDirection[i];
		float facing = dot(normal, d);
		float weight = max(clamp(facing * 2.0 + 0.3, 0.0, 1.0), under);
		if (weight <= 0.0) continue;
		mat4 m = openMatrix[i];
		// How the surface runs through this depth picture, so that the wide filter does not make it cover itself.
		vec3 across = vec3(m[0].x, m[1].x, m[2].x) * openWidth;
		vec3 upward = vec3(m[0].y, m[1].y, m[2].y) * openWidth;
		vec2 slope = clamp(-vec2(dot(normal, across), dot(normal, upward)) / max(facing, 0.3), vec2(-2.0), vec2(2.0));
		vec3 p = (m * vec4(position + normal * 0.4 + d * 1.1, 1.0)).xyz;
		vec2 tile = vec2(float(i % 3), float(i / 3));
		float seen = 0.0;
		for (int k = 0; k < 4; k++) {
			float r = REACH * (0.35 + 0.2 * float(k));
			vec2 o = (k == 0 ? vec2(1, 0) : k == 1 ? vec2(-1, 0) : k == 2 ? vec2(0, 1) : vec2(0, -1)) * r;
			vec2 studs = vec2(o.x * c - o.y * s, o.x * s + o.y * c);
			vec2 at = p.xy + studs / openWidth;
			bool outside = any(greaterThan(abs(at - 0.5), vec2(0.498)));
			seen += outside ? 1.0 : texture(openMap, vec3((tile + at) / 3.0, p.z - dot(studs, slope) / (2.0 * openWidth)));
		}
		open += weight * seen * 0.25;
		total += weight;
	}
	return total > 0.0 ? open / total : 1.0;
}

void main() {
	vec2 uv = vScreen * 0.5 + 0.5;
	vec4 g = texture(geometryMap, uv);
	if (g.w <= 0.0) {
		outColor = vec4(1.0);
		return;
	}
	// A pattern of 4 x 4 pixels that the blur afterwards averages out completely.
	ivec2 cell = ivec2(gl_FragCoord.xy);
	int mixed = cell.x ^ cell.y;
	float turn = float((mixed & 1) * 8 + (cell.y & 1) * 4 + (mixed & 2) + ((cell.y >> 1) & 1)) / 16.0;
	outColor = vec4(occlusion(uv, g, turn * 6.2832), openness(cameraPosition + viewRays * vec3(vScreen, 1.0) * g.w, turnToWorld * g.xyz, turn * 1.5708), 0.0, 1.0);
}
`;

export const OCCLUSION_BLUR_FRAGMENT = /* glsl */ `${SCREEN}
uniform sampler2D source;
uniform sampler2D geometryMap;
void main() {
	ivec2 here = ivec2(gl_FragCoord.xy);
	ivec2 last = textureSize(source, 0) - 1;
	vec4 g = texelFetch(geometryMap, here, 0);
	vec2 sum = vec2(0.0);
	float total = 0.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			// The outer rows count half: together exactly one 4 x 4 pattern.
			float share = (abs(x) == 2 ? 0.5 : 1.0) * (abs(y) == 2 ? 0.5 : 1.0);
			ivec2 at = clamp(here + ivec2(x, y), ivec2(0), last);
			vec4 o = texelFetch(geometryMap, at, 0);
			float w = share * max(0.001, 1.0 - abs(o.w - g.w) / (0.03 * g.w + 0.2)) * max(0.02, dot(o.xyz, g.xyz));
			sum += texelFetch(source, at, 0).xy * w;
			total += w;
		}
	}
	outColor = vec4(sum / total, 0.0, 1.0);
}
`;

export const BLOOM_FRAGMENT = /* glsl */ `${SCREEN}
uniform sampler2D source;
uniform vec2 pixel;
uniform vec2 mode; // threshold (first step only), 1 = first step
void main() {
	vec2 uv = vScreen * 0.5 + 0.5;
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 o = vec2(i % 2 == 0 ? -1.0 : 1.0, i < 2 ? -1.0 : 1.0) * pixel;
		vec3 c = min(textureLod(source, uv + o, 0.0).rgb, vec3(24.0));
		if (mode.y > 0.5) {
			float level = max(c.r, max(c.g, c.b));
			c *= clamp((level - mode.x) / max(level, 0.001), 0.0, 1.0);
		}
		sum += c;
	}
	outColor = vec4(sum * 0.25, 1.0);
}
`;

export const FINAL_FRAGMENT = /* glsl */ `${SCREEN}
uniform sampler2D source;
uniform sampler2D bloomMaps[5];
uniform vec4 bloomWeights;
uniform float bloomWeightLast;
uniform float exposure;
uniform vec4 grading; // brightness, contrast, saturation, 1 = without tone curve
uniform vec3 tint;
vec3 toneMap(vec3 x) {
	return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}
vec3 encode(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(max(c, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}
void main() {
	vec2 uv = vScreen * 0.5 + 0.5;
	vec3 color = texture(source, uv).rgb;
	color += texture(bloomMaps[0], uv).rgb * bloomWeights.x + texture(bloomMaps[1], uv).rgb * bloomWeights.y
		+ texture(bloomMaps[2], uv).rgb * bloomWeights.z + texture(bloomMaps[3], uv).rgb * bloomWeights.w
		+ texture(bloomMaps[4], uv).rgb * bloomWeightLast;
	color = encode(mix(toneMap(color * exposure), min(color, vec3(1.0)), grading.w));
	color *= tint;
	float grey = dot(color, vec3(0.299, 0.587, 0.114));
	color = mix(vec3(grey), color, 1.0 + grading.z);
	color = (color - 0.5) * (1.0 + grading.y) + 0.5 + grading.x;
	outColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
`;

export const GLOW_VERTEX = /* glsl */ `
uniform mat4 projectionMatrix;
uniform mat4 viewMatrix;
in vec3 position;
in vec3 center;
in vec4 color;
out vec2 vUv;
out vec4 vColor;
void main() {
	vUv = position.xy;
	vColor = color;
	vec4 p = viewMatrix * vec4(center, 1.0);
	p.xy += position.xy * position.z;
	gl_Position = projectionMatrix * p;
}
`;

export const GLOW_FRAGMENT = /* glsl */ `precision highp float;
in vec2 vUv;
in vec4 vColor;
out vec4 outColor;
void main() {
	float r = length(vUv);
	float a = pow(max(1.0 - r, 0.0), 2.0);
	outColor = vec4(vColor.rgb * a, a * vColor.a);
}
`;

export const LINE_VERTEX = /* glsl */ `
uniform mat4 projectionMatrix;
uniform mat4 viewMatrix;
in vec3 position;
in vec4 color;
out vec4 vColor;
void main() {
	vColor = color;
	gl_Position = projectionMatrix * viewMatrix * vec4(position, 1.0);
}
`;

export const LINE_FRAGMENT = /* glsl */ `precision highp float;
in vec4 vColor;
out vec4 outColor;
void main() {
	outColor = vColor;
}
`;

export const MAX_LAMPS = LIGHTS;

export const DIM_FRAGMENT = /* glsl */ `${SCREEN}
uniform float amount;
void main() {
	outColor = vec4(0.0, 0.0, 0.0, amount);
}
`;

// Particles and beams: flat pictures, positions already face the camera. mode: 0 the picture, 1 plain, 2 a soft round dot.
export const SHEET_VERTEX = /* glsl */ `
uniform mat4 projectionMatrix;
uniform mat4 viewMatrix;
in vec3 position;
in vec2 uv;
in vec4 color;
out vec3 vPosition;
out vec2 vUv;
out vec4 vColor;
void main() {
	vPosition = position;
	vUv = uv;
	vColor = color;
	gl_Position = projectionMatrix * viewMatrix * vec4(position, 1.0);
}
`;

export const SHEET_FRAGMENT = /* glsl */ `precision highp float;
in vec3 vPosition;
in vec2 vUv;
in vec4 vColor;
out vec4 outColor;
uniform sampler2D picture;
uniform float mode;
uniform float emission; // 1: adds to what is behind, 0: covers it
void main() {
	vec4 texel = mode < 0.5 ? texture(picture, vUv) : vec4(1.0);
	if (mode > 1.5) texel.a = pow(clamp(1.0 - length(vUv * 2.0 - 1.0), 0.0, 1.0), 1.6);
	float alpha = texel.a * vColor.a;
	outColor = vec4(texel.rgb * vColor.rgb * alpha, alpha * (1.0 - emission));
}
`;
