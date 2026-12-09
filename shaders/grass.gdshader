// Grass clumps (GrassField): cards of painted blades, tinted with the same
// broad noise as the ground so meadows stay one colour, darker at the root,
// light shining through the blades from behind, swaying in a wind that
// rolls across the floor in gusts. Clumps shrink away near the edge of the
// streamed area so there is no line where the grass ends.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D blades : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float fade_start = 40.0;
uniform float fade_end = 58.0;
// The far layer fades in where the near layer fades out (0, 0: no fade-in).
uniform float fade_in_start = 0.0;
uniform float fade_in_end = 0.0;
uniform float wind_strength = 0.14;
uniform vec3 base_tint = vec3(0.84, 0.9, 0.84);

varying vec3 tint;
varying float tip;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	tip = 1.0 - UV.y;
	float m1 = textureLod(noise_tex, origin.xz * 0.0019, 0.0).r;
	float m2 = textureLod(noise_tex, origin.xz * 0.0105 + vec2(0.31, 0.17), 0.0).r;
	float m4 = textureLod(noise_tex, origin.xz * 0.0042 + vec2(0.13, 0.91), 0.0).r;
	tint = mix(vec3(1.0), vec3(0.86, 1.02, 0.78), smoothstep(0.45, 0.7, m1));
	tint *= mix(vec3(1.0), vec3(1.18, 1.05, 0.72), smoothstep(0.58, 0.78, m4) * 0.8);
	tint *= (0.9 + 0.2 * m2) * COLOR.rgb * base_tint;
	float d = distance(origin, CAMERA_POSITION_WORLD);
	float f = 1.0 - smoothstep(fade_start, fade_end, d);
	if (fade_in_end > 0.0) {
		f *= smoothstep(fade_in_start, fade_in_end, d);
	}
	VERTEX.y *= f;
	// Wind: slow swells plus quicker flutter, gusts rolling across.
	float gust = textureLod(noise_tex, origin.xz * 0.02 + vec2(TIME * 0.05, TIME * 0.03), 0.0).r;
	float t = TIME * 1.4;
	float sway = (sin(t + origin.x * 0.21 + origin.z * 0.17) * 0.55 + sin(t * 2.3 + origin.x * 0.6) * 0.2) * (0.5 + gust);
	vec3 push = vec3(0.8, 0.0, 0.45) * sway * wind_strength * tip * tip;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 t = texture(blades, UV);
	ALBEDO = t.rgb * tint * mix(0.62, 1.08, tip);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	// Blades are matte: with upward normals any shine turns a meadow seen
	// at a glancing angle silver-white.
	ROUGHNESS = 0.96;
	SPECULAR = 0.06;
	BACKLIGHT = vec3(0.3, 0.42, 0.12) * tip;
	AO = mix(0.5, 1.0, tip);
	AO_LIGHT_AFFECT = 0.35;
}
