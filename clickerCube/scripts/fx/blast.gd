extends Node3D
class_name Blast
#a quick explosion where an Explosive Drone's capsule bursts: a flash that swells and fades, a shock ring,
#and a spray of sparks. It frees itself when done. Colors and sizes are set on its nodes in blast.tscn

##seconds the flash and ring take to swell and fade
@export var duration: float = 0.32
##the flash's size at its biggest, next to its size in the scene
@export var flash_growth: float = 2.6
##the ring's size at its biggest, next to its size in the scene
@export var ring_growth: float = 3.4

@onready var flash: MeshInstance3D = $Flash
@onready var ring: MeshInstance3D = $Ring
@onready var sparks: CPUParticles3D = $Sparks

func play(size: float = 1.0) -> void:
	scale = Vector3.ONE * size
	sparks.restart()
	var flash_material := own_material(flash)
	var ring_material := own_material(ring)
	var tween := create_tween().set_parallel()
	tween.tween_property(flash, "scale", flash.scale * flash_growth, duration * 0.5) \
		.from(flash.scale * 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(flash_material, "albedo_color:a", 0.0, duration).from(1.0).set_ease(Tween.EASE_IN)
	tween.tween_property(ring, "scale", ring.scale * ring_growth, duration * 0.8) \
		.from(ring.scale * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring_material, "albedo_color:a", 0.0, duration * 0.8).from(0.9)
	#the sparks outlast the flash; free once they're done
	get_tree().create_timer(maxf(duration, sparks.lifetime) + 0.05).timeout.connect(queue_free)

func own_material(mesh: MeshInstance3D) -> StandardMaterial3D:
	#each blast fades its own copy, so blasts don't fade each other
	var material := (mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	mesh.material_override = material
	return material
