// Water pouring off the floor's edge: bright streaks racing down a sheet
// that thins out into spray and haze far below. UV.x runs across the fall
// (0..1), UV.y is metres down from the lip.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 col_a : source_color = vec4(0.5, 0.8, 0.9, 1.0);
uniform vec4 col_b : source_color = vec4(0.96, 0.99, 1.0, 1.0);
uniform float speed = 0.6;

void fragment() {
	float s = texture(noise_tex, vec2(UV.x * 1.4, UV.y * 0.035 - TIME * speed * 0.5)).r;
	float s2 = texture(noise_tex, vec2(UV.x * 3.1 + 0.3, UV.y * 0.07 - TIME * speed)).r;
	float streak = smoothstep(0.42, 0.68, s * 0.6 + s2 * 0.4);
	float lip = 1.0 - smoothstep(0.0, 2.5, UV.y);
	vec3 c = mix(col_a.rgb, col_b.rgb, max(streak, lip * 0.8));
	float fade = 1.0 - smoothstep(25.0, 120.0, UV.y);
	float edge = smoothstep(0.0, 0.14, UV.x) * smoothstep(1.0, 0.86, UV.x);
	ALBEDO = c * 0.95;
	ALPHA = clamp((0.5 + 0.45 * streak) * fade * edge, 0.0, 1.0);
}
