extends Node3D
class_name CapsuleShot
#an Explosive Drone's capsule: it arcs from the drone to its cube, then bursts (see Blast) and lands its hit.
#It lives under the grid's effects node, not the drone, so it still lands if the drone is sold mid-flight

const BLAST_SCENE: PackedScene = preload("res://scenes/fx/blast.tscn")

##seconds from launch to impact
@export var flight_time: float = 0.3
##how far the arc bows out from a straight line, as a share of the distance flown
@export var arc_height: float = 0.25
##the blast's size: 1 covers the cubes touching the one it hits
@export var blast_size: float = 1.0

@onready var trail: CPUParticles3D = $Trail

var from: Vector3
var to: Vector3
var bow: Vector3
var wait: float = 0.0
var elapsed: float = 0.0
var on_impact: Callable

func launch(start: Vector3, end: Vector3, outward: Vector3, impact: Callable, delay: float = 0.0) -> void:
	#start and end are in the parent's space; the arc bows toward `outward` (away from the grid's center).
	#impact is called with the burst's global position. A delay staggers the capsules of one attack
	from = start
	to = end
	bow = outward.normalized() * start.distance_to(end) * arc_height
	on_impact = impact
	wait = delay
	position = start
	visible = delay <= 0.0

func _process(delta: float) -> void:
	if wait > 0.0:
		wait -= delta
		if wait > 0.0:
			return
		visible = true
		trail.emitting = true
	elapsed += delta
	var t := minf(elapsed / flight_time, 1.0)
	position = get_point(t)
	face_along(get_tangent(t))
	if t >= 1.0:
		burst()

func get_point(t: float) -> Vector3:
	#a straight line from start to end, bowed out into an arc that peaks halfway
	return from.lerp(to, t) + bow * 4.0 * t * (1.0 - t)

func get_tangent(t: float) -> Vector3:
	return (to - from) + bow * 4.0 * (1.0 - 2.0 * t)

func face_along(direction: Vector3) -> void:
	#the capsule mesh is long along its Y axis, so that's the axis that points where it's going
	if direction.length() < 0.001:
		return
	var y := direction.normalized()
	var x := y.cross(Vector3.UP if absf(y.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT).normalized()
	basis = Basis(x, y, x.cross(y))

func burst() -> void:
	var blast := BLAST_SCENE.instantiate() as Blast
	get_parent().add_child(blast)
	blast.position = position
	blast.play(blast_size)
	if on_impact.is_valid():
		on_impact.call(global_position)
	queue_free()
