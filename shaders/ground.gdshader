// Stylized painted ground: two grass greens broken up by noise, dirt paths,
// plaza stone near the town centre, all with banded toon light.
shader_type spatial;
render_mode specular_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 grass_a : source_color = vec4(0.27, 0.5, 0.2, 1.0);
uniform vec4 grass_b : source_color = vec4(0.42, 0.6, 0.22, 1.0);
uniform vec4 dirt : source_color = vec4(0.56, 0.48, 0.3, 1.0);
uniform vec4 stone : source_color = vec4(0.56, 0.54, 0.52, 1.0);
uniform vec4 shade_tint : source_color = vec4(0.7, 0.72, 0.85, 1.0);
uniform float plaza_radius = 15.0;
uniform vec2 arena_center = vec2(0.0, -120.0);
uniform float arena_radius = 22.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float path_mask(vec2 p) {
	// Winding path from town to the boss arena.
	float x = p.x - sin(p.y * 0.035) * 9.0;
	float on_path = 1.0 - smoothstep(2.2, 3.6, abs(x));
	on_path *= step(arena_center.y + arena_radius - 2.0, p.y) * step(p.y, -plaza_radius + 1.0);
	return on_path;
}

void fragment() {
	vec2 p = world_pos.xz;
	float n1 = texture(noise_tex, p * 0.012).r;
	float n2 = texture(noise_tex, p * 0.06 + vec2(0.3, 0.7)).r;
	vec3 col = mix(grass_a.rgb, grass_b.rgb, smoothstep(0.35, 0.65, n1));
	col *= 0.92 + n2 * 0.16;
	float pth = path_mask(p + (n2 - 0.5) * 2.0);
	col = mix(col, dirt.rgb * (0.9 + n2 * 0.2), pth);
	float r = length(p);
	float plaza = 1.0 - smoothstep(plaza_radius - 0.4, plaza_radius + 0.4, r + (n2 - 0.5) * 0.8);
	// Stone tiles in the plaza.
	vec2 tile = abs(fract(p * 0.33) - 0.5);
	float seam = smoothstep(0.47, 0.495, max(tile.x, tile.y));
	vec3 plaza_col = stone.rgb * (0.94 + n2 * 0.1) * (1.0 - seam * 0.22);
	col = mix(col, plaza_col, plaza);
	float ar = length(p - arena_center);
	float arena = 1.0 - smoothstep(arena_radius - 0.5, arena_radius + 0.5, ar);
	vec3 arena_col = vec3(0.38, 0.37, 0.38) * (0.9 + n2 * 0.2);
	float ring = smoothstep(0.35, 0.0, abs(ar - (arena_radius - 3.0)));
	arena_col = mix(arena_col, vec3(0.55, 0.45, 0.85), ring * 0.6);
	col = mix(col, arena_col, arena);
	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	float lit = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	float b = smoothstep(0.2, 0.3, lit);
	vec3 band = mix(shade_tint.rgb * 0.6, vec3(1.0), b);
	DIFFUSE_LIGHT += band * LIGHT_COLOR / PI;
}
