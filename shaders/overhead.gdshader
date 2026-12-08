// Billboarded overhead elements: HP bar (mode 0) or Brand diamond (mode 1).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform float fill = 1.0;
instance uniform float mode = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float brand = 0.0;   // 0 clear, 1 aggressor (notch), 2 branded (split)

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 uv = UV;
	if (mode < 0.5) {
		// Slanted bar with a frosted frame.
		float slant = (1.0 - uv.y) * 0.06;
		float x = uv.x - slant;
		float inside = step(0.02, x) * step(x, 0.92) * step(0.18, uv.y) * step(uv.y, 0.82);
		float frame = step(0.0, x) * step(x, 0.94);
		float filled = step(x, 0.02 + 0.9 * fill) * inside;
		vec3 frame_col = vec3(0.95, 0.97, 1.0);
		vec3 bar = mix(vec3(0.95, 0.28, 0.22), tint.rgb, smoothstep(0.2, 0.45, fill));
		vec3 col = mix(vec3(0.1, 0.1, 0.14), bar, filled);
		col = mix(frame_col, col, inside);
		ALBEDO = col;
		ALPHA = frame * (inside > 0.5 ? 0.92 : 0.7);
	} else {
		vec2 p = (uv - 0.5) * 2.0;
		float dia = abs(p.x) + abs(p.y);
		float outer = 1.0 - smoothstep(0.88, 0.94, dia);
		float inner = 1.0 - smoothstep(0.56, 0.62, dia);
		float shape = outer - inner * 0.55;
		if (brand > 0.5 && brand < 1.5) {
			// notch cut into the top-right edge
			shape *= 1.0 - step(0.35, p.x - p.y) * step(0.2, -p.y);
		}
		if (brand > 1.5) {
			// split down the middle
			shape *= step(0.09, abs(p.x));
		}
		ALBEDO = tint.rgb * 1.3;
		ALPHA = clamp(shape, 0.0, 1.0);
	}
}
