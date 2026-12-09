// Per-character effects shared by the avatar shaders (garments, skin, hair,
// face): the hit flash, the glow of a charging Art and the death dissolve
// from the feet up. They are instance uniforms, so every character can share
// one material per look and still flash on its own (Avatar._update_fx sets
// them on each visible part).
instance uniform float flash = 0.0;
instance uniform float glow = 0.0;
instance uniform vec4 glow_color : source_color = vec4(0.42, 0.88, 0.82, 1.0);
instance uniform float fade = 0.0;
uniform float fade_height = 2.4;       // how tall the body is, for the dissolve

varying float fx_y;                    // height above the character's feet
varying vec3 fx_p;                     // position in the model, for the dissolve's grain

float fx_hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

// Put FX_VERTEX in vertex().
#define FX_VERTEX fx_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - NODE_POSITION_WORLD.y; fx_p = VERTEX;

// True where the dissolve has already taken this point (discard it): call as
// fx_cut(fx_y, fx_p) from fragment().
bool fx_cut(float y, vec3 p) {
	if (fade <= 0.0) {
		return false;
	}
	float n = fx_hash(floor(p.xz * 55.0 + vec2(y * 13.0)));
	return y < fade * fade_height - 0.2 + n * 0.25;
}

// Light added on top: flash, Art glow (strongest at the silhouette) and the
// bright edge of the dissolve. Call as fx_emission(dot(NORMAL, VIEW), fx_y).
vec3 fx_emission(float ndv, float y) {
	float rim = pow(clamp(1.0 - ndv, 0.0, 1.0), 4.0);
	vec3 e = vec3(flash);
	if (glow > 0.0) {
		e += glow_color.rgb * glow * (0.25 + 1.4 * rim);
	}
	if (fade > 0.0) {
		float edge = smoothstep(0.12, 0.0, abs(y - (fade * fade_height - 0.2)));
		e += vec3(0.75, 0.92, 1.0) * edge * 3.0;
	}
	return e;
}
