// Avatar skin (the body below the head), lit like the world with light that
// wraps softly past the terminator, as skin scatters it.
// Vertex colour, written by tools/blender/avatar.py: R = (region + 0.5) / 16,
// G = baked ambient occlusion. hide_mask bits hide the regions clothes cover.
shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap, specular_schlick_ggx;

#include "res://shaders/avatar_fx.gdshaderinc"

instance uniform vec4 skin : source_color = vec4(1.0, 0.88, 0.8, 1.0);
instance uniform int hide_mask = 0;

varying flat int v_region;
varying float v_ao;

void vertex() {
	v_region = clamp(int(COLOR.r * 16.0), 0, 15);
	v_ao = COLOR.g;
	FX_VERTEX
}

void fragment() {
	if (((hide_mask >> v_region) & 1) == 1 || fx_cut(fx_y, fx_p)) {
		discard;
	}
	// The swatches are anime-bright; real skin reflects a bit less. A touch
	// of warmth where skin folds into shadow.
	ALBEDO = skin.rgb * 0.84 * mix(vec3(0.82, 0.7, 0.68), vec3(1.0), v_ao);
	ROUGHNESS = 0.6;
	SPECULAR = 0.32;
	RIM = 0.18;
	RIM_TINT = 0.5;
	AO = mix(0.3, 1.0, v_ao);
	AO_LIGHT_AFFECT = 0.15;
	BACKLIGHT = skin.rgb * vec3(0.32, 0.12, 0.08);
	EMISSION = fx_emission(clamp(dot(NORMAL, VIEW), 0.0, 1.0), fx_y);
}
