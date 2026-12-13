shader_type spatial;
// Module 18: tank tracks. A tread pattern that scrolls along the track as the vehicle drives
// (offset_l / offset_r: metres each side has rolled; the left track is at negative x).

uniform vec4 base_color : source_color = vec4(0.03, 0.03, 0.03, 1.0);
uniform float offset_l = 0.0;
uniform float offset_r = 0.0;
uniform float spacing = 0.28;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float off = local_pos.x < 0.0 ? offset_l : offset_r;
	float s = fract((local_pos.z + off) / spacing);
	float ridge = smoothstep(0.05, 0.15, s) * (1.0 - smoothstep(0.5, 0.6, s));
	ALBEDO = base_color.rgb * (0.45 + 1.4 * ridge);
	ROUGHNESS = 0.85 - 0.25 * ridge;
	METALLIC = 0.3 * ridge;
}
