shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// Module 18: damage look, drawn over a model (material_overlay). Soot and scorch patches from world-space
// noise, so every building burns differently; `amount` 0..1 grows with each damage stage.

uniform float amount = 0.5;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
				   mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
				   mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	float n = noise(world_pos * 0.6) * 0.6 + noise(world_pos * 1.7) * 0.4;
	float soot = smoothstep(1.0 - amount * 0.85, 1.05 - amount * 0.6, n);
	// a glowing edge on the worst patches when heavily damaged
	float ember = smoothstep(0.92, 0.98, n) * smoothstep(0.75, 1.0, amount);
	ALBEDO = mix(vec3(0.02, 0.018, 0.015), vec3(0.9, 0.3, 0.05), ember);
	EMISSION = vec3(1.0, 0.35, 0.05) * ember * 2.0;
	ROUGHNESS = 1.0;
	ALPHA = clamp(soot * 0.92 + ember, 0.0, 1.0);
}
