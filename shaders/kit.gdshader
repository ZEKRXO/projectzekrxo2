// Textured cel shading for the CC0 kits (houses, bark, rock) and for the
// stonework built in code (walls, towers, bridges): the kit's hand-painted
// texture under the same light bands as everything else. `recolor` swaps
// the texture's hue for another colour (roof tiles). With `world_uv` > 0 the
// texture is projected in world space instead (1 / world_uv metres per
// tile), so plain boxes and cylinders get evenly sized bricks.
shader_type spatial;
render_mode specular_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float use_tex = 1.0;
uniform vec4 recolor_color : source_color = vec4(1.0);
uniform float recolor = 0.0;
uniform float rim_strength = 0.1;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float world_uv = 0.0;

#include "res://shaders/toon_light.gdshaderinc"

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 t = vec3(1.0);
	if (world_uv > 0.0) {
		vec3 w = pow(abs(wnrm), vec3(4.0));
		w /= max(w.x + w.y + w.z, 1e-4);
		vec3 q = wpos * world_uv;
		t = texture(tex, vec2(q.z, -q.y)).rgb * w.x + texture(tex, vec2(q.x, -q.y)).rgb * w.z + texture(tex, q.xz).rgb * w.y;
	} else if (use_tex > 0.5) {
		t = texture(tex, UV).rgb;
	}
	float lum = dot(t, vec3(0.3, 0.59, 0.11));
	t = mix(t, lum * recolor_color.rgb * 2.1, recolor);
	ALBEDO = t * albedo.rgb;
	ROUGHNESS = 1.0;
	float rim = pow(clamp(1.0 - dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = emission.rgb + ALBEDO * rim * rim_strength;
}
