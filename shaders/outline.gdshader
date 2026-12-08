// Inverted-hull outline: drawn as a next pass, pushed out along normals.
shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;

uniform vec4 outline_color : source_color = vec4(0.09, 0.08, 0.12, 1.0);
uniform float thickness = 0.012;

void vertex() {
	// Keep outlines roughly constant on screen: thicker further away, capped.
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float dist = length(CAMERA_POSITION_WORLD - world.xyz);
	VERTEX += NORMAL * thickness * clamp(dist * 0.12, 0.6, 2.5);
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
