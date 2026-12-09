// Floor 1's ground, painted from the terrain's vertex colours
// (r dirt road, g cobbles or flagstones, b farmland, a sand) plus the height
// and slope: meadow grass with patches of wildflowers, rock on steep slopes
// and snow on the high peaks, a muddy bed under the water, Hearthstead's
// plaza and the flagstone ring of the Warden's arena. Banded toon light.
shader_type spatial;
render_mode specular_disabled;

#include "res://shaders/terrain.gdshaderinc"

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 shade_tint : source_color = vec4(0.66, 0.7, 0.88, 1.0);
uniform vec2 town = vec2(0.0, 0.0);
uniform float plaza_r = 16.0;
uniform vec2 arena_c = vec2(262.0, -222.0);
uniform float arena_r = 22.0;
uniform vec2 field_c[4];
uniform float field_a[4];
uniform float field_kind[4];          // 0 = ploughed rows, 1 = young green crop
uniform float snow_line = 92.0;

varying vec3 wpos;
varying vec3 wnorm;
varying vec4 paint;
varying float wet;

const float PI_ = 3.14159265;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	paint = COLOR;
	wet = UV.x;
}

vec3 cobbles(vec2 p, float n2, float scale, vec3 a, vec3 b, vec3 mortar) {
	vec3 c = terrain_cells(p * scale, 0.85);
	vec3 st = mix(a, b, c.z) * (0.95 + n2 * 0.1) * (1.06 - c.x * 0.16);
	float seam = 1.0 - smoothstep(0.03, 0.09, c.y);
	return mix(st, mortar, seam * 0.75);
}

