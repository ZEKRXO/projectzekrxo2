// Anime face drawn on the head mesh: eyes (sclera, iris with gradient,
// pupil, two highlights, heavy upper lash with an outer flick, lower lash),
// brows, mouth and blush. UV holds head-space x+0.5 and 1-y, UV2.x holds
// head-space z (the face is at z < 0), all in the head kit's units.
// Lit like the world (soft wrapped light for skin); the eyes keep a little
// light of their own so they read at a distance.
shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap, specular_schlick_ggx;

#include "res://shaders/avatar_fx.gdshaderinc"

uniform vec4 skin : source_color = vec4(1.0, 0.88, 0.8, 1.0);
uniform vec4 eye_l : source_color = vec4(0.25, 0.55, 0.85, 1.0);
uniform vec4 eye_r : source_color = vec4(0.25, 0.55, 0.85, 1.0);
uniform vec4 lash : source_color = vec4(0.12, 0.08, 0.1, 1.0);
uniform vec4 brow : source_color = vec4(0.2, 0.15, 0.15, 1.0);
uniform vec4 lips : source_color = vec4(0.62, 0.3, 0.3, 1.0);
uniform vec4 blush_color : source_color = vec4(1.0, 0.5, 0.5, 1.0);
uniform float eye_size = 1.0;
uniform int eye_shape = 0;            // 0 round, 1 sharp, 2 soft
uniform float blink = 0.0;            // 0 open, 1 shut
uniform vec2 look = vec2(0.0);        // iris offset, -1..1
uniform float mouth_open = 0.0;
uniform float angry = 0.0;            // brows knit down (attacking, hurt)
uniform float blush = 0.35;
uniform float masculine = 0.0;        // lighter lashes, straighter brows, less blush

// Coverage of a signed distance (negative inside), antialiased.
float cov(float d) {
	float w = max(fwidth(d), 1e-5);
	return clamp(0.5 - d / w, 0.0, 1.0);
}

void vertex() {
	FX_VERTEX
}

