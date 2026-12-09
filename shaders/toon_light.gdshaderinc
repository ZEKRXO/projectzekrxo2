// Shared cel lighting: two hard-ish bands, shadows leaning toward a cool tint,
// and point lights (Waystone, braziers) as a soft local glow.
uniform vec4 shade_tint : source_color = vec4(0.62, 0.64, 0.86, 1.0);
uniform float band_softness : hint_range(0.001, 0.2) = 0.03;
uniform float shadow_lift = 0.0;     // faces and skin: lighter, softer shadows

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.3 + 0.7 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) / PI;
	} else {
		float ndl = dot(NORMAL, LIGHT);
		float lit = clamp(ndl, 0.0, 1.0) * ATTENUATION;
		float mid = smoothstep(0.05 - band_softness, 0.05 + band_softness, lit);
		float high = smoothstep(0.5 - band_softness, 0.5 + band_softness, lit);
		vec3 band = mix(shade_tint.rgb * (0.5 + shadow_lift), shade_tint.rgb * (0.82 + shadow_lift * 0.5), mid);
		band = mix(band, vec3(1.0), high * 0.85 + mid * 0.15);
		DIFFUSE_LIGHT += band * LIGHT_COLOR / PI;
	}
}
