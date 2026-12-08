// Wind-swayed grass blades for a MultiMesh. Tip colour lighter than the base.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec4 base_color : source_color = vec4(0.18, 0.38, 0.14, 1.0);
uniform vec4 tip_color : source_color = vec4(0.55, 0.72, 0.28, 1.0);
uniform float wind_strength = 0.18;
uniform float wind_speed = 1.4;

varying float height;

void vertex() {
	height = UV.y;
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sway = sin(TIME * wind_speed + wp.x * 0.25 + wp.z * 0.18) * 0.6
		+ sin(TIME * wind_speed * 2.3 + wp.x * 0.9) * 0.25;
	float bend = (1.0 - UV.y);
	VERTEX.x += sway * wind_strength * bend * bend;
	VERTEX.z += sway * wind_strength * 0.5 * bend * bend;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float t = 1.0 - height;
	vec3 inst = COLOR.rgb;
	ALBEDO = mix(base_color.rgb, tip_color.rgb, t) * inst;
	ROUGHNESS = 1.0;
}

void light() {
	float lit = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	float b = smoothstep(0.2, 0.3, lit);
	DIFFUSE_LIGHT += mix(vec3(0.6, 0.65, 0.9) * 0.6, vec3(1.0), b) * LIGHT_COLOR / PI;
}
