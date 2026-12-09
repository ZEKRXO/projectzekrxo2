// Shared terrain colours, so grass blades take exactly the colour of the
// ground they grow from (ground.gdshader and grass.gdshader both include it).
// Colours here are sRGB, like a colour picker; terrain_lin() converts the
// final mix to the linear space ALBEDO expects.

const vec3 GRASS_A = vec3(0.37, 0.57, 0.3);
const vec3 GRASS_B = vec3(0.51, 0.67, 0.34);
const vec3 GRASS_DRY = vec3(0.7, 0.71, 0.4);
const vec3 DIRT = vec3(0.74, 0.65, 0.43);

// n1: broad patches, n2: fine breakup, n3: very large dry meadows.
vec3 grass_tone(float n1, float n2, float n3) {
	vec3 col = mix(GRASS_A, GRASS_B, smoothstep(0.35, 0.65, n1));
	col = mix(col, GRASS_DRY, smoothstep(0.56, 0.74, n3) * 0.5);
	return col * (0.94 + n2 * 0.12);
}

vec3 terrain_lin(vec3 c) {
	return pow(max(c, vec3(0.0)), vec3(2.2));
}

vec2 terrain_hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Cellular noise: x = distance to the nearest cell point, y = distance to
// the cell edge (F2 - F1), z = a random id for the cell.
vec3 terrain_cells(vec2 x, float jitter) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = terrain_hash2(n + g);
			vec2 r = g + 0.5 + (o - 0.5) * jitter - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = fract(o.x * 13.7 + o.y * 7.3);
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec3(sqrt(d1), sqrt(d2) - sqrt(d1), id);
}
