// The accretion disk's gas, used by black_hole.gdshader.
// Distances are in world units, measured from the centre of the core cube.

uniform float inner_radius : hint_range(0.0, 3.0) = 0.58;
uniform float outer_radius : hint_range(0.0, 3.0) = 1.2;
uniform float squareness : hint_range(0.0, 1.0) = 1.0;
uniform vec4 hot_color : source_color = vec4(1.0, 0.78, 0.5, 1.0);
uniform vec4 cool_color : source_color = vec4(0.75, 0.25, 0.06, 1.0);
uniform float brightness : hint_range(0.0, 8.0) = 2.4;
uniform float disk_opacity : hint_range(0.0, 2.0) = 0.8;
uniform float spin_speed : hint_range(-4.0, 4.0) = 0.6;
uniform float streak_scale : hint_range(1.0, 20.0) = 3.0;
uniform float band_count : hint_range(0.0, 40.0) = 13.0;
uniform float band_amount : hint_range(0.0, 1.0) = 0.3;
uniform float gas_contrast : hint_range(0.5, 4.0) = 1.5;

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

// Light (rgb) and opacity (a) of the gas at one point on the disk's plane.
vec4 disk_sample(vec2 q, float time) {
	// Square near the cube, turning round towards the outer edge.
	float round_dist = length(q);
	float square_dist = max(abs(q.x), abs(q.y));
	float outward = smoothstep(inner_radius, outer_radius, round_dist);
	float d = mix(round_dist, mix(square_dist, round_dist, outward), squareness);
	if (d < inner_radius || d > outer_radius) {
		return vec4(0.0);
	}
	float t = (d - inner_radius) / (outer_radius - inner_radius);
	float angle = atan(q.y, q.x);

	// Swirling gas, broken into thin orbiting bands.
	float swirl = ring_noise(angle, t, time * spin_speed, 1.5, 0.0) * 0.6;
	swirl += ring_noise(angle, t, time * spin_speed * 1.7, 3.7, 11.0) * 0.4;
	float bands = 0.5 + 0.5 * sin(t * band_count * 6.2831853 + swirl * 4.0);
	float gas = pow(clamp(mix(swirl, bands, band_amount), 0.0, 1.0), gas_contrast) * 1.8;

	float fade = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.5, 1.0, t));
	float density = gas * fade;
	vec3 color = mix(hot_color.rgb, cool_color.rgb, t);
	float heat = 0.35 + 1.4 * exp(-t * 3.0);
	return vec4(color * density * brightness * heat, clamp(density * disk_opacity, 0.0, 0.95));
}