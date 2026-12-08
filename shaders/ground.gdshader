// Stylized painted ground: grass tones broken up by noise with sparse
// wildflowers, a rutted dirt road, footpaths to each house, a cobbled plaza
// with a curb and spokes around the Waystone, and the flagstone boss arena.
// All with banded toon light.
shader_type spatial;
render_mode specular_disabled;

#include "res://shaders/terrain.gdshaderinc"

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
// sRGB values (no source_color hint): the whole ground is mixed in sRGB and
// converted once at the end.
uniform vec3 stone_a = vec3(0.8, 0.75, 0.64);
uniform vec3 stone_b = vec3(0.71, 0.68, 0.62);
uniform vec3 mortar = vec3(0.49, 0.46, 0.42);
uniform vec4 shade_tint : source_color = vec4(0.7, 0.72, 0.85, 1.0);
uniform float plaza_radius = 15.0;
uniform vec2 arena_center = vec2(0.0, -120.0);
uniform float arena_radius = 22.0;
// Houses around the plaza (angle from north, clockwise; distance to centre),
// so a footpath can run from the plaza to each front door.
uniform int house_count = 0;
uniform float house_ang[16];
uniform float house_r[16];

varying vec3 world_pos;

const float PI_ = 3.14159265;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Lateral distance from the winding road's centre line, or a large value off it.
float road_x(vec2 p) {
	if (p.y > -plaza_radius + 1.0 || p.y < arena_center.y + arena_radius - 2.0) {
		return 99.0;
	}
	return p.x - sin(p.y * 0.035) * 9.0;
}

float footpaths(vec2 p, float r, float wobble) {
	if (r < plaza_radius - 1.0 || r > 33.0) {
		return 0.0;
	}
	float a = atan(p.x, -p.y);
	float m = 0.0;
	for (int i = 0; i < 16; i++) {
		if (i >= house_count) {
			break;
		}
		float d = abs(mod(a - house_ang[i] + PI_, 2.0 * PI_) - PI_) * r;
		float along = step(r, house_r[i] - 2.4);
		m = max(m, along * (1.0 - smoothstep(0.55, 0.9, d + wobble)));
	}
	return m;
}

