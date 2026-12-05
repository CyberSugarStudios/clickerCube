shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://shaders/accretion_gas.gdshaderinc"

void fragment() {
	// Only the half of the disk in front of the black hole: drawn last, and not bent.
	if (VERTEX.z <= NODE_POSITION_VIEW.z) {
		discard;
	}
	ALBEDO = disk_light(UV, TIME);
}