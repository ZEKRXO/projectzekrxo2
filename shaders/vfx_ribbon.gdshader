// Swept ribbon for slash arcs, crescents, thrust beams and speed lines.
// UV.x runs along the ribbon, UV.y across it. The visible part sweeps in
// (head goes 0 -> 1 + tail) and then fades.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform float head = 2.0;
uniform float tail = 0.8;
uniform float fade = 0.0;
uniform float intensity = 2.0;
uniform float edge = 1.0;      // 1: bright outer edge (arcs), 0: bright centre line (beams)

void fragment() {
	float x = UV.x;
	float y = UV.y;
	float along = smoothstep(head - tail, head, x) * (1.0 - step(head + 0.001, x));
	float taper = pow(max(sin(clamp(x, 0.0, 1.0) * PI), 0.0), 0.55);
	float outer = (pow(clamp(y, 0.0, 1.0), 1.6) + 0.18) * (1.0 - smoothstep(0.88, 1.0, y));
	float mid = pow(max(1.0 - abs(y - 0.5) * 2.0, 0.0), 1.6);
	float prof = mix(mid, outer, edge);
	float a = along * taper * prof * (1.0 - fade);
	vec3 c = mix(color.rgb, vec3(1.0), clamp(prof * prof * 0.6, 0.0, 1.0));
	ALBEDO = c * intensity * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
