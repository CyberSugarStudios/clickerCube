shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// The picture of everything already drawn this frame: sky, stars, drones.
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;

// Sizes are in the quad's own UV space: its edge is at radius 0.5.
uniform float lens_strength : hint_range(0.0, 0.1) = 0.025;
uniform float lens_fade_start : hint_range(0.0, 0.5) = 0.3;
uniform float horizon_radius : hint_range(0.0, 0.5) = 0.08;
uniform float ring_radius : hint_range(0.0, 0.5) = 0.16;
uniform float ring_width : hint_range(0.001, 0.1) = 0.012;
uniform float ring_intensity : hint_range(0.0, 10.0) = 2.5;
uniform vec4 ring_color : source_color = vec4(1.0, 0.6, 0.25, 1.0);

void vertex() {
	// Billboard: always face the camera, but keep the node's position and scale.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
			INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
			INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz),
			MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 from_center = UV - vec2(0.5);
	float r = length(from_center);

	// How a step across the quad turns into a step across the screen.
	// Measured per pixel, so it works whichever way the screen is oriented.
	mat2 uv_to_screen = mat2(dFdx(SCREEN_UV), dFdy(SCREEN_UV)) * inverse(mat2(dFdx(UV), dFdy(UV)));

	if (r > 0.5) {
		discard;
	}

	// Gravity pushes the image of what's behind outward,
	// so each pixel shows something that is really closer to the centre.
	vec2 dir = from_center / max(r, 0.0001);
	float fade = 1.0 - smoothstep(lens_fade_start, 0.5, r);
	vec2 bend = -dir * (lens_strength / max(r, 0.01)) * fade;
	vec3 behind = texture(screen_texture, SCREEN_UV + uv_to_screen * bend).rgb;

	float ring = exp(-pow((r - ring_radius) / ring_width, 2.0)) * ring_intensity;
	vec3 color = behind + ring_color.rgb * ring;

	ALBEDO = r < horizon_radius ? vec3(0.0) : color;
	ALPHA = 1.0;
}