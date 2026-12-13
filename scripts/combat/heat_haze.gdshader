shader_type spatial;
// Heat haze (Module 23, desktop only): a camera-facing quad that bends what is behind it with moving noise.
// Needs the screen texture, so it is only used on Forward+.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.012;
uniform float fade = 1.0;

void vertex() {
	// billboard
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
		INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

float wave(vec2 p, float t) {
	return sin(p.x * 23.0 + t * 7.0) * sin(p.y * 19.0 - t * 9.0) + sin((p.x + p.y) * 31.0 + t * 5.0) * 0.5;
}

void fragment() {
	vec2 c = UV - 0.5;
	float edge = clamp(1.0 - length(c) * 2.0, 0.0, 1.0);
	edge *= edge;
	float t = TIME;
	vec2 offset = vec2(wave(UV, t), wave(UV.yx + 3.1, t)) * strength * edge * fade;
	ALBEDO = textureLod(screen_tex, SCREEN_UV + offset, 0.0).rgb;
	ALPHA = edge * fade;
}
