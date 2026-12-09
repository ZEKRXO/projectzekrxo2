// Flat expanding ring (shockwaves, wind rings, aim markers). Orient the quad,
// or set billboard for one that faces the camera. hold > 0 keeps a steady ring (rain marker).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform float progress = 0.0;
uniform vec4 color : source_color = vec4(1.0);
uniform float width = 0.07;
uniform float intensity = 2.0;
uniform float fill = 0.12;
uniform float hold = 0.0;
uniform float billboard = 0.0;  // 1: always face the camera (halos, flashes)

void vertex() {
	if (billboard > 0.5) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	}
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float p = clamp(progress, 0.0, 1.0);
	float radius = mix(mix(0.12, 0.97, 1.0 - pow(clamp(1.0 - p, 0.0, 1.0), 3.0)), 0.95, hold);
	float life = mix(1.0 - p, 1.0, hold);
	float ring = 1.0 - smoothstep(0.0, width, abs(r - radius));
	float inner = (1.0 - smoothstep(radius * 0.2, radius, r)) * fill * step(r, radius);
	float a = (ring + inner) * life * step(r, 1.0);
	ALBEDO = color.rgb * intensity * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
