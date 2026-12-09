shader_type particles;
// Leaves letting go of one tree's crown: each drifts down swinging from side
// to side on the breeze, lands, lies on the ground a while and shrinks away.
// CUSTOM: x = swing phase, y = age (s), z = age when it landed (0 = falling),
// w = a per-leaf seed the leaf shader turns into its tumble.

uniform float radius = 2.5;              // crown radius (m)
uniform vec3 ground = vec3(0.0);         // ground under the tree: slope x, slope z, height at the trunk
uniform float fall = 0.8;                // sinking speed (m/s)
uniform vec3 wind = vec3(0.3, 0.0, 0.12);
uniform float rest = 9.0;                // seconds a fallen leaf lies before it goes

float rnd(inout uint s) {
	s = s * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	w = (w >> 22u) ^ w;
	return float(w) / 4294967295.0;
}

float ground_at(vec3 p, vec3 trunk) {
	return ground.z + ground.x * (p.x - trunk.x) + ground.y * (p.z - trunk.z);
}

void start() {
	uint s = NUMBER * 2654435761u + RANDOM_SEED * 97u + INDEX * 7919u;
	float a = rnd(s) * 6.2831853;
	float r = sqrt(rnd(s)) * radius;
	float h = (rnd(s) - 0.35) * radius * 0.7;
	vec3 trunk = EMISSION_TRANSFORM[3].xyz;
	TRANSFORM = mat4(vec4(0.01, 0.0, 0.0, 0.0), vec4(0.0, 0.01, 0.0, 0.0), vec4(0.0, 0.0, 0.01, 0.0),
		vec4(trunk + vec3(cos(a) * r, h, sin(a) * r), 1.0));
	VELOCITY = vec3(0.0);
	CUSTOM = vec4(rnd(s), 0.0, 0.0, rnd(s));
}

void process() {
	CUSTOM.y += DELTA;
	float age = CUSTOM.y;
	vec3 trunk = EMISSION_TRANSFORM[3].xyz;
	if (CUSTOM.z <= 0.0) {
		float ph = CUSTOM.x * 6.2831853;
		float swing = sin(age * (1.7 + CUSTOM.w) + ph);
		vec3 side = vec3(cos(ph * 1.3), 0.0, sin(ph * 1.3));
		// A leaf sinks fastest through the bottom of each swing.
		float sink = fall * (0.55 + 0.7 * (1.0 - abs(swing)));
		VELOCITY = wind + side * swing * 0.75 + vec3(0.0, -sink, 0.0);
		float g = ground_at(TRANSFORM[3].xyz, trunk) + 0.025;
		if (TRANSFORM[3].y <= g) {
			CUSTOM.z = age;
			TRANSFORM[3].y = g;
			VELOCITY = vec3(0.0);
		}
	} else {
		VELOCITY = vec3(0.0);
	}
	// Grow in as it lets go; shrink away a while after landing (or at the
	// end of its life if it never landed).
	float s = clamp(age / 0.4, 0.0, 1.0);
	if (CUSTOM.z > 0.0) {
		s *= clamp(1.0 - (age - CUSTOM.z - rest) / 1.5, 0.0, 1.0);
	}
	s *= clamp((LIFETIME - age) / 1.0, 0.0, 1.0);
	TRANSFORM[0].xyz = vec3(s, 0.0, 0.0);
	TRANSFORM[1].xyz = vec3(0.0, s, 0.0);
	TRANSFORM[2].xyz = vec3(0.0, 0.0, s);
}
