shader_type spatial;
// Textured terrain (Module 16). Six ground layers from two texture arrays, blended per pixel by weight and
// by each layer's height map, so gravel and grass sit in the sand instead of fading in. Works on both
// renderers (Forward+ and Compatibility/WebGL 2).
//
// Layer weights come from TerrainBuilder in vertex attributes: COLOR = (dirt, road, rock, gravel),
// UV = (scrub, macro tint); sand is what's left. Layer order matches tools/textures/terrain_textures.py.
// albedo array: RGB color, A height.  normal array: RG normal xy (OpenGL style), B roughness, A occlusion.
//
// Anti-tiling: each layer is also sampled at a larger, rotated scale and mixed in by a low-frequency noise.
// Rock is projected from the sides on steep slopes (no stretching on cliffs).
// Ground marks (craters, scorch, tracks) come from a top-down mark map painted by GroundMarks:
// R = scorch, G = crater depth, B = track marks.
// The global `terrain_detail` (Graphics presets) turns off the second scale, side projection and crater
// relief on Low.

// No source_color: the Compatibility renderer skips sRGB decoding for compressed texture arrays while Forward+
// doesn't, so the color is read raw everywhere and decoded in tex_a().
uniform sampler2DArray layer_albedo : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layer_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D marks : filter_linear, repeat_disable;
uniform bool has_marks = false;
uniform sampler2D fog : filter_linear, repeat_disable;        // fog of war (Module 31): 1 seen, less explored, dark unexplored
uniform bool has_fog = false;
uniform vec4 fog_rect = vec4(-100.0, -100.0, 0.005, 0.005);    // origin xz, 1 / size xz
uniform vec4 marks_rect = vec4(-100.0, -100.0, 0.005, 0.005);   // origin xz, 1 / size xz
global uniform bool terrain_detail;
// Per-map recolor of each layer (Module 21, e.g. snow): rgb = new color, a = how much of it replaces the
// texture's color. The texture's brightness pattern (relative to its average) is kept.
uniform bool has_tint = false;
uniform vec4 layer_tint[6];

// metres covered by one texture tile, per layer
const float TILE[6] = {6.0, 5.0, 4.5, 8.0, 3.0, 5.0};
const float NORMAL_STRENGTH[6] = {0.3, 0.6, 0.6, 1.2, 1.0, 0.7};
const float BLEND_DEPTH = 0.18;
const float MIN_WEIGHT = 0.03;

varying vec3 world_pos;
varying vec3 world_nrm;
varying vec4 w_a;
varying vec2 w_b;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	w_a = COLOR;
	w_b = UV;
}

// Layers are skipped per pixel, so every lookup passes explicit derivatives (textureGrad): implicit ones
// are undefined inside such branches and pick wrong mip levels (black specks on some GPUs).
vec4 tex_a(vec2 uv, int l, vec2 ddx, vec2 ddy) {
	vec4 c = textureGrad(layer_albedo, vec3(uv, float(l)), ddx, ddy);
	c.rgb = pow(c.rgb, vec3(2.2));   // sRGB -> linear (alpha is the height map, already linear)
	return c;
}
vec4 tex_n(vec2 uv, int l, vec2 ddx, vec2 ddy) { return textureGrad(layer_normal, vec3(uv, float(l)), ddx, ddy); }

const mat2 ROT2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));

// One planar (top-down) sample of a layer, with the anti-tiling second scale. dx/dy: derivatives of xz.
void sample_top(int l, vec2 xz, vec2 dx, vec2 dy, float macro, out vec4 alb, out vec4 nrm) {
	float s = 1.0 / TILE[l];
	vec2 uv = xz * s;
	alb = tex_a(uv, l, dx * s, dy * s);
	nrm = tex_n(uv, l, dx * s, dy * s);
	if (terrain_detail) {
		float s2 = s * 0.37;
		vec2 uv2 = ROT2 * uv * 0.37 + vec2(0.31, 0.17);
		alb = mix(alb, tex_a(uv2, l, ROT2 * dx * s2, ROT2 * dy * s2), macro);   // color only: normals stay cheap
	}
}

// Tangent-space normal (xy from the texture) -> perturbation of the world normal for a top-down projection
// (u = world x, OpenGL-style v = -world z).
vec3 top_normal(vec3 n, vec2 t) {
	return normalize(vec3(n.x + t.x, n.y, n.z - t.y));
}

