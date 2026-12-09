// Cel shading for characters and props: 3 light bands, soft rim light,
// shadow tinted toward a cool colour instead of grey.
shader_type spatial;
render_mode specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 shade_tint : source_color = vec4(0.62, 0.64, 0.86, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.97, 0.92, 1.0);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.25;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 1.0;
uniform float band_softness : hint_range(0.001, 0.2) = 0.03;
// Optional two-tone gradient (hair): mixes toward albedo2 from grad_top down to grad_bottom (object space).
uniform vec4 albedo2 : source_color = vec4(1.0);
uniform float gradient = 0.0;
uniform float grad_top = 0.1;
uniform float grad_bottom = -0.3;
// Hit flash: a white flash when this body takes a hit.
uniform float flash = 0.0;
// Hair sheen: a broken "angel ring" highlight around the crown (object-space height).
uniform float sheen = 0.0;
uniform float sheen_y = 0.2;

varying float local_y;
varying vec3 local_pos;

void vertex() {
	local_y = VERTEX.y;
	local_pos = VERTEX;
}

void fragment() {
	float g = gradient * smoothstep(grad_top, grad_bottom, local_y);
	ALBEDO = mix(albedo.rgb, albedo2.rgb, g);
	ROUGHNESS = 1.0;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = emission.rgb * emission_energy + rim_color.rgb * ALBEDO * rim * rim_strength + vec3(flash);
	if (sheen > 0.0) {
		float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float band = 1.0 - smoothstep(0.0, 0.016, abs(local_y - sheen_y - (1.0 - ndv) * 0.012));
		float streak = 0.55 + 0.45 * sin(local_pos.x * 140.0 + local_pos.z * 95.0);
		EMISSION += mix(ALBEDO, vec3(1.0), 0.55) * band * streak * smoothstep(0.25, 0.7, ndv) * sheen;
	}
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		// Point lights (Waystone, braziers): a soft local glow that fades with
		// distance, instead of a hard-edged sphere of flat colour.
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.3 + 0.7 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) / PI;
	} else {
		float ndl = dot(NORMAL, LIGHT);
		float lit = clamp(ndl, 0.0, 1.0) * ATTENUATION;
		float mid = smoothstep(0.05 - band_softness, 0.05 + band_softness, lit);
		float high = smoothstep(0.55 - band_softness, 0.55 + band_softness, lit);
		vec3 band = mix(shade_tint.rgb * 0.45, shade_tint.rgb * 0.8, mid);
		band = mix(band, vec3(1.0), high * 0.85 + mid * 0.15);
		DIFFUSE_LIGHT += band * LIGHT_COLOR / PI;
	}
}
