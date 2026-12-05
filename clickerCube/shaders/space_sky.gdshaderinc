// Shared by space_sky (the background) and black_hole (which shows the same sky, bent).
// Tune the sky here, so the background and the black hole always match.

// Colours
uniform vec3 space_color : source_color = vec3(0.004, 0.004, 0.012);
uniform vec3 nebula_color_a : source_color = vec3(0.35, 0.05, 0.45);
uniform vec3 nebula_color_b : source_color = vec3(0.05, 0.25, 0.55);
uniform float nebula_strength : hint_range(0.0, 2.0) = 0.6;
uniform float nebula_scale : hint_range(0.5, 8.0) = 2.0;

// Stars
uniform float star_density : hint_range(20.0, 600.0) = 150.0;
uniform float star_amount : hint_range(0.0, 0.3) = 0.06;
uniform float star_brightness : hint_range(0.0, 6.0) = 3.0;

// A cheap pseudo-random number (0 to 1) for any 3D point. Same input always gives the same output.
float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

// Smooth random values between grid points: the building block for clouds.
float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = hash13(i + vec3(0.0, 0.0, 0.0));
	float b = hash13(i + vec3(1.0, 0.0, 0.0));
	float c = hash13(i + vec3(0.0, 1.0, 0.0));
	float d = hash13(i + vec3(1.0, 1.0, 0.0));
	float e = hash13(i + vec3(0.0, 0.0, 1.0));
	float g = hash13(i + vec3(1.0, 0.0, 1.0));
	float h = hash13(i + vec3(0.0, 1.0, 1.0));
	float k = hash13(i + vec3(1.0, 1.0, 1.0));
	float bottom = mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
	float top = mix(mix(e, g, u.x), mix(h, k, u.x), u.y);
	return mix(bottom, top, u.z);
}

// Several layers of noise, each smaller and fainter: big shapes plus fine detail.
float fbm(vec3 p) {
	float total = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 5; i++) {
		total += value_noise(p) * amplitude;
		p *= 2.03;
		amplitude *= 0.5;
	}
	return total;
}

// Splits the sky into cells; a few cells get a star at a random spot inside them.
float star_layer(vec3 dir, float density, float amount) {
	vec3 p = dir * density;
	vec3 cell = floor(p);
	if (hash13(cell) > amount) {
		return 0.0;
	}
	vec3 star_pos = cell + vec3(hash13(cell + 17.0), hash13(cell + 31.0), hash13(cell + 47.0));
	float size = 0.15 + 0.25 * hash13(cell + 5.0);
	float glow = 1.0 - smoothstep(0.0, size, length(p - star_pos));
	return glow * (0.3 + 0.7 * hash13(cell + 9.0));
}

// The colour of space in one direction (already turned into the grid's own space).
vec3 space_color_at(vec3 dir) {
	float clouds = fbm(dir * nebula_scale);
	float detail = fbm(dir * nebula_scale * 3.0 + vec3(7.3));
	float dust = smoothstep(0.45, 0.75, clouds) * (0.6 + 0.4 * detail);
	vec3 nebula = mix(nebula_color_a, nebula_color_b, smoothstep(0.3, 0.7, detail)) * dust * nebula_strength;

	float stars = star_layer(dir, star_density, star_amount);
	stars += star_layer(dir, star_density * 2.5, star_amount * 0.7) * 0.5;
	vec3 star_tint = mix(vec3(0.7, 0.8, 1.0), vec3(1.0, 0.85, 0.7), hash13(floor(dir * star_density)));

	return space_color + nebula + stars * star_brightness * star_tint;
}