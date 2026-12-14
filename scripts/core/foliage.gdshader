shader_type spatial;
render_mode cull_disabled;
// Trees in the map scatter (Module 33 rendering pass): the baked prop material (albedo texture x color) plus
// wind. The whole tree leans with slow gusts, more toward the top; leaves flutter a little. Each instance has
// its own phase from its world position, so a forest doesn't move in lockstep. Presentation only.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_tex = false;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.85;
uniform float sway = 0.12;        // metres of lean at `height`
uniform float height = 6.0;       // model height the lean is measured at
uniform float flutter = 0.025;    // metres of leaf flutter

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = origin.x * 0.13 + origin.z * 0.11;
	float h = clamp(VERTEX.y / height, 0.0, 1.0);
	h *= h * (1.0 - INSTANCE_CUSTOM.r);      // custom.r = 1: a felled tree, no wind
	float gust = 0.6 + 0.4 * sin(TIME * 0.35 + phase * 0.5);
	vec2 lean = vec2(sin(TIME * 1.25 + phase) + 0.35 * sin(TIME * 2.9 + phase * 1.7),
		0.5 * cos(TIME * 1.05 + phase * 1.3)) * sway * gust * h;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float f = sin(TIME * 6.0 + wp.x * 2.3 + wp.z * 1.9 + wp.y * 1.3) * flutter * h;
	VERTEX.xz += lean + vec2(f, -f);
	VERTEX.y += f * 0.5;
}

void fragment() {
	vec3 c = albedo.rgb;
	if (has_tex) {
		c *= texture(albedo_tex, UV).rgb;
	}
	ALBEDO = c;
	ROUGHNESS = roughness;
	SPECULAR = 0.3;
}
