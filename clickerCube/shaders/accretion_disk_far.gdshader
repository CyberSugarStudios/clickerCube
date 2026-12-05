shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://shaders/accretion_gas.gdshaderinc"

// Gas dimmer than this is cut out, so the stars behind still show through.
uniform float cutoff : hint_range(0.0, 0.5) = 0.05;

void fragment() {
	// Only the half of the disk behind the black hole. It's solid, so the lens's
	// screen snapshot includes it, and the lens bends it into arcs around the cube.
	if (VERTEX.z > NODE_POSITION_VIEW.z) {
		discard;
	}
	vec3 light = disk_light(UV, TIME);
	if (max(light.r, max(light.g, light.b)) < cutoff) {
		discard;
	}
	ALBEDO = light;
}