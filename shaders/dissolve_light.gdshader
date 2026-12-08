// Used on death: the character's parts fade into light from the feet up.
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;

uniform float progress = 0.0;
uniform vec4 color : source_color = vec4(0.85, 0.95, 1.0, 1.0);
varying float wy;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float n = hash(floor(UV * 40.0));
	float a = (1.0 - progress) * step(progress * 1.2, n + 0.1);
	ALBEDO = color.rgb * 1.6 * a;
	ALPHA = a;
}
