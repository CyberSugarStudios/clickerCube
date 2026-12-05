// Shared by accretion_disk_far and accretion_disk_near so both halves always match.
// Tune the disk here: these defaults apply to both halves.

// Sizes are in the plane's own UV space: its edge is at radius 0.5.
uniform float inner_radius : hint_range(0.0, 0.5) = 0.115;
uniform float outer_radius : hint_range(0.0, 0.5) = 0.413;
uniform float squareness : hint_range(0.0, 1.0) = 1.0;
uniform vec4 hot_color : source_color = vec4(1.0, 0.92, 0.8, 1.0);
uniform vec4 cool_color : source_color = vec4(0.9, 0.35, 0.08, 1.0);
uniform float brightness : hint_range(0.0, 8.0) = 2.5;
uniform float spin_speed : hint_range(-4.0, 4.0) = 0.8;
uniform float streak_scale : hint_range(1.0, 20.0) = 1.0;

// A cheap pseudo-random number (0 to 1) for any 2D point.
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Smooth random values between grid points.
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Noise around a ring, turned by `turn`. Sampling on a circle avoids a seam where the angle wraps.
float ring_noise(float angle, float t, float turn, float scale, float offset) {
	vec2 point = vec2(cos(angle + turn), sin(angle + turn)) * (2.0 + t * streak_scale);
	return noise2(point * scale + offset);
}

// The disk's light at one point on the plane. Black outside the disk.
vec3 disk_light(vec2 uv, float time) {
	vec2 p = uv - vec2(0.5);

	// Round distance makes circles; square distance makes squares lined up with the cube's faces.
	float round_dist = length(p);
	float square_dist = max(abs(p.x), abs(p.y));

	// Square near the cube, turning round towards the outer edge.
	float outward = smoothstep(inner_radius, outer_radius, round_dist);
	float shaped_dist = mix(square_dist, round_dist, outward);
	float d = mix(round_dist, shaped_dist, squareness);

	if (d < inner_radius || d > outer_radius) {
		return vec3(0.0);
	}
	float t = (d - inner_radius) / (outer_radius - inner_radius);
	float angle = atan(p.y, p.x);

	// Two layers of gas orbiting at different speeds give the disk depth.
	float gas = ring_noise(angle, t, time * spin_speed, 1.5, 0.0) * 0.6;
	gas += ring_noise(angle, t, time * spin_speed * 1.7, 3.7, 11.0) * 0.4;

	float fade = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.55, 1.0, t));
	vec3 color = mix(hot_color.rgb, cool_color.rgb, t);
	return color * gas * fade * brightness * (1.2 - t * 0.7);
}