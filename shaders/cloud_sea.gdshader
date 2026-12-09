// The cloud sea far below the floor: slow, soft billows that melt into the
// haze at the horizon.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 shade : source_color = vec4(0.66, 0.76, 0.9, 1.0);
uniform vec4 lit : source_color = vec4(1.0, 1.0, 1.0, 1.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float n = texture(noise_tex, p * 0.0012 + vec2(TIME * 0.0015, 0.0)).r;
	float n2 = texture(noise_tex, p * 0.0041 + vec2(0.0, -TIME * 0.002)).r;
	float c = smoothstep(0.3, 0.72, n * 0.62 + n2 * 0.38);
	ALBEDO = mix(shade.rgb, lit.rgb, c);
	ALPHA = mix(0.7, 1.0, c);
}
