extends StaticBody3D
class_name Cube
#the base building block for the game, each cube has HP and a gold value for breaking it

#region - SIGNALS
signal broken(gold_reward: float)
signal damaged(amount: float)
#endregion

#region - CONSTS
const BLACK_HOLE_LENS_SCENE: PackedScene = preload("res://scenes/black_hole_lens.tscn")
const ACCRETION_DISK_SCENE: PackedScene = preload("res://scenes/accretion_disk.tscn")
#endregion

#region - EXPORTS
@export var max_hp: float = 10
@export var gold_reward: float = 10
@export var locked_material: Material
@export var black_hole_material: Material
@export var show_accretion_disk: bool = true
#endregion

#region - ONREADY
@onready var model: Node3D = $Model
@onready var mesh: MeshInstance3D = $Model/Cube
#endregion

#region - VARS
var is_broken: bool = false
var is_locked: bool = false
var is_black_hole: bool = false
var cur_hp: float
var layer: int = 0
var grid_pos: Vector3i
var cube_type: CubeTypeData
var scale_tween: Tween
var black_hole_effects: Array[Node3D] = []
#endregion

func _ready() -> void:
	#set up the cube by making it small and then growing it in place, then set it's HP
	model.scale = Vector3.ZERO
	scale_tween = create_tween()
	scale_tween.tween_property(model, "scale", Vector3.ONE, 0.5)
	cur_hp = max_hp

func set_locked(value: bool) -> void:
	#locked cubes are greyed out and can't be damaged
	is_locked = value
	mesh.material_override = null
	if value:
		mesh.material_override = locked_material
	elif is_black_hole:
		mesh.material_override = black_hole_material
	elif cube_type:
		mesh.material_override = cube_type.material

func become_black_hole() -> void:
	#the core of every grid is drawn as a black hole that bends the light around it
	is_black_hole = true
	mesh.material_override = black_hole_material
	add_black_hole_effect(BLACK_HOLE_LENS_SCENE)
	if show_accretion_disk:
		add_black_hole_effect(ACCRETION_DISK_SCENE)

func add_black_hole_effect(scene: PackedScene) -> void:
	var effect := scene.instantiate() as Node3D
	add_child(effect)
	black_hole_effects.append(effect)

func take_damage(amount: float) -> bool:
	#the cube takes damage unless it is already broken
	if is_broken:
		return false
	if is_locked:
		#play clink locked sound
		return false
	var applied := minf(amount, cur_hp)
	cur_hp -= amount
	damaged.emit(applied)
	play_hit_squash()
	if cur_hp <= 0:
		kill_cube()
	return true

func play_hit_squash() -> void:
	#animation for clicking and damaging a cube
	if scale_tween:
		scale_tween.kill()
	model.scale = Vector3.ONE
	scale_tween = create_tween()
	scale_tween.tween_property(model, "scale", Vector3(0.9, 0.9, 0.9), 0.05)
	scale_tween.tween_property(model, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func kill_cube() -> void:
	#after taking sufficient damage, the cube breaks, and plays it's animation
	is_broken = true
	$CollisionShape3D.set_deferred("disabled", true)
	broken.emit(gold_reward)
	#play broken cube sound
	if scale_tween:
		scale_tween.kill()
	scale_tween = create_tween()
	scale_tween.tween_property(model, "scale", Vector3.ZERO, 0.15)
	for effect in black_hole_effects:
		scale_tween.parallel().tween_property(effect, "scale", Vector3.ZERO, 0.15)
	scale_tween.tween_callback(queue_free)
