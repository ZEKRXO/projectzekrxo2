// Far-off stand-ins for trees (Wilds.far_tree): low-poly crowns coloured by
// vertex colour, merged into one mesh per chunk, with broad brightness and
// warmth changes across the woods (as the real models get them) and some
// leafy breakup so a wood seen from afar is not a field of smooth balls.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 tint_mod;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n = textureLod(noise_tex, wpos.xz * 0.0031, 0.0).r * 2.0 - 1.0;
	float m = textureLod(noise_tex, wpos.xz * 0.011 + vec2(0.37, 0.71), 0.0).r;
	tint_mod = vec3(1.0 + clamp(n * 0.12 + (m - 0.5) * 0.1, -0.12, 0.12)) * mix(vec3(1.0), vec3(1.12, 1.04, 0.78), clamp(n * 0.5 + 0.1, 0.0, 0.35));
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	float n = hash(floor(wpos * 1.3));
	// Vertex colours hold the same sRGB tints as the leaf material's uniforms.
	vec3 base = to_linear(COLOR.rgb);
	ALBEDO = base * tint_mod * (0.78 + 0.34 * n);
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	BACKLIGHT = base * 0.3;
}
