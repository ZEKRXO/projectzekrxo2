shader_type spatial;
render_mode cull_disabled;
// A falling leaf (or blossom petal): the quad tumbles about its own tilted
// axis while it falls (see leaf_fall.gdshader for INSTANCE_CUSTOM) and lies
// flat once it lands.

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint_a : source_color = vec4(0.62, 0.6, 0.22, 1.0);
uniform vec4 tint_b : source_color = vec4(0.55, 0.32, 0.12, 1.0);

varying float v_seed;

mat3 axis_angle(vec3 ax, float a) {
	float c = cos(a);
	float s = sin(a);
	float t = 1.0 - c;
	return mat3(
		vec3(t * ax.x * ax.x + c, t * ax.x * ax.y + s * ax.z, t * ax.x * ax.z - s * ax.y),
		vec3(t * ax.x * ax.y - s * ax.z, t * ax.y * ax.y + c, t * ax.y * ax.z + s * ax.x),
		vec3(t * ax.x * ax.z + s * ax.y, t * ax.y * ax.z - s * ax.x, t * ax.z * ax.z + c));
}

void vertex() {
	float seed = INSTANCE_CUSTOM.w;
	float age = INSTANCE_CUSTOM.y;
	float landed = INSTANCE_CUSTOM.z;
	v_seed = seed;
	mat3 r;
	if (landed > 0.0) {
		// Flat on the ground, turned any which way.
		r = axis_angle(vec3(0.0, 1.0, 0.0), seed * 6.2831853) * mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, -1.0), vec3(0.0, 1.0, 0.0));
	} else {
		vec3 ax = normalize(vec3(sin(seed * 41.0), 0.35 + fract(seed * 7.3), cos(seed * 23.0)));
		r = axis_angle(ax, age * (1.8 + 2.6 * fract(seed * 13.7)) + seed * 6.2831853);
	}
	VERTEX = r * VERTEX;
	NORMAL = r * NORMAL;
}

void fragment() {
	vec4 t = texture(leaf_tex, UV);
	vec3 tint = mix(tint_a.rgb, tint_b.rgb, fract(v_seed * 3.7));
	ALBEDO = tint * mix(0.75, 1.0, t.r);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.8;
	SPECULAR = 0.15;
	BACKLIGHT = tint * 0.45;
}
