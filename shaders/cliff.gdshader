// The rock under the floor's edge: a thin band of earth and roots at the
// top, then layered stone that fades into the haze as it drops toward the
// cloud sea. UV.x runs around the rim, UV.y is metres below the edge.
shader_type spatial;
render_mode specular_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 shade_tint : source_color = vec4(0.6, 0.64, 0.86, 1.0);
uniform vec4 haze : source_color = vec4(0.8, 0.87, 0.97, 1.0);

void fragment() {
	float depth = UV.y;
	float n = texture(noise_tex, vec2(UV.x * 0.04, depth * 0.015)).r;
	float n2 = texture(noise_tex, vec2(UV.x * 0.25, depth * 0.12) + vec2(0.3, 0.1)).r;
	float band = sin(depth * 0.55 + n * 9.0) * 0.5 + 0.5;
	vec3 rock = mix(vec3(0.44, 0.39, 0.36), vec3(0.64, 0.58, 0.52), band) * (0.84 + n2 * 0.3);
	rock = mix(rock, vec3(0.36, 0.38, 0.44), smoothstep(0.62, 0.8, n2) * 0.5);
	float soil = 1.0 - smoothstep(1.6, 3.2 + n2 * 2.0, depth);
	vec3 col = mix(rock, vec3(0.42, 0.3, 0.2) * (0.85 + n2 * 0.3), soil);
	col = mix(col, vec3(0.37, 0.56, 0.3), 1.0 - smoothstep(0.2, 0.7, depth));
	col = mix(col, haze.rgb, smoothstep(30.0, 150.0, depth) * 0.75);
	ALBEDO = pow(col, vec3(2.2));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.5 / PI;
	} else {
		float lit = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
		float b = smoothstep(0.12, 0.3, lit);
		DIFFUSE_LIGHT += mix(shade_tint.rgb * 0.62, vec3(1.0), b) * LIGHT_COLOR / PI;
	}
}
