// Flat expanding ring (shockwaves, wind rings, aim markers). Not billboarded:
// orient the quad. hold > 0 keeps a steady ring (rain marker).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform float progress = 0.0;
uniform vec4 color : source_color = vec4(1.0);
uniform float width = 0.07;
uniform float intensity = 2.0;
uniform float fill = 0.12;
uniform float hold = 0.0;

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float p = clamp(progress, 0.0, 1.0);
	float radius = mix(mix(0.12, 0.97, 1.0 - pow(1.0 - p, 3.0)), 0.95, hold);
	float life = mix(1.0 - p, 1.0, hold);
	float ring = 1.0 - smoothstep(0.0, width, abs(r - radius));
	float inner = (1.0 - smoothstep(radius * 0.2, radius, r)) * fill * step(r, radius);
	float a = (ring + inner) * life * step(r, 1.0);
	ALBEDO = color.rgb * intensity * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
