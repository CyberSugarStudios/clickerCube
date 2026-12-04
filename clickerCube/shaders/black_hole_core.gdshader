shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled;

uniform vec4 edge_color : source_color = vec4(1.0, 0.55, 0.2, 1.0);
uniform float edge_width : hint_range(0.0, 0.5) = 0.08;
uniform float edge_intensity : hint_range(0.0, 10.0) = 3.0;
uniform float rim_intensity : hint_range(0.0, 5.0) = 0.6;
uniform float pulse_speed : hint_range(0.0, 10.0) = 1.5;

// The vertex position in the cube model's own space, passed from vertex() to fragment().
varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	// The cube model spans -0.5 to 0.5, so doubling gives 0 at the centre and 1 on a face.
	vec3 a = abs(local_pos) * 2.0;
	// On a face, one coordinate is 1. Near an edge, a second coordinate is also close to 1.
	float second = a.x + a.y + a.z - max(a.x, max(a.y, a.z)) - min(a.x, min(a.y, a.z));
	float edge = smoothstep(1.0 - edge_width, 1.0, second);

	// A faint glow where the surface turns away from the camera.
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * rim_intensity;

	float pulse = 0.85 + 0.15 * sin(TIME * pulse_speed);
	ALBEDO = edge_color.rgb * (edge * edge_intensity + rim) * pulse;
	ALPHA = 1.0;
}