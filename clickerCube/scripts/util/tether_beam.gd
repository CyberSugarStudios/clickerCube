class_name TetherBeam
extends RefCounted
#draws a drone's tether beams (one per cube it's tethered to)

#a beam's shader settings before they're first set: one it can never have, so the first draw always sets them
const UNSET := Vector3(-2.0, -2.0, -2.0)

static func draw(drone: Drone, index: int, cube: Cube, pulse: float, slot: Vector2i) -> void:
	var beam := drone.beams[index]
	var from := drone.global_position
	var span := drone.get_beam_end(cube) - from
	if slot.y > 1:
		#beams sharing a cube land spread out around its middle, so each one shows
		var across := get_sides(span.normalized())
		var angle := TAU * slot.x / slot.y + PI / 4.0
		span += (across[0] * cos(angle) + across[1] * sin(angle)) * drone.tether_spread
	var length := span.length()
	if length < 0.01:
		beam.visible = false
		return
	beam.visible = true

	# Stretch the beam's local Y axis from the drone to the cube; X and Z stay 1 unit wide.
	var along := span / length
	var sides := get_sides(along)
	beam.global_transform = Transform3D(Basis(sides[0], along * length, sides[1]), from + span * 0.5)
	#the shader is only told about settings that changed: telling it costs more than drawing the beam
	var params := Vector3(drone.tether_reveal, drone.core_tether_fade if drone.is_core(cube) else 0.0, pulse)
	var shown := drone.beam_params[index]
	if params == shown:
		return
	var material := drone.beam_materials[index]
	if params.x != shown.x:
		material.set_shader_parameter("reveal", params.x)
	if params.y != shown.y:
		material.set_shader_parameter("end_fade", params.y)
	if params.z != shown.z:
		material.set_shader_parameter("pulse", params.z)
	drone.beam_params[index] = params

static func get_sides(along: Vector3) -> Array[Vector3]:
	#two directions square to the beam and each other
	var side := along.cross(Vector3.UP)
	if side.length() < 0.01:
		side = along.cross(Vector3.RIGHT)
	side = side.normalized()
	return [side, side.cross(along)]