void fragment() {
	vec2 p = wpos.xz;
	float px = length(fwidth(p));
	float n1 = texture(noise_tex, p * 0.012).r;
	float n2 = texture(noise_tex, p * 0.06 + vec2(0.3, 0.7)).r;
	float n3 = texture(noise_tex, p * 0.004 + vec2(0.5, 0.2)).r;
	float n4 = texture(noise_tex, p * 0.15 + vec2(0.1, 0.4)).r;
	vec3 col = grass_tone(n1, n2, n3);

	// Wildflowers in patches, faded out before they would shimmer.
	vec3 fc = terrain_cells(p * 1.3, 0.9);
	float fpatch = smoothstep(0.52, 0.64, texture(noise_tex, p * 0.02 + vec2(0.71, 0.13)).r);
	float flower = step(0.84, fc.z) * fpatch * (1.0 - smoothstep(0.05, 0.085, fc.x));
	flower *= 1.0 - smoothstep(0.03, 0.07, px);
	float pick = fract(fc.z * 37.0);
	vec3 petal = pick < 0.4 ? vec3(0.98, 0.97, 0.92) : (pick < 0.75 ? vec3(1.0, 0.86, 0.3) : vec3(0.98, 0.6, 0.75));
	col = mix(col, petal, flower);

	// Higher meadows turn cooler and darker; the mountain foothills are
	// tufty and dry.
	float alt = smoothstep(14.0, 48.0, wpos.y);
	col = mix(col, col * vec3(0.86, 0.92, 0.86), alt * 0.6);

	// Bare brown earth where the slope starts to bite, then rock with strata
	// and dark clefts on the steep faces; snow only on the highest peaks.
	float slope = 1.0 - clamp(wnorm.y, 0.0, 1.0);
	float earth = smoothstep(0.13, 0.24, slope + (n2 - 0.5) * 0.12) * smoothstep(4.0, 16.0, wpos.y);
	col = mix(col, mix(vec3(0.47, 0.38, 0.27), vec3(0.56, 0.47, 0.33), n4) * (0.9 + n1 * 0.2), earth * 0.8);
	float rock = smoothstep(0.24, 0.36, slope + (n2 - 0.5) * 0.14 + alt * 0.06);
	// Strata warped by noise and faded out with distance (they alias into
	// stripes far away); broad grey-to-brown swings across the range.
	float strata = sin(wpos.y * 0.45 + n1 * 10.0 + n2 * 3.0) * 0.5 + 0.5;
	strata = mix(0.5, strata, 1.0 - smoothstep(0.12, 0.5, px));
	vec3 rock_col = mix(vec3(0.34, 0.31, 0.29), vec3(0.53, 0.49, 0.44), n1 * 0.6 + strata * 0.4);
	rock_col *= mix(vec3(1.0), vec3(1.06, 0.98, 0.9), smoothstep(0.4, 0.7, n3));
	rock_col = mix(rock_col, vec3(0.45, 0.37, 0.29), (1.0 - alt) * 0.35);
	float cleft = smoothstep(0.62, 0.9, n4) * (0.5 + 0.5 * smoothstep(0.35, 0.6, slope));
	rock_col = mix(rock_col, vec3(0.22, 0.21, 0.22), cleft * 0.65);
	col = mix(col, rock_col, rock);
	float snow = smoothstep(snow_line, snow_line + 12.0, wpos.y + (n1 - 0.5) * 26.0);
	snow *= 1.0 - smoothstep(0.38, 0.58, slope + (n2 - 0.5) * 0.25);
	col = mix(col, mix(vec3(0.86, 0.89, 0.95), vec3(0.97, 0.98, 1.0), n2), snow);

	// Sand along the water.
	float sand = smoothstep(0.3, 0.7, paint.a + (n2 - 0.5) * 0.35);
	col = mix(col, vec3(0.86, 0.8, 0.62) * (0.92 + n4 * 0.12), sand);

	// Farmland: ploughed rows or a young green crop.
	if (paint.b > 0.02) {
		int best = 0;
		float bd = 1e9;
		for (int i = 0; i < 4; i++) {
			float d = distance(p, field_c[i]);
			if (d < bd) { bd = d; best = i; }
		}
		float a = field_a[best];
		vec2 l = p - field_c[best];
		l = vec2(cos(a) * l.x + sin(a) * l.y, -sin(a) * l.x + cos(a) * l.y);
		float row = sin(l.y * 2.0 * PI_ / 1.3) * 0.5 + 0.5;
		vec3 soil = mix(vec3(0.47, 0.37, 0.26), vec3(0.62, 0.51, 0.36), row) * (0.92 + n2 * 0.14);
		vec3 crop = mix(soil, vec3(0.42, 0.62, 0.26) * (0.9 + n4 * 0.2), smoothstep(0.55, 0.8, row) * field_kind[best]);
		col = mix(col, crop, smoothstep(0.2, 0.6, paint.b + (n2 - 0.5) * 0.2));
	}

	// Dirt roads: worn ruts, pebbles, ragged grassy edges.
	float road = smoothstep(0.3, 0.62, paint.r + (n2 - 0.5) * 0.35 + (n4 - 0.5) * 0.15);
	if (road > 0.0) {
		vec3 pc = terrain_cells(p * 2.4, 1.0);
		float pebble = step(0.8, pc.z) * (1.0 - smoothstep(0.1, 0.15, pc.x));
		vec3 dirt_col = DIRT * (0.86 + n2 * 0.2 + n4 * 0.06);
		dirt_col *= 1.0 - smoothstep(0.75, 1.0, paint.r) * smoothstep(0.35, 0.65, n4) * 0.08;
		dirt_col = mix(dirt_col, vec3(0.84, 0.8, 0.68), pebble * 0.7);
		col = mix(col, dirt_col, road);
	}

	// Cobbles (town streets) and broken flagstones (ruins).
	float pave = smoothstep(0.35, 0.6, paint.g + (n4 - 0.5) * 0.2);
	if (pave > 0.0) {
		vec2 tp = p - town;
		float tr = length(tp);
		vec3 st;
		if (tr < plaza_r + 1.0) {
			// The plaza: spokes of pale stone from the Waystone, two rings of
			// set stones and a curb.
			vec3 c = terrain_cells(p * 2.1, 0.8);
			st = mix(vec3(0.8, 0.75, 0.64), vec3(0.71, 0.68, 0.62), c.z) * (0.95 + n2 * 0.1) * (1.05 - c.x * 0.14);
			float a = atan(tp.x, -tp.y);
			float spoke = abs(mod(a + PI_ / 8.0, PI_ / 4.0) - PI_ / 8.0) * tr;
			float spokes = (1.0 - smoothstep(0.5, 0.6, spoke)) * step(4.4, tr);
			st = mix(st, vec3(0.86, 0.83, 0.76) * (1.05 - c.x * 0.14), spokes * 0.55);
			float seam = 1.0 - smoothstep(0.02, 0.06, c.y);
			float inner = step(3.5, tr) * step(tr, 4.4);
			float curb = step(plaza_r - 0.9, tr);
			if (inner + curb > 0.0) {
				float seg = abs(fract(a * tr / 1.2) - 0.5) * 1.2;
				float edge = curb > 0.0 ? abs(tr - (plaza_r - 0.9)) : min(abs(tr - 3.5), abs(tr - 4.4));
				st = mix(vec3(0.6, 0.62, 0.68), vec3(0.66, 0.62, 0.57), curb) * (0.95 + n2 * 0.1);
				seam = max(1.0 - smoothstep(0.02, 0.05, seg), 1.0 - smoothstep(0.02, 0.05, edge));
			}
			st = mix(st, vec3(0.49, 0.46, 0.42), seam * 0.7);
		} else {
			bool in_town = tr < 70.0;
			st = in_town
				? cobbles(p, n2, 1.7, vec3(0.74, 0.7, 0.62), vec3(0.64, 0.62, 0.6), vec3(0.45, 0.43, 0.4))
				: cobbles(p, n2, 0.9, vec3(0.7, 0.68, 0.62), vec3(0.6, 0.6, 0.58), vec3(0.38, 0.44, 0.3));
		}
		col = mix(col, st, pave);
	}

	// The Warden's arena: concentric flagstones and a ring of runes.
	vec2 ap = p - arena_c;
	float ar = length(ap);
	float arena = 1.0 - smoothstep(arena_r - 0.3, arena_r + 0.3, ar);
	if (arena > 0.0) {
		float ring_i = floor(ar / 2.4);
		float aa = atan(ap.x, ap.y) + ring_i * 0.7;
		float seg = abs(fract(aa * max(ar, 1.0) / 2.6) - 0.5) * 2.6;
		float rr = abs(fract(ar / 2.4) - 0.5) * 2.4;
		float seam = 1.0 - smoothstep(0.03, 0.07, min(seg, rr));
		float tone = fract(sin(ring_i * 12.9 + floor(aa * max(ar, 1.0) / 2.6) * 78.2) * 43758.5);
		vec3 arena_col = mix(vec3(0.62, 0.61, 0.64), vec3(0.68, 0.66, 0.69), tone) * (0.92 + n2 * 0.16);
		arena_col = mix(arena_col, vec3(0.46, 0.45, 0.5), seam * 0.8);
		float glow = 1.0 - smoothstep(0.0, 0.35, abs(ar - (arena_r - 3.0)));
		arena_col = mix(arena_col, vec3(0.62, 0.9, 0.86), glow * 0.6);
		col = mix(col, arena_col, arena);
	}

	// Under the water: a dark, mossy bed (the water shader adds the depth).
	col = mix(col, mix(vec3(0.3, 0.36, 0.3), vec3(0.42, 0.44, 0.36), n2), smoothstep(0.2, 0.8, wet));

	ALBEDO = terrain_lin(col);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.3 + 0.7 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) / PI;
	} else {
		// A soft terminator, then a gentle gradient inside the lit band so
		// hills and mountain faces keep their shape; cool, darker shadows.
		float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
		float b = smoothstep(0.08, 0.26, ndl * ATTENUATION);
		vec3 band = mix(shade_tint.rgb * 0.5, vec3(0.6 + 0.4 * smoothstep(0.15, 0.85, ndl)), b);
		DIFFUSE_LIGHT += band * LIGHT_COLOR / PI;
	}
}
