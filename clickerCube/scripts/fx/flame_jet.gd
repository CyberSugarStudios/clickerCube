extends CPUParticles3D
class_name FlameJet
#an Incendiary Drone's flamethrower: a stream of fire puffs from the drone's nose to the point it aims at, and a
#splash of fire spreading back out where it meets the cube. It sits in grid space (the grid's Effects node) and
#fires its puffs from points instead of moving, so the puffs turn with the cube when the player rotates it, and a
#drone sweeping along a row still leaves a trail of fire. Their look is set on the particles in flame_jet.tscn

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

func aim(from: Vector3, to: Vector3) -> void:
	#fires from `from` (the drone's nose) toward `to`, both in this node's space, so the puffs just reach it
	var span := to - from
	var length := maxf(span.length() - stop_short, 0.05)
	var heading := span.normalized() if span.length() > 0.01 else Vector3.BACK
	emission_points = PackedVector3Array([from])
	emission_normals = PackedVector3Array([heading])
	var speed := length / lifetime
	initial_velocity_min = speed * (1.0 - speed_jitter)
	initial_velocity_max = speed * (1.0 + speed_jitter)
	splash.emission_points = PackedVector3Array([from + heading * length])
	splash.emission_normals = PackedVector3Array([heading])
