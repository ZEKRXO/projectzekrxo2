// Dithers away whatever comes right up to the camera (a trunk or branch the
// camera swings past), instead of filling the screen with it. Use
// NEAR_FADE as the first line of fragment().
uniform float near_fade_start = 1.0;
uniform float near_fade_end = 3.2;

#define NEAR_FADE { float nf_d = length(VERTEX); if (nf_d < near_fade_end) { float nf_t = smoothstep(near_fade_start, near_fade_end, nf_d); float nf_n = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))); if (nf_t < nf_n) { discard; } } }
