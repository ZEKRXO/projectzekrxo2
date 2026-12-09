// Stylized water for the river, the lake and the ponds: clear and teal in
// the shallows, deep blue further out (from the depth behind the surface),
// a ragged band of foam along the shore, ripples that drift (or flow
// downstream on the river) and glints of sun.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 shallow : source_color = vec4(0.42, 0.8, 0.78, 1.0);
uniform vec4 deep : source_color = vec4(0.12, 0.36, 0.56, 1.0);
uniform vec4 foam_col : source_color = vec4(0.96, 0.99, 1.0, 1.0);
uniform float depth_scale = 2.4;
uniform float flow = 0.0;            // river: metres per second down UV.y
uniform float width = 10.0;          // river: metres across UV.x 0..1

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	v.xyz /= v.w;
	float depth = max(VERTEX.z - v.z, 0.0);
	float t = clamp(depth / depth_scale, 0.0, 1.0);

	vec2 a;
	vec2 b;
	if (flow > 0.0) {
		vec2 s = vec2(UV.x * width, UV.y);
		a = s * 0.07 + vec2(0.0, -TIME * flow * 0.07);
		b = s * 0.11 + vec2(0.37, -TIME * flow * 0.1);
	} else {
		a = wpos.xz * 0.05 + vec2(TIME * 0.012, TIME * 0.008);
		b = wpos.xz * 0.08 + vec2(-TIME * 0.01, TIME * 0.014);
	}
	vec3 n = normalize(texture(ripples, a).rgb * 2.0 - 1.0 + texture(ripples, b).rgb * 2.0 - 1.0);
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.35;

	// Foam: a ragged band at the shore, plus streaks on fast water.
	float fn = texture(foam_noise, a * 2.3).r * 0.6 + texture(foam_noise, b * 3.1).r * 0.4;
	float shore = 1.0 - smoothstep(0.0, 0.55 + fn * 0.5, depth);
	float foam = step(0.5, shore + fn * 0.25) * shore;
	if (flow > 0.0) {
		foam = max(foam, smoothstep(0.78, 0.86, fn) * 0.5);
	}

	vec3 col = mix(shallow.rgb, deep.rgb, smoothstep(0.0, 1.0, t));
	ALBEDO = mix(col, foam_col.rgb, foam);
	ALPHA = clamp(mix(0.5, 0.93, t) + foam, 0.0, 1.0);
	ROUGHNESS = mix(0.05, 0.6, foam);
	METALLIC = 0.0;
	SPECULAR = 0.55;
}
