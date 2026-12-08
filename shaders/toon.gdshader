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

varying float local_y;

void vertex() {
	local_y = VERTEX.y;
}

void fragment() {
	float g = gradient * smoothstep(grad_top, grad_bottom, local_y);
	ALBEDO = mix(albedo.rgb, albedo2.rgb, g);
	ROUGHNESS = 1.0;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = emission.rgb * emission_energy + rim_color.rgb * ALBEDO * rim * rim_strength + vec3(flash);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = clamp(ndl, 0.0, 1.0) * ATTENUATION;
	float mid = smoothstep(0.05 - band_softness, 0.05 + band_softness, lit);
	float high = smoothstep(0.55 - band_softness, 0.55 + band_softness, lit);
	vec3 band = mix(shade_tint.rgb * 0.45, shade_tint.rgb * 0.8, mid);
	band = mix(band, vec3(1.0), high * 0.85 + mid * 0.15);
	DIFFUSE_LIGHT += band * LIGHT_COLOR / PI;
}
