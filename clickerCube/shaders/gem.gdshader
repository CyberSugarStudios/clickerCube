shader_type spatial;
// Ruby, Emerald and Diamond Cubes. The middle of each face is a little see-through and the edges are solid,
// and each face is split into fake cut facets that tilt their own way, so the cube glints as it turns.
render_mode blend_mix, depth_draw_always, cull_back;

uniform vec3 gem_color : source_color = vec3(0.85, 0.04, 0.1);
// How see-through the middle of each face is: 0 = solid, 1 = almost invisible.
uniform float clarity : hint_range(0.0, 1.0) = 0.3;
// How many facets run across each face, and how far each one tilts (more looks like a deeper cut).
uniform float facet_count : hint_range(1.0, 8.0) = 3.0;
uniform float facet_tilt : hint_range(0.0, 1.0) = 0.35;
// Glints: bright flashes on facets that face the camera. Amount is the share of facets that can glint.
uniform float glint_strength : hint_range(0.0, 4.0) = 1.5;
uniform float glint_amount : hint_range(0.0, 1.0) = 0.35;
uniform float glint_twinkle_speed : hint_range(0.0, 10.0) = 2.5;
// A soft light from inside the gem, so it reads against dark space.
uniform float inner_glow : hint_range(0.0, 2.0) = 0.4;
// How quickly the faces turn solid toward their edges.
uniform float edge_sharpness : hint_range(0.5, 8.0) = 3.0;

varying vec3 local_pos;
varying vec3 local_normal;

// The same cheap pseudo-random number as the sky: 0 to 1, always the same for the same input.
float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	// Which facet this point is on: a grid across its face. The face's direction is added so that
	// facets on different faces never share a random tilt.
	vec3 face = round(local_normal);
	vec3 cell = floor((local_pos + 0.5) * facet_count) + face * 17.0;

	// A random tilt for the facet, kept flat along the face so it only leans, then back into view space.
	vec3 tilt = vec3(hash13(cell), hash13(cell + 11.0), hash13(cell + 23.0)) * 2.0 - 1.0;
	tilt -= local_normal * dot(tilt, local_normal);
	vec3 facet_normal = normalize(local_normal + tilt * facet_tilt);
	vec3 view_normal = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * facet_normal, 0.0)).xyz);
	NORMAL = view_normal;

	// 1 where the facet faces the camera, 0 at a glancing angle. Both are clamped to 0..1 before any
	// pow(), which is undefined below zero (on AMD it returns NaN and the pixel breaks).
	float facing = clamp(dot(view_normal, VIEW), 0.0, 1.0);
	float edge = pow(max(1.0 - facing, 0.0001), edge_sharpness);

	// Only some facets can glint; each one twinkles on its own beat.
	float can_glint = step(1.0 - glint_amount, hash13(cell + 41.0));
	float twinkle = 0.6 + 0.4 * sin(TIME * glint_twinkle_speed + hash13(cell + 59.0) * 6.2832);
	float glint = pow(facing, 40.0) * can_glint * twinkle;

	ALBEDO = gem_color;
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	ALPHA = mix(1.0 - clarity, 1.0, edge);
	EMISSION = gem_color * inner_glow * (0.5 + edge) + vec3(glint * glint_strength);
}
