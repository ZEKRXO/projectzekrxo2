// Eyes: the base model's eyeball texture, its brown iris recoloured to the
// character's eye colour; glossy and wet.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/avatar_fx.gdshaderinc"

uniform sampler2D eye_tex : source_color, filter_linear_mipmap;
instance uniform vec4 iris : source_color = vec4(0.3, 0.5, 0.7, 1.0);

void vertex() {
	FX_VERTEX
}

void fragment() {
	if (fx_cut(fx_y, fx_p)) {
		discard;
	}
	vec3 t = texture(eye_tex, UV).rgb;
	vec3 ts = pow(t, vec3(1.0 / 2.2));        // judge colours as painted
	float mx = max(ts.r, max(ts.g, ts.b));
	float mn = min(ts.r, min(ts.g, ts.b));
	float sat = (mx - mn) / max(mx, 1e-3);
	// the iris is the saturated, darker brown; whites, pupil and lids are not
	float is_iris = smoothstep(0.4, 0.55, sat) * (1.0 - smoothstep(0.42, 0.55, mx)) * step(ts.g, ts.r);
	float l = dot(ts, vec3(0.3, 0.5, 0.2));
	vec3 col = mix(t, iris.rgb * clamp(l / 0.18, 0.25, 1.8) * 0.75, is_iris);
	ALBEDO = col;
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	EMISSION = fx_emission(clamp(dot(NORMAL, VIEW), 0.0, 1.0), fx_y);
}
