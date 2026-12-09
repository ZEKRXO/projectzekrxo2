// The slash trail hit indicator: a glowing red-orange line made of tiny dots,
// sharp at both ends. Appears instantly, holds, then dissolves dot by dot.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;

uniform float progress = 0.0;          // 0 = impact, 1 = fully gone
uniform float hold = 0.3;               // share of lifetime spent fully visible
uniform vec4 color : source_color = vec4(1.0, 0.24, 0.1, 1.0);
uniform float crit = 0.0;               // crits flash white at the centre first
uniform float dot_density = 70.0;
uniform float intensity = 1.5;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	float taper = pow(max(sin(clamp(uv.x, 0.0, 1.0) * PI), 0.0), 0.8);           // pointed ends
	float d = abs(uv.y - 0.5) * 2.0;                  // 0 at centre line, 1 at edge
	float width = taper;
	float core = 1.0 - smoothstep(width * 0.3, width * 0.45, d);
	float glow = (1.0 - smoothstep(0.0, max(width, 0.001), d)) * taper;

	vec2 grid = vec2(uv.x * dot_density, uv.y * dot_density * 0.12);
	vec2 cell = fract(grid) - 0.5;
	float dots = 1.0 - smoothstep(0.22, 0.42, length(cell));
	float rnd = hash(floor(grid));

	float fade_t = clamp((progress - hold) / (1.0 - hold), 0.0, 1.0);
	float alive = step(fade_t, rnd * 0.95);            // dots blink out at random
	float reveal = step(uv.x, progress * 14.0 + 0.02); // fast sweep along the cut

	float flash = crit * (1.0 - smoothstep(0.0, 0.12, progress));
	vec3 c = mix(color.rgb, vec3(1.0, 0.95, 0.9), core * 0.2 + flash * core);

	float a = (core * mix(dots, 1.0, 0.25 * (1.0 - fade_t)) * alive + glow * 0.12 * (1.0 - fade_t)) * reveal;
	ALBEDO = c * intensity * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
