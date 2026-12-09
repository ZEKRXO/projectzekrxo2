// A daylight sky for the floating floor: deep blue overhead fading to a pale,
// hazy horizon (Rayleigh-like), a bright halo round the sun (Mie forward
// scattering) and a small sun disk that blooms; fair-weather cumulus lit
// from the sun's side with grey, sky-tinted undersides and silver edges,
// plus thin high cirrus. Below the horizon the haze over the cloud sea.
// No TIME: the clouds drift through the `drift` uniform and the sky's
// light is updated incrementally.
shader_type sky;

uniform vec4 zenith : source_color = vec4(0.17, 0.38, 0.78, 1.0);
uniform vec4 horizon : source_color = vec4(0.66, 0.78, 0.92, 1.0);
uniform vec4 below : source_color = vec4(0.8, 0.86, 0.94, 1.0);
uniform vec4 ground_bounce : source_color = vec4(0.3, 0.34, 0.28, 1.0);
uniform float sky_energy = 1.0;
uniform sampler2D cloud_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D detail_noise : repeat_enable, filter_linear_mipmap;
uniform float coverage = 0.5;
uniform float cloud_scale = 0.15;
// Slow wind drift, moved from Ambience (the sky updates incrementally).
uniform vec2 drift = vec2(0.0);

float hg(float mu, float g) {
	float g2 = g * g;
	return (1.0 - g2) / (12.566 * pow(max(1.0 + g2 - 2.0 * g * mu, 1e-4), 1.5));
}

float cloud_density(vec2 uv) {
	float n = texture(cloud_noise, uv).r;
	float d = texture(detail_noise, uv * 3.7 + vec2(0.31, 0.77)).r;
	float e = texture(detail_noise, uv * 9.3 + vec2(0.71, 0.13)).r;
	// big shapes, then billows, then wispy erosion at the edges
	return n * 0.74 + d * 0.2 + (e - 0.5) * 0.12;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 sun = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : vec3(0.0, 1.0, 0.0);
	vec3 sun_col = LIGHT0_ENABLED ? LIGHT0_COLOR : vec3(1.0);
	float mu = dot(d, sun);
	float hu = clamp(h, 0.0, 1.0);

	// Sky gradient: optical depth grows toward the horizon.
	float t = pow(1.0 - hu, 4.0);
	vec3 col = mix(zenith.rgb, horizon.rgb, t);
	// Rayleigh phase: a little brighter towards and away from the sun.
	col *= 0.9 + 0.18 * (1.0 + mu * mu);
	// Warm forward scatter near the sun, strongest low down.
	col += vec3(1.0, 0.86, 0.66) * hg(mu, 0.72) * 0.11 * (0.35 + 0.65 * t);
	col += vec3(1.0, 0.92, 0.8) * hg(mu, 0.95) * 0.006;
	// Below the horizon: the haze over the cloud sea.
	col = mix(col, below.rgb, smoothstep(0.0, -0.06, h));

	if (h > 0.0) {
		// Cumulus on a flat layer far above.
		vec2 uv = d.xz / (h + 0.035) * cloud_scale + drift;
		float dens = cloud_density(uv);
		float cov = mix(0.62, 0.44, coverage);
		float c = smoothstep(cov, cov + 0.1, dens);
		// Toward the sun the cloud thickens: self-shadow from one step along it.
		vec2 sun_step = normalize(sun.xz + vec2(1e-4)) * 0.012;
		float dens_s = cloud_density(uv + sun_step);
		float lit = clamp(1.0 - (dens_s - dens) * 6.0, 0.25, 1.25);
		float thick = smoothstep(cov, cov + 0.35, dens);
		vec3 base = mix(horizon.rgb * 0.95, zenith.rgb * 0.55 + vec3(0.32), 0.35) * 0.85;
		vec3 top = sun_col * 1.05;
		vec3 cloud = mix(base, top, clamp(lit * (1.0 - thick * 0.55), 0.0, 1.0));
		cloud += sun_col * hg(mu, 0.6) * 0.5 * (1.0 - thick) * c;     // silver lining
		// Far clouds sink into the horizon haze.
		float fade = smoothstep(0.0, 0.18, h);
		col = mix(col, cloud, c * fade * 0.95);
		// Thin cirrus higher up.
		vec2 uv2 = d.xz / (h + 0.08) * 0.09 + drift * 0.6;
		float ci = texture(detail_noise, vec2(uv2.x * 0.6, uv2.y * 2.4) + vec2(0.5, 0.2)).r;
		ci = smoothstep(0.58, 0.82, ci) * smoothstep(0.05, 0.35, h) * (1.0 - c);
		col = mix(col, vec3(0.94, 0.96, 1.0) * (0.9 + 0.2 * mu), ci * 0.28);
	}

	if (AT_CUBEMAP_PASS && h < 0.0) {
		// The light that reaches the floor from below is the ground's
		// bounce, not the bright cloud sea.
		col = mix(horizon.rgb * 0.7, ground_bounce.rgb, smoothstep(0.0, -0.3, h));
	}
	// The sun's disk (HDR, so it blooms) with a little limb darkening.
	float disk = smoothstep(0.99993, 0.99996, mu);
	if (!AT_CUBEMAP_PASS) {
		col += sun_col * disk * 28.0 * (0.75 + 0.25 * smoothstep(0.99993, 0.99999, mu));
	}
	COLOR = col * sky_energy;
}