void fragment() {
	vec3 gn = normalize(world_nrm);
	vec2 xz = world_pos.xz;
	vec3 dpx = dFdx(world_pos);
	vec3 dpy = dFdy(world_pos);
	float macro = smoothstep(0.25, 0.75, value_noise(xz * 0.045));
	float w[6];
	w[1] = w_a.r;
	w[2] = w_a.g;
	w[3] = w_a.b;
	w[4] = w_a.a;
	w[5] = w_b.x;
	w[0] = clamp(1.0 - (w[1] + w[2] + w[3] + w[4] + w[5]), 0.0, 1.0);
	// drop faint layers (each costs texture samples); the height blend hides the cut
	for (int l = 0; l < 6; l++) {
		w[l] = w[l] < MIN_WEIGHT ? 0.0 : w[l];
	}

	vec4 alb[6];
	vec4 nrm[6];
	vec3 nw[6];       // perturbed world normal per layer
	float top = -1.0;
	for (int l = 0; l < 6; l++) {
		alb[l] = vec4(0.0);
		nrm[l] = vec4(0.5, 0.5, 0.9, 1.0);
		nw[l] = gn;
		if (w[l] == 0.0) {
			continue;
		}
		if (l == 3 && terrain_detail) {
			// rock: blend three projections by the normal so cliffs aren't stretched; strata run horizontally
			vec3 b = pow(abs(gn), vec3(4.0));
			b /= (b.x + b.y + b.z);
			float s3 = 1.0 / TILE[3];
			vec2 uvx = vec2(world_pos.z, -world_pos.y) * s3;
			vec2 uvz = vec2(world_pos.x, -world_pos.y) * s3;
			vec2 uvy = xz * s3;
			vec2 xdx = vec2(dpx.z, -dpx.y) * s3, xdy = vec2(dpy.z, -dpy.y) * s3;
			vec2 zdx = vec2(dpx.x, -dpx.y) * s3, zdy = vec2(dpy.x, -dpy.y) * s3;
			vec2 ydx = dpx.xz * s3, ydy = dpy.xz * s3;
			vec4 ax = tex_a(uvx, 3, xdx, xdy);
			vec4 az = tex_a(uvz, 3, zdx, zdy);
			vec4 ay = tex_a(uvy, 3, ydx, ydy);
			vec4 nx = tex_n(uvx, 3, xdx, xdy);
			vec4 nz = tex_n(uvz, 3, zdx, zdy);
			vec4 ny = tex_n(uvy, 3, ydx, ydy);
			alb[l] = ax * b.x + ay * b.y + az * b.z;
			nrm[l] = nx * b.x + ny * b.y + nz * b.z;
			float s = NORMAL_STRENGTH[3];
			vec2 tx = (nx.xy * 2.0 - 1.0) * s;
			vec2 ty = (ny.xy * 2.0 - 1.0) * s;
			vec2 tz = (nz.xy * 2.0 - 1.0) * s;
			vec3 px = vec3(gn.x, gn.y + tx.y, gn.z + tx.x * sign(gn.x));
			vec3 pz = vec3(gn.x - tz.x * sign(gn.z), gn.y + tz.y, gn.z);
			vec3 py = top_normal(gn, ty);
			nw[l] = normalize(px * b.x + py * b.y + pz * b.z);
		} else {
			sample_top(l, xz, dpx.xz, dpy.xz, macro, alb[l], nrm[l]);
			nw[l] = top_normal(gn, (nrm[l].xy * 2.0 - 1.0) * NORMAL_STRENGTH[l]);
		}
		if (has_tint && layer_tint[l].a > 0.0) {
			vec3 avg = textureLod(layer_albedo, vec3(0.5, 0.5, float(l)), 12.0).rgb;
			float rel = dot(alb[l].rgb, vec3(0.3, 0.59, 0.11)) / max(dot(pow(avg, vec3(2.2)), vec3(0.3, 0.59, 0.11)), 0.01);
			alb[l].rgb = mix(alb[l].rgb, pow(layer_tint[l].rgb, vec3(2.2)) * mix(1.0, rel, 0.6), layer_tint[l].a);
		}
		top = max(top, alb[l].a + w[l]);
	}

	// height blend: only layers within BLEND_DEPTH of the highest (height + weight) show
	vec3 albedo = vec3(0.0);
	vec3 normal_w = vec3(0.0);
	float rough = 0.0;
	float occ = 0.0;
	float total = 0.0;
	for (int l = 0; l < 6; l++) {
		if (w[l] == 0.0) {
			continue;
		}
		float b = max(alb[l].a + w[l] - top + BLEND_DEPTH, 0.0);
		albedo += alb[l].rgb * b;
		normal_w += nw[l] * b;
		rough += nrm[l].b * b;
		occ += nrm[l].a * b;
		total += b;
	}
	total = max(total, 0.0001);
	albedo /= total;
	normal_w = normalize(normal_w);
	rough /= total;
	occ /= total;

	// large-scale variation: light/dark patches from the map, plus a soft noise
	float tint = w_b.y * 0.09 + (value_noise(xz * 0.012) - 0.5) * 0.12;
	albedo *= 1.0 + tint;

	if (has_marks) {
		vec2 muv = (xz - marks_rect.xy) * marks_rect.zw;
		vec3 m = textureLod(marks, muv, 0.0).rgb;
		// churned soil in and around craters, compacted dark tracks, black soot
		albedo = mix(albedo, albedo * vec3(0.6, 0.5, 0.42), clamp(m.g * 1.4, 0.0, 1.0) * 0.75);
		albedo = mix(albedo, albedo * vec3(0.55, 0.52, 0.5), m.b * 0.75);
		albedo = mix(albedo, vec3(0.03, 0.027, 0.025), m.r * 0.92);
		rough = mix(rough, 1.0, m.r * 0.6);
		if (terrain_detail && m.g > 0.004) {
			// crater relief from the depth channel's slope (only where there is a crater)
			vec2 e = vec2(0.35, 0.0);
			float gx = textureLod(marks, (xz + e.xy - marks_rect.xy) * marks_rect.zw, 0.0).g - textureLod(marks, (xz - e.xy - marks_rect.xy) * marks_rect.zw, 0.0).g;
			float gz = textureLod(marks, (xz + e.yx - marks_rect.xy) * marks_rect.zw, 0.0).g - textureLod(marks, (xz - e.yx - marks_rect.xy) * marks_rect.zw, 0.0).g;
			normal_w = normalize(normal_w + vec3(gx, 0.0, gz) * 2.5);
		}
	}

	if (has_fog) {
		albedo *= texture(fog, (xz - fog_rect.xy) * fog_rect.zw).r;
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	AO = occ;
	AO_LIGHT_AFFECT = 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal_w, 0.0)).xyz);
}
