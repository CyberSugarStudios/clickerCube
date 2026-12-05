shader_type sky;

#include "res://shaders/space_sky.gdshaderinc"

// Set from script: turns the sky with the cube grid.
uniform mat3 sky_rotation = mat3(1.0);

void sky() {
	COLOR = space_color_at(normalize(sky_rotation * EYEDIR));
}