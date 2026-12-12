shader_type spatial;
// Billboarded health bar: dark frame, colored fill that goes green -> yellow -> red.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float fill : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	// face the camera, keep world position and the node's scale
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
		INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 uv = UV;
	float border = 0.12;
	bool inside = uv.x > border * 0.25 && uv.x < 1.0 - border * 0.25 && uv.y > border && uv.y < 1.0 - border;
	vec3 color = mix(vec3(0.9, 0.15, 0.1), vec3(0.95, 0.85, 0.15), smoothstep(0.15, 0.5, fill));
	color = mix(color, vec3(0.2, 0.9, 0.25), smoothstep(0.5, 0.8, fill));
	vec3 empty = vec3(0.12, 0.12, 0.12);
	ALBEDO = inside ? (uv.x < fill ? color : empty) : vec3(0.02);
	ALPHA = 0.95;
}
