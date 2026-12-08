// Wind-swayed grass blades for a MultiMesh. Each blade samples the same
// terrain colour as the ground under it, darker at the root and lighter at
// the tip, so the grass melts into the painted ground instead of sitting on it.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://shaders/terrain.gdshaderinc"

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float wind_strength = 0.16;
uniform float wind_speed = 1.4;

varying float height;
varying vec3 ground;

void vertex() {
	height = UV.y;
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 p = wp.xz;
	float n1 = textureLod(noise_tex, p * 0.012, 0.0).r;
	float n2 = textureLod(noise_tex, p * 0.06 + vec2(0.3, 0.7), 0.0).r;
	float n3 = textureLod(noise_tex, p * 0.004 + vec2(0.5, 0.2), 0.0).r;
	ground = grass_tone(n1, n2, n3);
	float sway = sin(TIME * wind_speed + wp.x * 0.25 + wp.z * 0.18) * 0.6
		+ sin(TIME * wind_speed * 2.3 + wp.x * 0.9) * 0.25;
	float bend = (1.0 - UV.y);
	VERTEX.x += sway * wind_strength * bend * bend;
	VERTEX.z += sway * wind_strength * 0.5 * bend * bend;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float t = 1.0 - height;
	vec3 tip = ground * 1.15 + vec3(0.02, 0.03, 0.01);
	ALBEDO = terrain_lin(mix(ground * 0.8, tip, t) * COLOR.rgb);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		// Point lights (Waystone, braziers): a soft local glow that fades with
		// distance, instead of a hard-edged sphere of flat colour.
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.3 + 0.7 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) / PI;
	} else {
		float lit = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
		float b = smoothstep(0.2, 0.3, lit);
		DIFFUSE_LIGHT += mix(vec3(0.7, 0.72, 0.85) * 0.6, vec3(1.0), b) * LIGHT_COLOR / PI;
	}
}
