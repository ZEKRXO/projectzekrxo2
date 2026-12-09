// Avatar hair, lit like the world: fine strands running down the locks, a
// stretched highlight that rings the head, optional two-tone gradient.
// UV holds head-space x + 0.5 and 1 - y (head kit units), so V runs down the
// hair and the gradient follows height.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/avatar_fx.gdshaderinc"

instance uniform vec4 albedo : source_color = vec4(0.2, 0.17, 0.22, 1.0);
instance uniform vec4 albedo2 : source_color = vec4(0.2, 0.17, 0.22, 1.0);
instance uniform float gradient = 0.0;   // 1: blend toward albedo2 down the hair
uniform float grad_top = 0.24;
uniform float grad_bottom = -0.2;
uniform float anisotropy = 0.65;
uniform sampler2D tex_strand : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

void vertex() {
	FX_VERTEX
}

void fragment() {
	if (fx_cut(fx_y, fx_p)) {
		discard;
	}
	float down = 1.0 - UV.y;
	vec3 col = mix(albedo.rgb, albedo2.rgb, gradient * smoothstep(grad_top, grad_bottom, down));
	vec4 s = texture(tex_strand, vec2(UV.x * 6.0, UV.y * 1.6));
	vec4 s2 = texture(tex_strand, vec2(UV.x * 17.0 + 0.3, UV.y * 4.0));
	float v = s.a * 0.65 + s2.a * 0.35;
	col *= mix(0.7, 1.14, v);
	ALBEDO = col;
	NORMAL_MAP = normalize(mix(s.rgb, s2.rgb, 0.4) * 2.0 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.9;
	ROUGHNESS = mix(0.5, 0.34, v);
	SPECULAR = 0.5;
	ANISOTROPY = anisotropy;
	RIM = 0.35;
	RIM_TINT = 0.75;
	EMISSION = fx_emission(clamp(dot(NORMAL, VIEW), 0.0, 1.0), fx_y);
}
