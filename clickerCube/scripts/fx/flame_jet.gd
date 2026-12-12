extends CPUParticles3D
class_name FlameJet
#an Incendiary Drone's flamethrower: a stream of fire puffs from the drone's nose to the point it aims at, and a
#splash of fire spreading back out where it meets the cube. The puffs stay where they were fired (Local Coords
#off), so a drone sweeping along a row leaves a trail of fire. Their look is set on the particles in flame_jet.tscn

##the flame stops this far short of the aim point (a cube's center), so it ends about at the cube's face
@export var stop_short: float = 0.45
##the puffs' speed varies by this much either way, so the flame's tip flickers
@export var speed_jitter: float = 0.12

@onready var splash: CPUParticles3D = $Splash

func set_on(on: bool) -> void:
	#turning it off lets the puffs already fired burn out instead of vanishing
	if emitting != on:
		emitting = on
		splash.emitting = on

func aim(world_point: Vector3) -> void:
	#points the jet at world_point and makes its puffs just reach it
	var span := world_point - global_position
	var length := maxf(span.length() - stop_short, 0.05)
	if span.length() > 0.01:
		var up := Vector3.UP if absf(span.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
		look_at(world_point, up, true)
	var speed := length / lifetime
	initial_velocity_min = speed * (1.0 - speed_jitter)
	initial_velocity_max = speed * (1.0 + speed_jitter)
	splash.global_position = global_position + span.normalized() * length
