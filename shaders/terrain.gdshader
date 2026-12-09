// Floor 1's ground, physically lit. Seven tiling ground materials in two
// texture arrays (albedo, normal): 0 grass, 1 dirt, 2 rock, 3 sand,
// 4 leaf litter, 5 cobbles, 6 snow. Where each goes comes from the
// terrain's vertex paint (r dirt road, g cobbles or flagstones, b farmland,
// a sand), UV (x under water, y under the woods), the slope and the height.
// Layers meet with height-aware blends so pebbles poke through grass and
// grass grows between the cobbles. Grass is sampled at two scales and
// rotations to hide the tiling; rock is projected from three sides so
// cliffs don't smear. Broad noise varies the colours across the floor.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_arr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec2 town = vec2(0.0, 0.0);
uniform float plaza_r = 20.0;
uniform float town_wall = 100.0;
uniform vec2 field_c[8];
uniform float field_a[8];
uniform float field_kind[8];          // 0 = ripe wheat stubble, 1 = young green crop
uniform int field_count = 0;
uniform float snow_line = 92.0;
uniform float normal_strength = 1.0;

varying vec3 wpos;
varying vec3 wnorm;
varying vec4 paint;
varying vec2 extra;

const float PI_ = 3.14159265;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	paint = COLOR;
	extra = UV;
}

