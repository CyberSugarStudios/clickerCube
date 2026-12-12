shader_type spatial;
// The gem cubes (Amethyst, Emerald, Sapphire, Ruby and Diamond), made to look like rough, uncut gems. Each face is broken into
// irregular facets (pieces of a 3D Voronoi pattern) that lean at random angles, with bright ridges where
// facets meet, a few frosted facets that aren't polished, and a cloudy inside that shifts as the cube turns.
// The middle of each face is a little see-through and the edges are solid. Every cube gets its own pattern.
render_mode blend_mix, depth_draw_always, cull_back;

uniform vec3 gem_color : source_color = vec3(0.85, 0.04, 0.1);
// How see-through the middle of each face is: 0 = solid, 1 = almost invisible.
uniform float clarity : hint_range(0.0, 1.0) = 0.3;
// How many facets fit across the cube (higher = smaller facets), how far each one leans,
// and how uneven their shapes are (0 = a regular grid, 1 = fully random).
uniform float facet_scale : hint_range(1.0, 8.0) = 2.0;
uniform float facet_tilt : hint_range(0.0, 1.0) = 0.55;
uniform float facet_irregularity : hint_range(0.0, 1.0) = 0.9;
// How much brighter or darker each facet is than its neighbors.
uniform float facet_shading : hint_range(0.0, 1.0) = 0.45;
// The light caught where two facets meet: how wide and how bright. Facets that lean the same way
// barely show a ridge; sharply different ones show a bright one.
uniform float ridge_width : hint_range(0.0, 0.3) = 0.05;
uniform float ridge_brightness : hint_range(0.0, 3.0) = 0.7;
// The share of facets that are rough and frosted instead of polished: paler, more solid, grainy, no glint.
uniform float frosted_amount : hint_range(0.0, 1.0) = 0.25;
uniform float frost_grain : hint_range(0.0, 1.0) = 0.35;
// Soft clouds inside the gem that drift as the cube turns, so it looks deep instead of flat.
uniform float cloudiness : hint_range(0.0, 1.0) = 0.4;
uniform float cloud_depth : hint_range(0.0, 1.0) = 0.35;
// Glints: bright flashes on facets that face the camera. Amount is the share of facets that can glint.
uniform float glint_strength : hint_range(0.0, 4.0) = 1.5;
uniform float glint_amount : hint_range(0.0, 1.0) = 0.35;
uniform float glint_twinkle_speed : hint_range(0.0, 10.0) = 2.5;
// A soft light from inside the gem, so it reads against dark space.
uniform float inner_glow : hint_range(0.0, 2.0) = 0.4;
// "Fire", like a diamond's: glints and ridges flash in rainbow colors instead of white, a color per facet.
// 0 = plain white flashes, 1 = full color.
uniform float fire : hint_range(0.0, 1.0) = 0.0;
// How quickly the faces turn solid toward their edges.
uniform float edge_sharpness : hint_range(0.5, 8.0) = 3.0;

varying vec3 local_pos;
varying vec3 local_normal;
// Where the cube sits, rounded, so each cube gets its own facets (and a small wobble doesn't change them).
varying vec3 cube_seed;
// The direction to the camera in the cube's own space, for the parallax of the inner clouds.
varying vec3 local_view;

// Cheap pseudo-random numbers: 0 to 1, always the same for the same input.
float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 hash33(vec3 p3) {
	p3 = fract(p3 * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yxx) * p3.zyx);
}

// A fully saturated color from the rainbow, 0 to 1 going red, yellow, green, cyan, blue, magenta, red.
vec3 rainbow(float hue) {
	return clamp(abs(mod(hue * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
}

// Smooth 3D noise, 0 to 1.
float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(hash13(i), hash13(i + vec3(1.0, 0.0, 0.0)), f.x);
	float b = mix(hash13(i + vec3(0.0, 1.0, 0.0)), hash13(i + vec3(1.0, 1.0, 0.0)), f.x);
	float c = mix(hash13(i + vec3(0.0, 0.0, 1.0)), hash13(i + vec3(1.0, 0.0, 1.0)), f.x);
	float d = mix(hash13(i + vec3(0.0, 1.0, 1.0)), hash13(i + vec3(1.0, 1.0, 1.0)), f.x);
	return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}

// Finds the facet a point is on: each grid cell holds one facet center, nudged to a random spot.
// Returns the nearest center's cell, the second-nearest one's cell (the neighbor across the closest ridge),
// and the distances to both (where those are almost equal, the point is on the ridge between them).
vec3 find_facet(vec3 p, out vec3 neighbor, out float nearest, out float second) {
	vec3 base = floor(p);
	vec3 facet = base;
	neighbor = base;
	nearest = 8.0;
	second = 8.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 cell = base + vec3(float(x), float(y), float(z));
				vec3 center = cell + 0.5 + (hash33(cell) - 0.5) * facet_irregularity;
				float dist = length(p - center);
				if (dist < nearest) {
					second = nearest;
					neighbor = facet;
					nearest = dist;
					facet = cell;
				} else if (dist < second) {
					second = dist;
					neighbor = cell;
				}
			}
		}
	}
	return facet;
}

