shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 beam_color : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 5.0) = 1.5;
// Where the bulge is along the beam: 0 = at the drone, 1 = at the cube, negative = no bulge.
uniform float pulse = -1.0;
uniform float pulse_width : hint_range(0.01, 0.5) = 0.08;
uniform float pulse_bulge : hint_range(0.0, 10.0) = 2.5;
// How much of the beam is drawn, growing out from the drone: 0 = none, 1 = all the way to the cube.
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
// Lightning: how far the beam jumps sideways, how many kinks it has, and how often it re-forms.
uniform float jitter_amount : hint_range(0.0, 0.5) = 0.05;
uniform float kinks : hint_range(1.0, 40.0) = 10.0;
uniform float crackle_rate : hint_range(0.0, 60.0) = 18.0;
// Set per drone, so every bolt has its own shape.
uniform float seed = 0.0;
// How much of the beam's far end fades out: 0 = none. Beams into the black hole use this to vanish into its shadow.
uniform float end_fade : hint_range(0.0, 1.0) = 0.0;

varying float along;
varying float bulge;

float hash11(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

// Random sideways offsets at each kink, joined by straight lines: a jagged, lightning-like path.
float jagged(float x, float offset) {
	float i = floor(x);
	return mix(hash11(i + offset), hash11(i + 1.0 + offset), fract(x)) * 2.0 - 1.0;
}

void vertex() {
	// The cylinder runs from y = -0.5 (drone end) to y = 0.5 (cube end).
	along = VERTEX.y + 0.5;
	// Squared by multiplying, not pow(): pow() of a negative number is undefined in GLSL. NVIDIA happens to
	// get it right, but AMD returns NaN, which collapsed the beam between the drone and the pulse.
	float from_pulse = (along - pulse) / pulse_width;
	bulge = pulse < 0.0 ? 0.0 : exp(-from_pulse * from_pulse);
	VERTEX.xz *= 1.0 + bulge * pulse_bulge;

	// A new random bolt shape several times a second. Both ends stay pinned to the drone and the cube.
	float frame = floor(TIME * crackle_rate) + seed * 31.7;
	float pin = sin(along * PI);
	VERTEX.x += jagged(along * kinks, frame * 7.13) * jitter_amount * pin;
	VERTEX.z += jagged(along * kinks, frame * 3.71 + 50.0) * jitter_amount * pin;
}

void fragment() {
	// Only the part of the beam that has grown out so far, with a soft leading tip.
	if (along > reveal) {
		discard;
	}
	float tip = 1.0 - smoothstep(reveal - 0.05, reveal, along);
	float core = abs(dot(NORMAL, VIEW));
	float flicker = 0.8 + 0.2 * hash11(floor(TIME * crackle_rate) + seed);
	float fade_out = end_fade > 0.0 ? 1.0 - smoothstep(1.0 - end_fade, 1.0, along) : 1.0;
	ALBEDO = beam_color.rgb * intensity * (0.4 + 0.6 * core) * (1.0 + bulge * 2.0) * flicker * tip * fade_out;
}