shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// The picture of everything already drawn this frame: sky, stars, drones.
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;

// Sizes are in the quad's own UV space: its edge is at radius 0.5.
uniform float lens_strength : hint_range(0.0, 0.2) = 0.06;
uniform float twist : hint_range(-0.2, 0.2) = 0.03;
uniform float lens_fade_start : hint_range(0.0, 0.5) = 0.25;
uniform float horizon_radius : hint_range(0.0, 0.5) = 0.1;
uniform float shadow_softness : hint_range(0.0, 0.3) = 0.08;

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
	mat2 uv_to_screen = mat2(dFdx(SCREEN_UV), dFdy(SCREEN_UV)) * inverse(mat2(dFdx(UV), dFdy(UV)));

	if (r > 0.5) {
		discard;
	}

	float fade = 1.0 - smoothstep(lens_fade_start, 0.5, r);
	float safe_r = max(r, 0.01);

	// Gravity: each pixel shows light that really came from closer to the centre.
	float source_r = r - (lens_strength / safe_r) * fade;

	// Spin: a rotating black hole drags space around with it.
	float angle = twist * fade / safe_r;
	vec2 dir = from_center / safe_r;
	vec2 swirled = vec2(dir.x * cos(angle) - dir.y * sin(angle), dir.x * sin(angle) + dir.y * cos(angle));

	vec2 source = swirled * source_r;
	vec3 behind = texture(screen_texture, SCREEN_UV + uv_to_screen * (source - from_center)).rgb;

	// Fade smoothly into the darkness of the event horizon.
	float shadow = smoothstep(horizon_radius, horizon_radius + shadow_softness, r);
	ALBEDO = behind * shadow;
	ALPHA = 1.0;
}