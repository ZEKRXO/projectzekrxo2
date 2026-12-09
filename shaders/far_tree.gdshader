// Far-off stand-ins for trees (Wilds.far_tree): low-poly crowns coloured by
// vertex colour, with the same per-tree brightness and warmth as the real
// models (MultiMesh custom data: r = brightness, g = warm shift) and some
// leafy breakup so a wood seen from afar is not a field of smooth balls.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 tint_mod;
varying vec3 wpos;

void vertex() {
	tint_mod = vec3(1.0 + INSTANCE_CUSTOM.r) * mix(vec3(1.0), vec3(1.12, 1.04, 0.78), INSTANCE_CUSTOM.g);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
