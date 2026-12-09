// Anime-blue sky: deep blue overhead, a bright hazy horizon, soft painted
// clouds, a warm sun with a glow, and a sea of cloud below the horizon
// (the floor floats in the sky). No TIME, so the sky's light is baked once.
shader_type sky;

uniform vec4 top : source_color = vec4(0.2, 0.44, 0.86, 1.0);
uniform vec4 horizon : source_color = vec4(0.74, 0.86, 0.97, 1.0);
uniform vec4 below : source_color = vec4(0.86, 0.91, 0.98, 1.0);
uniform vec4 cloud_lit : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 cloud_shade : source_color = vec4(0.72, 0.8, 0.94, 1.0);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon.rgb, top.rgb, pow(clamp(h, 0.0, 1.0), 0.55));
	col = mix(col, below.rgb, smoothstep(0.0, -0.08, h));
	if (h > 0.01) {
		vec2 uv = d.xz / (h + 0.1);
		float n = texture(noise_tex, uv * 0.11 + vec2(0.2, 0.6)).r * 0.65 + texture(noise_tex, uv * 0.33).r * 0.35;
		float c = smoothstep(0.52, 0.72, n) * smoothstep(0.02, 0.2, h) * (1.0 - smoothstep(0.55, 0.9, h));
		float rim = smoothstep(0.52, 0.62, n) - smoothstep(0.62, 0.8, n);
		vec3 cc = mix(cloud_shade.rgb, cloud_lit.rgb, smoothstep(0.55, 0.8, n));
		col = mix(col, cc, c * 0.9);
		col += rim * c * 0.06;
	} else {
		vec2 uv = d.xz / (-h + 0.06);
		float n = texture(noise_tex, uv * 0.08).r;
		col = mix(col, mix(cloud_shade.rgb, cloud_lit.rgb, smoothstep(0.35, 0.7, n)), smoothstep(-0.01, -0.12, h) * 0.8);
	}
	if (AT_CUBEMAP_PASS && h < 0.0) {
		// The light that reaches the floor from below is the ground's
		// bounce, not the bright cloud sea.
		col = mix(horizon.rgb * 0.75, vec3(0.32, 0.38, 0.32), smoothstep(0.0, -0.35, h));
	}
	if (LIGHT0_ENABLED) {
		float sd = dot(d, LIGHT0_DIRECTION);
		col += LIGHT0_COLOR * (smoothstep(0.9993, 0.9996, sd) * 3.0 + pow(max(sd, 0.0), 300.0) * 0.6 + pow(max(sd, 0.0), 12.0) * 0.12);
	}
	COLOR = col;
}
