// Characters: skin, cloth, hair and armour on the skinned avatars.
// - Body skin carries a region id in vertex colour red; hide_mask bits hide
//   the skin an outfit covers.
// - Hair uses UV (head space x + 0.5, 1 - y) for a two-tone gradient and a
//   broken sheen band.
// - flash (hit), glow (charging an Art) and fade (death) are driven per avatar.
shader_type spatial;
render_mode specular_disabled;

#include "res://shaders/toon_light.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 albedo2 : source_color = vec4(1.0);
uniform float gradient = 0.0;          // hair: mix toward albedo2 down the hair
uniform float grad_top = 0.24;
uniform float grad_bottom = -0.2;
uniform float sheen = 0.0;             // hair: angel-ring highlight
uniform float sheen_y = 0.29;
uniform float metal = 0.0;             // armour: brighter specular-ish band
uniform vec4 rim_color : source_color = vec4(1.0, 0.97, 0.92, 1.0);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.22;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float flash = 0.0;
uniform vec4 glow_color : source_color = vec4(0.42, 0.88, 0.82, 1.0);
uniform float glow = 0.0;
uniform int hide_mask = 0;
uniform float use_regions = 0.0;
uniform float fade = 0.0;              // death: dissolve from the feet up
uniform float fade_height = 2.4;       // how tall the body is, for the dissolve
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float use_tex = 0.0;           // 1: colour from albedo_tex (palette-textured models)

varying float region;
varying float world_y;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	region = floor(COLOR.r * 16.0);
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - NODE_POSITION_WORLD.y;
}

void fragment() {
	if (use_regions > 0.5) {
		int id = int(region + 0.5);
		if (id < 16 && ((hide_mask >> id) & 1) == 1) {
			discard;
		}
	}
	if (fade > 0.0) {
		float n = hash(floor(UV * 60.0 + vec2(world_y * 13.0)));
		if (world_y < fade * fade_height - 0.2 + n * 0.25) {
			discard;
		}
	}
	vec3 col = albedo.rgb;
	if (use_tex > 0.5) {
		col *= texture(albedo_tex, UV).rgb;
	}
	if (gradient > 0.0) {
		col = mix(col, albedo2.rgb, gradient * smoothstep(grad_top, grad_bottom, 1.0 - UV.y));
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(clamp(1.0 - ndv, 0.0, 1.0), 4.0);
	EMISSION = emission.rgb + rim_color.rgb * col * rim * rim_strength + vec3(flash);
	if (sheen > 0.0) {
		float band = 1.0 - smoothstep(0.0, 0.018, abs(1.0 - UV.y - sheen_y - (1.0 - ndv) * 0.015));
		float streak = 0.55 + 0.45 * sin((UV.x - 0.5) * 150.0 + UV2.x * 90.0);
		EMISSION += mix(col, vec3(1.0), 0.55) * band * streak * smoothstep(0.25, 0.7, ndv) * sheen;
	}
	if (metal > 0.0) {
		float s = smoothstep(0.55, 0.75, ndv) * (1.0 - smoothstep(0.9, 1.0, ndv));
		EMISSION += col * s * metal * 0.35;
	}
	if (glow > 0.0) {
		EMISSION += glow_color.rgb * glow * (0.25 + 1.4 * rim);
	}
	if (fade > 0.0) {
		float edge = smoothstep(0.12, 0.0, abs(world_y - (fade * fade_height - 0.2)));
		EMISSION += vec3(0.75, 0.92, 1.0) * edge * 3.0;
	}
}
