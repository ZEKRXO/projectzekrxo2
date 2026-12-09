// Inverted-hull outline: drawn as a next pass, pushed out along normals.
// Honours the same hide mask and death fade as shaders/char.gdshader.
shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;

uniform vec4 outline_color : source_color = vec4(0.09, 0.08, 0.12, 1.0);
uniform float thickness = 0.012;
uniform int hide_mask = 0;
uniform float use_regions = 0.0;
uniform float fade = 0.0;
uniform float fade_height = 2.4;

varying float region;
varying float world_y;

void vertex() {
	region = floor(COLOR.r * 16.0);
	// Keep outlines roughly constant on screen: thicker further away, capped.
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	world_y = world.y - NODE_POSITION_WORLD.y;
	float dist = length(CAMERA_POSITION_WORLD - world.xyz);
	VERTEX += NORMAL * thickness * clamp(dist * 0.12, 0.6, 2.5);
}

void fragment() {
	if (use_regions > 0.5) {
		int id = int(region + 0.5);
		if (id < 16 && ((hide_mask >> id) & 1) == 1) {
			discard;
		}
	}
	if (fade > 0.0 && world_y < fade * fade_height - 0.2) {
		discard;
	}
	ALBEDO = outline_color.rgb;
}