void fragment() {
	if (fx_cut(fx_y, fx_p)) {
		discard;
	}
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);   // glTF flips V
	float front = smoothstep(-0.05, -0.08, UV2.x);
	vec3 col = skin.rgb * 0.84;               // as the body's skin (avatar_skin)
	vec3 glow_add = vec3(0.0);

	// ---- blush and mouth (under everything)
	vec2 bq = (vec2(abs(p.x), p.y) - vec2(0.072, 0.108)) / vec2(0.026, 0.011);
	col = mix(col, blush_color.rgb, blush * (1.0 - 0.7 * masculine) * 0.55 * front * (1.0 - smoothstep(0.2, 1.0, length(bq))));
	float mx = p.x / 0.017;
	float smile_y = 0.074 + 0.0035 * mx * mx - 0.004 * angry * (1.0 - mx * mx);
	float mouth_d = abs(p.y - smile_y) - 0.0016;
	mouth_d = max(mouth_d, abs(p.x) - 0.017);
	float open_d = length(vec2(p.x / 0.013, (p.y - 0.071) / max(0.011 * mouth_open, 0.0005))) - 1.0;
	col = mix(col, lips.rgb * 0.75, cov(mouth_d) * front * 0.85);
	if (mouth_open > 0.02) {
		col = mix(col, vec3(0.35, 0.08, 0.1), cov(open_d * 0.01) * front);
	}

	// ---- eyes
	float sx = p.x < 0.0 ? -1.0 : 1.0;        // -x is the character's left eye
	vec3 iris_c = p.x < 0.0 ? eye_l.rgb : eye_r.rgb;
	float w = 0.032, ht = 0.034, hb = 0.026, tilt = 0.0, lash_th = 0.0052;
	if (eye_shape == 1) { w = 0.034; ht = 0.026; hb = 0.019; tilt = 0.14; lash_th = 0.0068; }
	else if (eye_shape == 2) { w = 0.032; ht = 0.032; hb = 0.028; tilt = -0.08; lash_th = 0.0048; }
	vec2 c = vec2(0.054, 0.146);
	vec2 q = (vec2(abs(p.x), p.y) - c) / eye_size;   // +q.x points to the outer corner
	q = vec2(q.x * cos(tilt) - q.y * sin(tilt), q.x * sin(tilt) + q.y * cos(tilt));
	float u = clamp(q.x / w, -1.0, 1.0);
	float arc = sqrt(max(1.0 - u * u, 0.0));
	// The upper lid flattens and dips toward the outer corner.
	float top = ht * arc * (1.0 - 0.22 * smoothstep(0.2, 1.0, u)) ;
	float lid = mix(top, -hb * 0.55 * arc, blink);
	float bottom = -hb * arc;
	float in_x = abs(q.x) - w;
	float sclera_d = max(max(q.y - lid, bottom - q.y), in_x);
	float sclera = cov(sclera_d) * front;
	// iris
	vec2 ic = vec2(-0.003 + look.x * 0.01 * sx, -0.005 + look.y * 0.008);
	vec2 ir = vec2(w * 0.64, ht * 0.98);
	vec2 iq = (q - ic) / ir;
	float iris_r = length(iq);
	float iris = cov((iris_r - 1.0) * ir.x) * sclera;
	vec3 iris_col = mix(iris_c * 1.1 + vec3(0.04), iris_c * 0.3, smoothstep(-0.7, 0.55, iq.y));
	iris_col = mix(iris_col, iris_c * 0.25, smoothstep(0.78, 0.98, iris_r));          // dark rim
	float pupil = cov((length(iq / vec2(0.36, 0.5)) - 1.0) * ir.x * 0.4);
	iris_col = mix(iris_col, iris_c * 0.12, pupil);
	vec3 white = mix(vec3(0.9, 0.89, 0.88), vec3(0.62, 0.6, 0.66), smoothstep(-0.2, 1.0, (q.y - bottom) / max(lid - bottom, 1e-4)) * 0.6);
	vec3 eye_col = mix(white, iris_col, iris);
	float hl1 = cov(length(q - ic - vec2(-0.012, 0.016)) - 0.0075 * eye_size) * iris;
	float hl2 = cov(length(q - ic - vec2(0.009, -0.014)) - 0.0035 * eye_size) * iris;
	eye_col = mix(eye_col, vec3(1.0), max(hl1, hl2 * 0.9));
	col = mix(col, eye_col, sclera);
	glow_add += eye_col * sclera * 0.06 + vec3(1.0) * max(hl1, hl2) * 0.25;
	// upper lash line (follows the lid), thicker at the outer half, with a flick
	float lash_y = q.y - lid;
	float th = lash_th * (0.75 + 0.6 * smoothstep(-0.4, 1.0, u)) * (1.0 - 0.3 * blink) * (1.0 - 0.35 * masculine);
	float lash_d = max(max(-lash_y + 0.0012, lash_y - th), abs(q.x) - w * 1.04);
	vec2 fq = q - vec2(w * 0.98, lid * 0.2 + 0.002);
	float flick_d = max(abs(fq.y + fq.x * (eye_shape == 1 ? -0.35 : 0.25)) - 0.0035 * (1.0 - fq.x / 0.016), max(-fq.x, fq.x - 0.016));
	float lashes = max(cov(lash_d), cov(flick_d) * (1.0 - blink * 0.5) * (1.0 - masculine)) * front;
	// lower lash on the outer half
	float low_d = max(abs(q.y - bottom + 0.0005) - 0.0013, max(0.25 * w - q.x, q.x - w * 0.95));
	lashes = max(lashes, cov(low_d) * front * 0.7 * (1.0 - blink));
	col = mix(col, lash.rgb, lashes);
	// brows
	vec2 bq2 = vec2(abs(p.x), p.y) - vec2(0.055, 0.146 + 0.034 * eye_size + 0.026);
	float bx = bq2.x / 0.037;
	float brow_y = 0.006 * (1.0 - bx * bx) * (1.0 - 0.6 * masculine) - angry * 0.012 * (0.6 - bx)
		+ (eye_shape == 1 ? 0.004 * bx : 0.0) - masculine * 0.003 * bx;
	float bth = (0.0034 + 0.0016 * masculine) * (1.0 - 0.6 * smoothstep(0.3, 1.0, abs(bx)));
	float brow_d = max(abs(bq2.y - brow_y) - bth, abs(bq2.x) - 0.037);
	col = mix(col, brow.rgb, cov(brow_d) * front);

	ALBEDO = col;
	ROUGHNESS = mix(0.6, 0.25, sclera);       // wet eyes catch the light
	SPECULAR = mix(0.32, 0.6, sclera);
	RIM = 0.18;
	RIM_TINT = 0.5;
	BACKLIGHT = skin.rgb * vec3(0.32, 0.12, 0.08) * (1.0 - sclera);
	EMISSION = glow_add + fx_emission(clamp(dot(NORMAL, VIEW), 0.0, 1.0), fx_y);
}
