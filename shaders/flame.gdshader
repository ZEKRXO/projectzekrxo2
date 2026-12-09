shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// A flame on an upright quad that turns to face the camera: a teardrop that
// licks and wavers with scrolling noise, white-gold at the heart and orange
// to red at the edges. Each flame wavers out of step with the others.

uniform vec4 core : source_color = vec4(1.0, 0.86, 0.5, 1.0);
uniform vec4 rim : source_color = vec4(1.0, 0.36, 0.06, 1.0);
uniform float strength = 2.0;
uniform float speed = 1.0;

varying float seed;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 up = MODEL_MATRIX[1].xyz;
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(normalize(up), to_cam));
	vec3 fwd = normalize(cross(side, normalize(up)));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side * length(MODEL_MATRIX[0].xyz), 0.0), vec4(up, 0.0),
		vec4(fwd, 0.0), MODEL_MATRIX[3]);
	seed = hash(MODEL_MATRIX[3].xz) * 50.0;
}

void fragment() {
	float h = 1.0 - UV.y;                          // 0 at the base, 1 at the tip
	float t = TIME * speed + seed;
	float n = noise(vec2(UV.x * 3.0 + seed, UV.y * 2.5 + t * 2.6)) * 0.65
		+ noise(vec2(UV.x * 7.0 - seed, UV.y * 6.0 + t * 4.3)) * 0.35;
	float x = (UV.x - 0.5) * 2.0 + (n - 0.5) * 0.7 * h + sin(t * 3.1 + h * 4.0) * 0.08 * h;
	// Teardrop: rounded at the base, tapering to a point.
	float w = 0.9 * sqrt(clamp(h / 0.22, 0.0, 1.0)) * pow(1.0 - h, 0.85);
	float body = smoothstep(w, w * 0.25, abs(x));
	// Noise eats the upper part into licking tongues.
	body *= smoothstep(0.0, 0.35, n + 0.55 - h * 0.9);
	float heart = smoothstep(w * 0.55, 0.0, abs(x)) * (1.0 - h);
	vec3 col = mix(rim.rgb, core.rgb, clamp(heart * 1.6, 0.0, 1.0));
	ALBEDO = col * body * strength * (0.85 + 0.15 * n);
}
