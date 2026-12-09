// Leaves, grass tufts and flowers from the nature kit, physically lit.
// Cut-out cards shaded as one soft rounded crown (normals bent away from the
// crown's centre), a gradient from deeper inner leaves to sunlit tips,
// light shining through from behind, and a slow sway in the wind.
// Per-instance custom data (MultiMesh): r = brightness, g = warm shift.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/near_fade.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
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

varying float g;
varying vec3 tint_mod;
varying float inner;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 from_c = VERTEX - vec3(0.0, crown_y, 0.0);
	NORMAL = normalize(mix(NORMAL, normalize(from_c + vec3(0.0, 0.35, 0.0) * length(from_c)), crown_bend));
	g = smoothstep(grad_lo, grad_hi, VERTEX.y + from_c.x * 0.1);
	// Leaves deep inside the crown get little sky light.
	float rad = max(grad_hi - grad_lo, 0.5) * 0.5;
	inner = clamp(1.0 - length(from_c) / (rad * 1.2), 0.0, 1.0);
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
	NEAR_FADE
	vec4 t = texture(tex, UV);
	vec3 base = mix(tint_dark.rgb, tint_light.rgb, g);
	vec3 painted = base * mix(0.8, 1.08, t.r);
	ALBEDO = mix(painted, t.rgb * mix(0.85, 1.05, g), use_tex_color) * tint_mod;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = 0.8;
	SPECULAR = 0.18;
	BACKLIGHT = ALBEDO * vec3(1.0, 1.1, 0.7) * translucency;
	AO = mix(1.0, 0.45, inner);
	AO_LIGHT_AFFECT = 0.25;
}
