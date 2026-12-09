// Billboard ring flash: parry (bright single ring), multi-hit warning (double
// ring), block spark (small grey), single-hit glint.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;

uniform float progress = 0.0;
uniform vec4 color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float rings = 1.0;
uniform float intensity = 2.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float t = progress;
	float a = 0.0;
	for (int i = 0; i < 2; i++) {
		if (float(i) >= rings) break;
		float rt = clamp(t * 1.2 - float(i) * 0.22, 0.0, 1.0);
		float radius = mix(0.15, 0.95, 1.0 - pow(clamp(1.0 - rt, 0.0, 1.0), 3.0));
		float w = mix(0.09, 0.02, rt);
		a += (1.0 - smoothstep(0.0, w, abs(r - radius))) * (1.0 - rt) * step(0.001, rt);
	}
	float centre = (1.0 - smoothstep(0.0, 0.25, r)) * (1.0 - smoothstep(0.0, 0.3, t));
	a += centre;
	ALBEDO = color.rgb * intensity * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