// Tangent-space normal from the array (RG stored, Z rebuilt).
vec3 tn_decode(vec4 t) {
	vec2 xy = t.rg * 2.0 - 1.0;
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

struct Layer {
	vec3 alb;
	vec2 nxy;      // tangent-space slope (top projection)
	float h;       // height proxy
	float rough;
};

Layer top_layer(float idx, vec2 uv, vec2 dx, vec2 dy, float rough) {
	Layer l;
	vec4 a = textureGrad(albedo_arr, vec3(uv, idx), dx, dy);
	vec3 n = tn_decode(textureGrad(normal_arr, vec3(uv, idx), dx, dy));
	l.alb = a.rgb;
	l.nxy = n.xy / max(n.z, 0.25);
	l.h = dot(a.rgb, vec3(0.3, 0.59, 0.11));
	l.rough = rough;
	return l;
}

// Height-aware blend: the layer with more "height" wins near the seam.
float hblend(float w, float h_top, float h_bot) {
	return clamp((w - 0.5) * 2.4 + (h_top - h_bot) * 1.6 + 0.5, 0.0, 1.0) * step(0.001, w);
}

Layer mix_layer(Layer a, Layer b, float t) {
	Layer o;
	o.alb = mix(a.alb, b.alb, t);
	o.nxy = mix(a.nxy, b.nxy, t);
	o.h = mix(a.h, b.h, t);
	o.rough = mix(a.rough, b.rough, t);
	return o;
}

vec2 rot2(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

void fragment() {
	vec2 p = wpos.xz;
	vec3 ng = normalize(wnorm);
	vec2 dpx = dFdx(p);
	vec2 dpy = dFdy(p);
	float slope = 1.0 - clamp(ng.y, 0.0, 1.0);
	float m1 = texture(noise_tex, p * 0.0019).r;
	float m2 = texture(noise_tex, p * 0.0105 + vec2(0.31, 0.17)).r;
	float m3 = texture(noise_tex, p * 0.047 + vec2(0.71, 0.53)).r;
	float m4 = texture(noise_tex, p * 0.0042 + vec2(0.13, 0.91)).r;

	// ---- grass, at two scales so it does not tile
	float s1 = 1.0 / 3.4;
	float s2 = 1.0 / 11.5;
	vec2 q2 = rot2(p, 0.71);
	Layer g1 = top_layer(0.0, p * s1, dpx * s1, dpy * s1, 0.92);
	Layer g2 = top_layer(0.0, q2 * s2 + vec2(0.37, 0.11), rot2(dpx, 0.71) * s2, rot2(dpy, 0.71) * s2, 0.92);
	g2.nxy = rot2(g2.nxy, -0.71);
	Layer L = mix_layer(g1, g2, smoothstep(0.3, 0.7, m3) * 0.55 + 0.15);
	// The grass texture is a touch yellow: pull it toward a fresh meadow green.
	L.alb *= vec3(0.86, 1.1, 0.95);
	// Lush, dry and cool meadows across the floor.
	vec3 lush = vec3(0.86, 1.02, 0.78);
	vec3 dry = vec3(1.18, 1.05, 0.72);
	L.alb *= mix(vec3(1.0), lush, smoothstep(0.45, 0.7, m1));
	L.alb *= mix(vec3(1.0), dry, smoothstep(0.58, 0.78, m4) * 0.8);
	L.alb *= 0.9 + 0.2 * m2;
	float alt = smoothstep(14.0, 60.0, wpos.y);
	L.alb *= mix(vec3(1.0), vec3(0.9, 0.95, 0.86), alt);

	// ---- leaf litter under the woods
	float w_forest = smoothstep(0.12, 0.6, extra.y + (m3 - 0.5) * 0.35);
	if (w_forest > 0.001) {
		float sc = 1.0 / 3.0;
		Layer f = top_layer(4.0, p * sc, dpx * sc, dpy * sc, 0.95);
		L = mix_layer(L, f, hblend(w_forest, f.h + 0.1, L.h));
	}

	// ---- bare soil where the slope starts to bite, and dirt roads
	float w_earth = smoothstep(0.13, 0.26, slope + (m3 - 0.5) * 0.12) * smoothstep(3.0, 12.0, wpos.y);
	float w_road = smoothstep(0.3, 0.62, paint.r + (m3 - 0.5) * 0.35 + (m2 - 0.5) * 0.15);
	float w_dirt = max(w_earth * 0.85, w_road);
	if (w_dirt > 0.001 || paint.b > 0.02 || extra.x > 0.02) {
		float sc = 1.0 / 3.6;
		Layer d = top_layer(1.0, p * sc, dpx * sc, dpy * sc, 0.95);
		// Ruts darker in the middle of the road, drier at the edges.
		d.alb *= mix(vec3(1.06, 1.03, 0.98), vec3(0.92), smoothstep(0.8, 1.0, paint.r) * smoothstep(0.35, 0.65, m3));
		if (w_dirt > 0.001) {
			L = mix_layer(L, d, hblend(w_dirt, d.h, L.h - 0.05));
		}
		// ---- farmland: ploughed rows or a young crop
		if (paint.b > 0.02) {
			int best = 0;
			float bd = 1e9;
			for (int i = 0; i < field_count; i++) {
				float dd = distance(p, field_c[i]);
				if (dd < bd) { bd = dd; best = i; }
			}
			float a = field_a[best];
			vec2 l = p - field_c[best];
			l = vec2(cos(a) * l.x + sin(a) * l.y, -sin(a) * l.x + cos(a) * l.y);
			float row = sin(l.y * 2.0 * PI_ / 1.2) * 0.5 + 0.5;
			Layer soil = d;
			soil.alb *= vec3(0.78, 0.72, 0.66) * (0.8 + 0.35 * row);
			soil.nxy += vec2(0.0, cos(l.y * 2.0 * PI_ / 1.2) * 0.35);
			Layer crop = g1;
			crop.alb *= vec3(0.92, 1.08, 0.7);
			float crop_t = smoothstep(0.45, 0.8, row) * field_kind[best];
			Layer fl = mix_layer(soil, crop, crop_t);
			L = mix_layer(L, fl, smoothstep(0.2, 0.6, paint.b + (m3 - 0.5) * 0.2));
		}
		// ---- the bed under the water: dark silt
		float w_wet = smoothstep(0.2, 0.8, extra.x);
		if (w_wet > 0.0) {
			Layer bed = d;
			bed.alb *= vec3(0.55, 0.6, 0.5);
			bed.rough = 0.4;
			L = mix_layer(L, bed, w_wet);
		}
	}

	// ---- sand along the water
	float w_sand = smoothstep(0.3, 0.7, paint.a + (m3 - 0.5) * 0.35) * (1.0 - smoothstep(0.2, 0.8, extra.x));
	if (w_sand > 0.001) {
		float sc = 1.0 / 4.0;
		Layer s = top_layer(3.0, p * sc, dpx * sc, dpy * sc, 0.9);
		L = mix_layer(L, s, hblend(w_sand, s.h, L.h));
	}

	// ---- cobbles in town, flagstones at the Keep and the ruins
	float w_pave = smoothstep(0.35, 0.6, paint.g + (m3 - 0.5) * 0.2);
	if (w_pave > 0.001) {
		float tr = length(p - town);
		bool in_town = tr < town_wall + 4.0;
		float sc = in_town ? (tr < plaza_r + 0.5 ? 1.0 / 3.4 : 1.0 / 2.7) : 1.0 / 4.6;
		Layer c = top_layer(5.0, p * sc, dpx * sc, dpy * sc, 0.78);
		if (in_town && tr < plaza_r + 0.5) {
			c.alb *= vec3(1.16, 1.12, 1.04);
			// A curb of set stones round the plaza.
			float curb = 1.0 - smoothstep(0.0, 0.5, abs(tr - (plaza_r - 0.5)));
			c.alb = mix(c.alb, c.alb * 0.8, curb);
		} else if (!in_town) {
			c.alb *= vec3(0.94, 0.97, 0.9);
		}
		L = mix_layer(L, c, hblend(w_pave, c.h + 0.15, L.h));
	}

	// ---- rock on steep faces, projected from three sides
	float w_rock = smoothstep(0.27, 0.42, slope + (m2 - 0.5) * 0.14 + alt * 0.05);
	vec3 n_world;
	vec3 n_top = normalize(vec3(L.nxy.x * normal_strength + ng.x, ng.y, -L.nxy.y * normal_strength + ng.z));
	if (w_rock > 0.001) {
		float sc = 1.0 / 7.0;
		vec3 bw = pow(abs(ng), vec3(4.0));
		bw /= (bw.x + bw.y + bw.z);
		vec3 sgn = sign(ng);
		vec2 ux = vec2(wpos.z * sgn.x, -wpos.y) * sc;
		vec2 uy = vec2(wpos.x, wpos.z) * sc;
		vec2 uz = vec2(-wpos.x * sgn.z, -wpos.y) * sc;
		vec3 dwx = dFdx(wpos) * sc;
		vec3 dwy = dFdy(wpos) * sc;
		vec4 ax = textureGrad(albedo_arr, vec3(ux, 2.0), vec2(dwx.z, -dwx.y), vec2(dwy.z, -dwy.y));
		vec4 ay = textureGrad(albedo_arr, vec3(uy, 2.0), dwx.xz, dwy.xz);
		vec4 az = textureGrad(albedo_arr, vec3(uz, 2.0), vec2(-dwx.x, -dwx.y), vec2(-dwy.x, -dwy.y));
		vec3 tx = tn_decode(textureGrad(normal_arr, vec3(ux, 2.0), vec2(dwx.z, -dwx.y), vec2(dwy.z, -dwy.y)));
		vec3 ty = tn_decode(textureGrad(normal_arr, vec3(uy, 2.0), dwx.xz, dwy.xz));
		vec3 tz = tn_decode(textureGrad(normal_arr, vec3(uz, 2.0), vec2(-dwx.x, -dwx.y), vec2(-dwy.x, -dwy.y)));
		// Whiteout-style blend per projection, back into world space.
		vec3 nx = vec3(ng.x, ng.y + tx.y, ng.z + tx.x * sgn.x);
		vec3 ny = vec3(ng.x + ty.x, ng.y, ng.z - ty.y);
		vec3 nz = vec3(ng.x - tz.x * sgn.z, ng.y + tz.y, ng.z);
		vec3 n_rock = normalize(nx * bw.x + ny * bw.y + nz * bw.z);
		vec3 rock_alb = ax.rgb * bw.x + ay.rgb * bw.y + az.rgb * bw.z;
		// Warmer, browner rock low down, colder grey up high; broad stains.
		rock_alb *= mix(vec3(1.08, 1.0, 0.9), vec3(0.94, 0.97, 1.02), alt);
		rock_alb *= 0.85 + 0.3 * m2;
		float rh = dot(rock_alb, vec3(0.3, 0.59, 0.11));
		float t = hblend(w_rock, rh + 0.1, L.h);
		L.alb = mix(L.alb, rock_alb, t);
		L.rough = mix(L.rough, 0.82, t);
		L.h = mix(L.h, rh, t);
		n_world = normalize(mix(n_top, n_rock, t));
	} else {
		n_world = n_top;
	}

	// ---- snow on the high peaks, settling on the flatter ledges
	float w_snow = smoothstep(snow_line, snow_line + 14.0, wpos.y + (m2 - 0.5) * 30.0)
		* (1.0 - smoothstep(0.42, 0.62, slope + (m3 - 0.5) * 0.2));
	if (w_snow > 0.001) {
		float sc = 1.0 / 6.0;
		Layer s = top_layer(6.0, p * sc, dpx * sc, dpy * sc, 0.6);
		float t = hblend(w_snow, s.h, L.h - 0.2);
		L.alb = mix(L.alb, s.alb, t);
		L.rough = mix(L.rough, 0.6, t);
		n_world = normalize(mix(n_world, normalize(vec3(s.nxy.x * 0.5 + ng.x, ng.y, -s.nxy.y * 0.5 + ng.z)), t));
	}

	ALBEDO = L.alb;
	ROUGHNESS = L.rough;
	// Matte ground: rough meadow and soil barely reflect the sky, even at a
	// glancing angle; wet beds and polished stone a little more.
	SPECULAR = 0.08 + 0.5 * (1.0 - L.rough);
	// Crevices (dark texels) take less sky light.
	AO = mix(1.0, smoothstep(0.02, 0.45, L.h), 0.55);
	AO_LIGHT_AFFECT = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
}
