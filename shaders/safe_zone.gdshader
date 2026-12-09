// Soft teal holographic ring marking the edge of a safe zone.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.42, 0.88, 0.82, 1.0);

void fragment() {
	// UV.y runs bottom (1) to top (0) of the wall.
	float h = 1.0 - UV.y;
	float fade = pow(clamp(1.0 - h, 0.0, 1.0), 2.5);
	float lines = 0.6 + 0.4 * step(0.5, fract(UV.x * 160.0 + TIME * 0.3));
	float scan = 0.5 + 0.5 * sin(h * 30.0 - TIME * 3.0);
	float a = fade * lines * (0.35 + 0.25 * scan) * 0.45;
	ALBEDO = color.rgb * a;
	ALPHA = a;
}
