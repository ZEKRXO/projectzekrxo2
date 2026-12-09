// Monsters and hand-held gear (blades, bows, staves), lit like the world.
// - albedo (or albedo_tex x albedo on palette-textured models), with an
//   optional two-tone gradient down the model (uses UV like the hair did).
// - metal > 0: metallic and smoother (blades, armour bits).
// - flash (hit), glow (charging an Art) and fade (death) are driven per model.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 albedo2 : source_color = vec4(1.0);
uniform float gradient = 0.0;
uniform float grad_top = 0.24;
uniform float grad_bottom = -0.2;
uniform float roughness : hint_range(0.0, 1.0) = 0.78;
uniform float metal = 0.0;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.22;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float flash = 0.0;
uniform vec4 glow_color : source_color = vec4(0.42, 0.88, 0.82, 1.0);
uniform float glow = 0.0;
uniform float fade = 0.0;              // death: dissolve from the feet up
uniform float fade_height = 2.4;       // how tall the model is, for the dissolve
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float use_tex = 0.0;           // 1: colour from albedo_tex (palette-textured models)

varying float world_y;
varying vec3 local_p;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - NODE_POSITION_WORLD.y;
	local_p = VERTEX;
}

void fragment() {
	if (fade > 0.0) {
		float n = hash(floor(local_p.xz * 40.0 + vec2(world_y * 13.0)));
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
	float m = clamp(metal, 0.0, 1.0);
	ALBEDO = col;
	METALLIC = m;
	ROUGHNESS = mix(roughness, 0.3, m);
	SPECULAR = mix(0.4, 0.5, m);
	RIM = rim_strength;
	RIM_TINT = 0.5;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(clamp(1.0 - ndv, 0.0, 1.0), 4.0);
	EMISSION = emission.rgb + vec3(flash);
	if (glow > 0.0) {
		EMISSION += glow_color.rgb * glow * (0.25 + 1.4 * rim);
	}
	if (fade > 0.0) {
		float edge = smoothstep(0.12, 0.0, abs(world_y - (fade * fade_height - 0.2)));
		EMISSION += vec3(0.75, 0.92, 1.0) * edge * 3.0;
	}
}
