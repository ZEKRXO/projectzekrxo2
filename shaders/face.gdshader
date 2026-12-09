// The natural head: the base model's painted skin (features, lips, light
// stubble on men) re-toned to the character's skin colour, lit like the
// body's skin (soft wrapped light, warm light through thin skin).
shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap, specular_schlick_ggx;

#include "res://shaders/avatar_fx.gdshaderinc"

uniform vec4 skin : source_color = vec4(1.0, 0.88, 0.8, 1.0);
uniform sampler2D skin_tex : source_color, filter_linear_mipmap_anisotropic;
// The painted texture's own average tone, divided out before re-toning.
uniform vec3 tex_tone = vec3(0.643, 0.454, 0.318);
uniform vec4 lips : source_color = vec4(0.62, 0.3, 0.3, 1.0);

void vertex() {
	FX_VERTEX
}

void fragment() {
	if (fx_cut(fx_y, fx_p)) {
		discard;
	}
	vec3 t = texture(skin_tex, UV).rgb;
	// keep the painted detail (shading, lips, brows of the skin), swap the tone
	// shading and features from the paint's brightness, only a little of its colour
	float lum = dot(t, vec3(0.3, 0.55, 0.15)) / dot(tex_tone, vec3(0.3, 0.55, 0.15));
	vec3 hue = (t / max(tex_tone, vec3(0.05))) / max(lum, 0.05);
	vec3 col = skin.rgb * 0.84 * mix(1.0, lum, 0.8) * mix(vec3(1.0), hue, 0.3);
	ALBEDO = clamp(col, 0.0, 1.0);
	ROUGHNESS = 0.55;
	SPECULAR = 0.35;
	RIM = 0.15;
	RIM_TINT = 0.5;
	BACKLIGHT = skin.rgb * vec3(0.32, 0.12, 0.08);
	EMISSION = fx_emission(clamp(dot(NORMAL, VIEW), 0.0, 1.0), fx_y);
}
