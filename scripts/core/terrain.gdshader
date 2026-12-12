shader_type spatial;
// Vertex-colored terrain with fine procedural grain so close-ups don't look flat.
varying vec3 world_pos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float grain = value_noise(world_pos.xz * 1.7) * 0.6 + value_noise(world_pos.xz * 6.0) * 0.4;
	ALBEDO = COLOR.rgb * (0.86 + grain * 0.28);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