void fragment() {
	vec2 p = world_pos.xz;
	float px = length(fwidth(p));
	float n1 = texture(noise_tex, p * 0.012).r;
	float n2 = texture(noise_tex, p * 0.06 + vec2(0.3, 0.7)).r;
	float n3 = texture(noise_tex, p * 0.004 + vec2(0.5, 0.2)).r;
	vec3 col = grass_tone(n1, n2, n3);

	// Sparse wildflowers in patches, faded out before they would shimmer.
	vec3 fc = terrain_cells(p * 1.3, 0.9);
	float fpatch = smoothstep(0.5, 0.62, texture(noise_tex, p * 0.02 + vec2(0.71, 0.13)).r);
	float flower = step(0.86, fc.z) * fpatch * (1.0 - smoothstep(0.05, 0.085, fc.x));
	flower *= 1.0 - smoothstep(0.03, 0.07, px);
	float pick = fract(fc.z * 37.0);
	vec3 petal = pick < 0.4 ? vec3(0.98, 0.97, 0.92) : (pick < 0.75 ? vec3(1.0, 0.86, 0.3) : vec3(0.98, 0.6, 0.75));
	col = mix(col, petal, flower);

	// Dirt road with wheel ruts and pebbles, and footpaths to the houses.
	float r = length(p);
	float rx = road_x(p + (n2 - 0.5) * 2.0);
	float road = 1.0 - smoothstep(2.2, 3.6, abs(rx));
	float path = max(road, footpaths(p, r, (n2 - 0.5) * 0.6));
	vec3 pc = terrain_cells(p * 2.4, 1.0);
	float pebble = step(0.8, pc.z) * (1.0 - smoothstep(0.1, 0.15, pc.x));
	vec3 dirt_col = DIRT * (0.88 + n2 * 0.22);
	dirt_col *= 1.0 - road * (1.0 - smoothstep(0.0, 0.35, abs(abs(rx) - 0.95))) * 0.1;
	dirt_col = mix(dirt_col, vec3(0.84, 0.8, 0.68), pebble * 0.7);
	col = mix(col, dirt_col, path);

	// Cobbled plaza.
	float plaza = 1.0 - smoothstep(plaza_radius - 0.05, plaza_radius + 0.05, r);
	if (plaza > 0.0) {
		vec3 c = terrain_cells(p * 2.1, 0.8);
		vec3 st = mix(stone_a, stone_b, c.z) * (0.95 + n2 * 0.1) * (1.05 - c.x * 0.14);
		// Spokes of lighter stone from the Waystone, and two rings of set stones.
		float a = atan(p.x, -p.y);
		float spoke = abs(mod(a + PI_ / 8.0, PI_ / 4.0) - PI_ / 8.0) * r;
		float spokes = (1.0 - smoothstep(0.5, 0.6, spoke)) * step(4.4, r);
		st = mix(st, vec3(0.86, 0.83, 0.76) * (1.05 - c.x * 0.14), spokes * 0.55);
		float seam = 1.0 - smoothstep(0.02, 0.06, c.y);
		float inner = step(3.5, r) * step(r, 4.4);
		float curb = step(plaza_radius - 0.9, r);
		float ring = max(inner, curb);
		if (ring > 0.0) {
			float seg = abs(fract(a * r / 1.2) - 0.5) * 1.2;
			float edge = min(abs(r - 3.5), abs(r - 4.4));
			edge = curb > 0.0 ? abs(r - (plaza_radius - 0.9)) : edge;
			st = mix(vec3(0.6, 0.62, 0.68), vec3(0.66, 0.62, 0.57), curb) * (0.95 + n2 * 0.1);
			seam = max(1.0 - smoothstep(0.02, 0.05, seg), 1.0 - smoothstep(0.02, 0.05, edge));
		}
		st = mix(st, mortar, seam * 0.7);
		col = mix(col, st, plaza);
	}

	// The Warden's arena: concentric flagstones and a rune ring.
	vec2 ap = p - arena_center;
	float ar = length(ap);
	float arena = 1.0 - smoothstep(arena_radius - 0.3, arena_radius + 0.3, ar);
	if (arena > 0.0) {
		float ring_i = floor(ar / 2.4);
		float aa = atan(ap.x, ap.y) + ring_i * 0.7;
		float seg = abs(fract(aa * max(ar, 1.0) / 2.6) - 0.5) * 2.6;
		float rr = abs(fract(ar / 2.4) - 0.5) * 2.4;
		float seam = 1.0 - smoothstep(0.03, 0.07, min(seg, rr));
		float tone = fract(sin(ring_i * 12.9 + floor(aa * max(ar, 1.0) / 2.6) * 78.2) * 43758.5);
		vec3 arena_col = mix(vec3(0.62, 0.61, 0.64), vec3(0.68, 0.66, 0.69), tone) * (0.92 + n2 * 0.16);
		arena_col = mix(arena_col, vec3(0.46, 0.45, 0.5), seam * 0.8);
		float glow = 1.0 - smoothstep(0.0, 0.35, abs(ar - (arena_radius - 3.0)));
		arena_col = mix(arena_col, vec3(0.76, 0.66, 0.95), glow * 0.6);
		col = mix(col, arena_col, arena);
	}
	ALBEDO = terrain_lin(col);
	ROUGHNESS = 1.0;
	// No sky reflection: at grazing angles it washed the ground out.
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
		vec3 band = mix(shade_tint.rgb * 0.6, vec3(1.0), b);
		DIFFUSE_LIGHT += band * LIGHT_COLOR / PI;
	}
}
