shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 beam_color : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 5.0) = 1.5;
// Where the bulge is along the beam: 0 = at the drone, 1 = at the cube, negative = no bulge.
uniform float pulse = -1.0;
uniform float pulse_width : hint_range(0.01, 0.5) = 0.08;
uniform float pulse_bulge : hint_range(0.0, 10.0) = 2.5;

varying float bulge;

void vertex() {
	// The cylinder runs from y = -0.5 (drone end) to y = 0.5 (cube end).
	float along = VERTEX.y + 0.5;
	bulge = pulse < 0.0 ? 0.0 : exp(-pow((along - pulse) / pulse_width, 2.0));
	VERTEX.xz *= 1.0 + bulge * pulse_bulge;
}

void fragment() {
	// Brightest down the middle of the beam, softer at its sides.
	float core = abs(dot(NORMAL, VIEW));
	ALBEDO = beam_color.rgb * intensity * (0.4 + 0.6 * core) * (1.0 + bulge * 2.0);
}