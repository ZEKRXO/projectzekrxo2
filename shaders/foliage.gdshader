// Leaves, grass tufts and flowers from the nature kit. Cut-out cards shaded
// as one soft rounded crown (normals bent away from the crown's centre), a
// gradient from cool shade at the bottom to sunlit tips, light glowing
// through from behind, and a slow sway in the wind. Per-instance custom
// data (MultiMesh): r = brightness, g = warm shift.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint_dark : source_color = vec4(0.16, 0.34, 0.24, 1.0);
uniform vec4 tint_light : source_color = vec4(0.58, 0.8, 0.34, 1.0);
uniform float use_tex_color = 0.0;     // 1: keep the texture's colours (flowers, blossom)
uniform float alpha_cut = 0.4;
uniform float crown_y = 4.5;           // model-space centre of the crown
uniform float crown_bend = 0.75;       // 0 = card normals, 1 = fully rounded crown
uniform float grad_lo = 2.0;
uniform float grad_hi = 7.0;
uniform float wind = 1.0;
uniform float sway_height = 6.0;
uniform float translucency = 0.4;
uniform float use_instance = 0.0;

uniform vec4 shade_tint : source_color = vec4(0.6, 0.66, 0.88, 1.0);

varying float g;
varying vec3 tint_mod;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 from_c = VERTEX - vec3(0.0, crown_y, 0.0);
	NORMAL = normalize(mix(NORMAL, normalize(from_c + vec3(0.0, 0.35, 0.0) * length(from_c)), crown_bend));
	g = smoothstep(grad_lo, grad_hi, VERTEX.y + from_c.x * 0.1);
	float h = clamp(VERTEX.y / max(sway_height, 0.01), 0.0, 1.5);
	float t = TIME * 1.1 + world.x * 0.13 + world.z * 0.09;
	float sway = h * h * wind;
	VERTEX.x += (sin(t) * 0.6 + sin(t * 2.3) * 0.25) * 0.07 * sway * sway_height * 0.2;
	VERTEX.z += cos(t * 0.8) * 0.05 * sway * sway_height * 0.2;
	VERTEX += NORMAL * sin(TIME * 3.7 + world.x * 2.1 + world.y * 2.9 + world.z * 1.7) * 0.015 * wind * h;
	tint_mod = vec3(1.0);
	if (use_instance > 0.5) {
		tint_mod = vec3(1.0 + INSTANCE_CUSTOM.r) * mix(vec3(1.0), vec3(1.12, 1.04, 0.78), INSTANCE_CUSTOM.g);
	}
}

void fragment() {
	vec4 t = texture(tex, UV);
	vec3 base = mix(tint_dark.rgb, tint_light.rgb, g);
	vec3 painted = base * mix(0.82, 1.06, t.r);
	ALBEDO = mix(painted, t.rgb * mix(0.85, 1.05, g), use_tex_color) * tint_mod;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = 1.0;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.5 / PI;
	} else {
		float ndl = dot(NORMAL, LIGHT);
		float wrap = clamp((ndl + 0.35) / 1.35, 0.0, 1.0) * mix(0.5, 1.0, ATTENUATION);
		float band = smoothstep(0.32, 0.6, wrap);
		vec3 c = mix(shade_tint.rgb * 0.6, vec3(1.0), band * 0.85 + wrap * 0.15);
		DIFFUSE_LIGHT += c * LIGHT_COLOR / PI;
		float back = clamp(-ndl, 0.0, 1.0) * pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 2.0);
		DIFFUSE_LIGHT += vec3(0.85, 1.0, 0.55) * back * translucency * LIGHT_COLOR / PI;
	}
}
