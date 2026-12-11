// Shared by space_sky (the background) and black_hole (which shows the same sky, bent).
// Tune the sky here, so the background and the black hole always match.

// Colors
uniform vec3 space_color : source_color = vec3(0.004, 0.004, 0.012);
uniform float nebula_strength : hint_range(0.0, 2.0) = 0.6;
// The nebula uses every color: big regions of the sky each take a different hue,
// and the whole color wheel turns very slowly over time.
uniform float nebula_brightness : hint_range(0.0, 1.0) = 0.55;
uniform float nebula_saturation : hint_range(0.0, 1.0) = 0.85;
// How much of the color wheel the sky shows at once (1 is every color, more repeats them).
uniform float hue_spread : hint_range(0.0, 3.0) = 1.0;
// Seconds for the colors to turn once around the wheel. Use a number that divides 3600 evenly
// (120, 240, 300, 600...): Godot's clock restarts every hour, and other numbers make the colors jump then.
uniform float hue_cycle_seconds : hint_range(60.0, 1200.0) = 300.0;
uniform float nebula_scale : hint_range(0.5, 8.0) = 2.0;

// Stars
uniform float star_density : hint_range(20.0, 600.0) = 150.0;
uniform float star_amount : hint_range(0.0, 0.3) = 0.06;
uniform float star_brightness : hint_range(0.0, 6.0) = 3.0;
// Star colors, roughly in the mix you see on a clear night (the rest are white).
uniform float blue_stars : hint_range(0.0, 1.0) = 0.2;
uniform float yellow_stars : hint_range(0.0, 1.0) = 0.15;
uniform float red_stars : hint_range(0.0, 1.0) = 0.3;
// How much star sizes vary: 0 = all the same, 1 = a few big ones among many small ones.
uniform float star_size_variety : hint_range(0.0, 1.0) = 0.8;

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

// A star's color from a random pick: blue, yellow, orange-red, or white, in the mix set above.
// Built in screen colors, then turned into linear light like the nebula.
vec3 star_color(float pick) {
	vec3 color = vec3(1.0, 0.97, 0.93);
	if (pick < blue_stars) {
		color = vec3(0.55, 0.7, 1.0);
	} else if (pick < blue_stars + yellow_stars) {
		color = vec3(1.0, 0.88, 0.55);
	} else if (pick < blue_stars + yellow_stars + red_stars) {
		color = vec3(1.0, 0.52, 0.3);
	}
	return pow(color, vec3(2.2));
}

// Splits the sky into cells; a few cells get a star at a random spot inside them.
vec3 star_layer(vec3 dir, float density, float amount) {
	vec3 p = dir * density;
	vec3 cell = floor(p);
	if (hash13(cell) > amount) {
		return vec3(0.0);
	}
	vec3 star_pos = cell + vec3(hash13(cell + 17.0), hash13(cell + 31.0), hash13(cell + 47.0));
	// Squaring the random number makes most stars small and only a few big, about as big on average as before.
	float big = hash13(cell + 5.0);
	float size = mix(0.28, 0.12 + 0.5 * big * big, star_size_variety);
	float glow = 1.0 - smoothstep(0.0, size, length(p - star_pos));
	// Bigger stars shine brighter, so the few big ones stand out.
	float shine = (0.3 + 0.7 * hash13(cell + 9.0)) * mix(1.0, 0.7 + 0.6 * big, star_size_variety);
	return star_color(hash13(cell + 63.0)) * glow * shine;
}

// A smooth color wheel: 0 is red, then yellow, green, cyan, blue, magenta, and red again at 1.
vec3 hue_color(float hue) {
	vec3 rgb = 0.5 + 0.5 * cos(TAU * (hue - vec3(0.0, 1.0 / 3.0, 2.0 / 3.0)));
	// The wheel is made in screen colors; shaders work in linear light, so convert it to keep it vivid.
	// max() first: pow() of a number below zero is undefined, and some GPUs return garbage for it.
	rgb = pow(max(rgb, vec3(0.0)), vec3(2.2));
	// Greens and yellows look brighter than blues at the same strength, so even them out.
	float luma = dot(rgb, vec3(0.299, 0.587, 0.114));
	rgb *= mix(1.0, 0.3 / max(luma, 0.1), 0.6);
	return mix(vec3(dot(rgb, vec3(0.299, 0.587, 0.114))), rgb, nebula_saturation);
}

// The color of space in one direction (already turned into the grid's own space).
vec3 space_color_at(vec3 dir) {
	float clouds = fbm(dir * nebula_scale);
	float detail = fbm(dir * nebula_scale * 3.0 + vec3(7.3));
	float dust = smoothstep(0.45, 0.75, clouds) * (0.6 + 0.4 * detail);
	// Large soft regions pick the hue, the cloud detail varies it a little, and time slowly turns it.
	float regions = fbm(dir * nebula_scale * 0.5 + vec3(19.1));
	float hue = (regions - 0.5) * 2.0 * hue_spread + detail * 0.15 + TIME / hue_cycle_seconds;
	vec3 nebula = hue_color(hue) * nebula_brightness * dust * nebula_strength;

	vec3 stars = star_layer(dir, star_density, star_amount);
	stars += star_layer(dir, star_density * 2.5, star_amount * 0.7) * 0.5;

	return space_color + nebula + stars * star_brightness;
}