// The way a facet leans: its face's direction, tipped at random along the face.
vec3 lean(vec3 id, vec3 normal) {
	vec3 tilt = hash33(id + 5.0) * 2.0 - 1.0;
	tilt -= normal * dot(tilt, normal);
	return normalize(normal + tilt * facet_tilt);
}

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
	cube_seed = round(MODEL_MATRIX[3].xyz) * 3.17;
	vec3 camera_local = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;
	local_view = normalize(camera_local - VERTEX);
}

void fragment() {
	vec3 neighbor;
	float nearest;
	float second;
	vec3 facet = find_facet(local_pos * facet_scale + cube_seed, neighbor, nearest, second);
	// The facet's own random numbers; the face's direction is mixed in so a facet that wraps
	// around an edge leans its own way on each side.
	vec3 face = round(local_normal);
	vec3 id = facet + face * 17.0;

	// The facet's lean, then into view space.
	vec3 facet_normal = lean(id, local_normal);
	vec3 view_normal = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * facet_normal, 0.0)).xyz);
	NORMAL = view_normal;

	// 1 where the facet faces the camera, 0 at a glancing angle. Everything going into a pow() is
	// clamped to 0 or above first: pow() of a negative number is undefined (on AMD it returns NaN).
	float facing = clamp(dot(view_normal, VIEW), 0.0, 1.0);
	float edge = pow(max(1.0 - facing, 0.0001), edge_sharpness);
	float bend = length(facet_normal - lean(neighbor + face * 17.0, local_normal));
	float ridge = (1.0 - smoothstep(0.0, max(ridge_width, 0.0001), second - nearest)) * clamp(bend * 1.5, 0.0, 1.0);
	float frosted = step(1.0 - frosted_amount, hash13(id + 83.0));
	// The grain fades out when the cube is small on screen, where it would only flicker.
	vec3 grain_pos = local_pos * 45.0;
	float grain_fade = 1.0 - clamp(length(fwidth(grain_pos)) - 0.5, 0.0, 1.0);
	float grain = noise3(grain_pos + cube_seed) * frost_grain * frosted * grain_fade;
	float shade = (1.0 + (hash13(id + 29.0) * 2.0 - 1.0) * facet_shading) * (1.0 - grain);

	// The clouds are sampled a little way inside the gem along the line of sight, so they slide
	// against the surface as the cube turns.
	vec3 cloud_pos = (local_pos - local_view * cloud_depth) * 3.0 + cube_seed;
	float cloud = noise3(cloud_pos) * 0.65 + noise3(cloud_pos * 2.3) * 0.35;
	float inside = mix(1.0, 0.45 + cloud * 1.1, cloudiness);

	// Only some polished facets can glint; each one twinkles on its own beat.
	float can_glint = step(1.0 - glint_amount, hash13(id + 41.0)) * (1.0 - frosted);
	float twinkle = 0.6 + 0.4 * sin(TIME * glint_twinkle_speed + hash13(id + 59.0) * 6.2832);
	float glint = pow(facing, 40.0) * can_glint * twinkle;

	vec3 pale = mix(gem_color, vec3(1.0), 0.3);
	// With fire, each facet flashes its own rainbow color.
	vec3 flash = mix(vec3(1.0), rainbow(hash13(id + 71.0)) * 1.4, fire);
	ALBEDO = mix(gem_color, pale, frosted * 0.6) * shade;
	ROUGHNESS = mix(0.08, 0.55, frosted);
	METALLIC = 0.0;
	SPECULAR = mix(0.9, 0.4, frosted);
	float alpha = mix(1.0 - clarity, 1.0, edge);
	alpha = mix(alpha, 0.92, frosted);
	ALPHA = max(alpha, ridge * 0.85);
	EMISSION = gem_color * inner_glow * (0.5 + edge) * shade * inside
		+ mix(pale, flash, fire * 0.6) * ridge * ridge_brightness * (1.0 - frosted * 0.5)
		+ flash * glint * glint_strength;
}
