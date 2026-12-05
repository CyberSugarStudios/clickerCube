shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

#include "res://shaders/space_sky.gdshaderinc"
#include "res://shaders/accretion_gas.gdshaderinc"

// Must match the radius of the SphereMesh in black_hole.tscn.
uniform float volume_radius = 3.5;
uniform float cube_half_size = 0.5;
uniform float mass : hint_range(0.0, 0.6) = 0.3;
uniform float gravity_fade_start : hint_range(0.0, 1.0) = 0.45;
uniform float max_step : hint_range(0.02, 0.5) = 0.12;
uniform float disk_tilt_degrees : hint_range(-90.0, 90.0) = 15.0;
uniform float doppler : hint_range(0.0, 1.0) = 0.25;
uniform vec4 edge_color : source_color = vec4(1.0, 0.55, 0.2, 1.0);
uniform float edge_width : hint_range(0.0, 0.5) = 0.06;
uniform float edge_intensity : hint_range(0.0, 10.0) = 2.5;

// Set by black_hole.gd every frame.
// cube_scale follows the cube's hit squash; presence fades the whole black hole in and out.
uniform float cube_scale = 1.0;
uniform float presence = 1.0;

const int MAX_STEPS = 128;

varying vec3 local_pos;
varying vec3 camera_local;

void vertex() {
	// Work in the black hole's own space: it turns with the grid, just like the sky.
	local_pos = VERTEX;
	camera_local = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

// Distance from p to the surface of a cube of half-size `half_size` (negative inside).
float box_distance(vec3 p, float half_size) {
	vec3 q = abs(p) - vec3(half_size);
	return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// 1 on the cube's edges, 0 in the middle of its faces.
float cube_edge(vec3 p, float half_size) {
	vec3 a = abs(p) / half_size;
	float second = a.x + a.y + a.z - max(a.x, max(a.y, a.z)) - min(a.x, min(a.y, a.z));
	return smoothstep(1.0 - edge_width, 1.0, second);
}

void fragment() {
	vec3 dir = normalize(local_pos - camera_local);

	// Start where the ray enters the sphere, or at the camera if it's already inside.
	vec3 pos = camera_local;
	float b = dot(camera_local, dir);
	float c = dot(camera_local, camera_local) - volume_radius * volume_radius;
	if (c > 0.0) {
		float t_enter = -b - sqrt(max(b * b - c, 0.0));
		pos += dir * max(t_enter, 0.0);
	}

	// The disk's plane: tilted around the cube's X axis.
	float tilt = radians(disk_tilt_degrees);
	vec3 disk_normal = vec3(0.0, cos(tilt), sin(tilt));
	vec3 disk_x = vec3(1.0, 0.0, 0.0);
	vec3 disk_y = vec3(0.0, -sin(tilt), cos(tilt));

	vec3 color = vec3(0.0);
	float transmittance = 1.0;
	bool absorbed = false;
	float side = dot(pos, disk_normal);
	float half_size = cube_half_size * cube_scale;
	float strength = mass * presence;

	for (int i = 0; i < MAX_STEPS; i++) {
		float r = length(pos);
		if (r > volume_radius + 0.001 && dot(pos, dir) > 0.0) {
			break;
		}

		// Hit the cube: the event horizon. Only its glowing edges give off light.
		float step_size = max_step;
		if (half_size > 0.001) {
			float to_cube = box_distance(pos, half_size);
			if (to_cube < 0.002) {
				color += transmittance * edge_color.rgb * cube_edge(pos, half_size) * edge_intensity;
				absorbed = true;
				break;
			}
			step_size = clamp(to_cube, 0.004, max_step);
		}

		// Gravity bends the ray toward the centre, fading out at the sphere's edge.
		vec3 h = cross(pos, dir);
		float fade = 1.0 - smoothstep(volume_radius * gravity_fade_start, volume_radius, r);
		vec3 pull = -1.5 * strength * dot(h, h) * pos / pow(max(r, 0.05), 5.0) * fade;
		dir = normalize(dir + pull * step_size);
		vec3 next = pos + dir * step_size;

		// Crossing the disk's plane: add the gas there. Bent rays can cross it more than once,
		// which is how the far side of the disk shows up above and below the cube.
		float next_side = dot(next, disk_normal);
		if (side * next_side < 0.0) {
			vec3 hit = mix(pos, next, side / (side - next_side));
			vec4 gas = disk_sample(vec2(dot(hit, disk_x), dot(hit, disk_y)), TIME);
			if (gas.a > 0.0) {
				// Gas moving toward the camera looks brighter (Doppler beaming).
				vec3 orbit = normalize(cross(disk_normal, hit));
				float beaming = clamp(1.0 + doppler * dot(orbit, -dir) * sign(spin_speed), 0.2, 2.0);
				color += transmittance * gas.rgb * beaming * beaming * beaming * presence;
				transmittance *= 1.0 - gas.a * presence;
				if (transmittance < 0.01) {
					absorbed = true;
					break;
				}
			}
		}
		side = next_side;
		pos = next;
	}

	if (!absorbed) {
		color += transmittance * space_color_at(dir);
	}
	ALBEDO = color;
}