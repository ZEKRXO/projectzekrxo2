// Garments and cosmetics on the avatars, lit like the rest of the world (no
// cartoon bands or outlines): woven cloth, leather, metal, fur, rubber soles
// and gems, each with its own fine detail map.
//
// Vertex colour, written by tools/blender/outfit.py:
//   R = (piece id + 0.5) / 32   which garment piece this is (GameData.GARMENT_PIECES)
//   G = baked ambient occlusion
//   B = 1 on trim (beads, rims, straps), 0 on the piece itself
// pal[id] / pal_trim[id] hold the piece's colour (linear) and, in alpha,
// (material kind + 0.1) / 8: 0 cloth, 1 leather, 2 metal, 3 fur, 4 rubber, 5 gem.
// UVs are in metres, so detail is the same size on every piece.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/avatar_fx.gdshaderinc"

uniform vec4 pal[32];
uniform vec4 pal_trim[32];
// Pieces a cosmetic covers (bit = piece id): the base outfit hides them.
instance uniform int hide_pieces = 0;

uniform sampler2D tex_cloth : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_leather : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_metal : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_strand : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

varying flat int v_piece;
varying float v_trim;
varying float v_ao;

void vertex() {
	v_piece = clamp(int(COLOR.r * 32.0), 0, 31);
	v_trim = COLOR.b;
	v_ao = COLOR.g;
	FX_VERTEX
}

void fragment() {
	if (((hide_pieces >> v_piece) & 1) == 1 || fx_cut(fx_y, fx_p)) {
		discard;
	}
	vec4 pc = v_trim > 0.5 ? pal_trim[v_piece] : pal[v_piece];
	int kind = int(pc.a * 8.0);
	// Every map is read every time (no texture reads in branches), then picked.
	vec4 cloth = texture(tex_cloth, UV / 0.09);
	vec4 leather = texture(tex_leather, UV / 0.1);
	vec4 metal = texture(tex_metal, UV / 0.2);
	vec4 strand = texture(tex_strand, UV / 0.05);
	float wear = texture(tex_cloth, UV / 0.8).a;          // broad mottling: a lived-in garment

	vec3 base = pc.rgb;
	vec4 d = cloth;
	float rough = 0.9;
	float spec = 0.32;
	float metallic = 0.0;
	float depth = 1.0;
	float rim = 0.3;
	float shine = 0.0;
	if (kind == 0) {            // woven cloth: soft fuzz at grazing angles
		base *= mix(0.84, 1.1, cloth.a) * mix(0.9, 1.06, wear);
	} else if (kind == 1) {     // leather: pebbled, worn spots a little shinier
		d = leather;
		base *= mix(0.78, 1.12, leather.a) * mix(0.88, 1.08, wear);
		rough = mix(0.74, 0.5, leather.a * wear);
		spec = 0.45;
		depth = 0.9;
		rim = 0.0;
	} else if (kind == 2) {     // metal: brushed, faint smudges
		d = metal;
		base *= mix(0.9, 1.05, metal.a);
		metallic = 1.0;
		rough = mix(0.26, 0.46, metal.a);
		spec = 0.5;
		depth = 0.55;
		rim = 0.0;
	} else if (kind == 3) {     // fur: strands, deep fuzz
		d = strand;
		base *= mix(0.66, 1.16, strand.a);
		rough = 1.0;
		spec = 0.2;
		depth = 1.5;
		rim = 0.75;
	} else if (kind == 4) {     // rubbery soles and wraps
		d = leather;
		base *= mix(0.9, 1.04, leather.a);
		rough = 0.86;
		spec = 0.3;
		depth = 0.4;
		rim = 0.0;
	} else {                    // gems
		d = vec4(0.5, 0.5, 1.0, 0.5);
		rough = 0.1;
		spec = 0.9;
		depth = 0.0;
		rim = 0.0;
		shine = 0.25;
	}
	ALBEDO = base;
	NORMAL_MAP = d.rgb;
	NORMAL_MAP_DEPTH = depth;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metallic;
	RIM = rim;
	RIM_TINT = 0.65;
	// Baked per vertex, so keep it soft: deep folds darken, nothing goes black.
	AO = mix(0.22, 1.0, v_ao);
	AO_LIGHT_AFFECT = 0.15;
	EMISSION = base * shine + fx_emission(clamp(dot(NORMAL, VIEW), 0.0, 1.0), fx_y);
}
