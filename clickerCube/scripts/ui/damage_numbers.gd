extends Control
class_name DamageNumbers

const DAMAGE_NUMBER_SCENE: PackedScene = preload("res://scenes/ui/damage_number.tscn")

@export var camera: Camera3D
@export var max_numbers: int = 60
@export var max_drone_numbers: int = 5
@export var max_burn_numbers: int = 6
@export var burn_color: Color = Color(1.0, 0.55, 0.15)

var active_drone_numbers: int = 0
var active_burn_numbers: int = 0

func spawn(amount: float, world_pos: Vector3, is_crit: bool, color: Color = Color.WHITE) -> void:
	if get_child_count() >= max_numbers:
		return
	var number := DAMAGE_NUMBER_SCENE.instantiate() as DamageNumber
	number.setup(amount, camera.unproject_position(world_pos), is_crit, color)
	add_child(number)

func spawn_text(text: String, world_pos: Vector3, color: Color, big: bool = false) -> void:
	#words instead of a number (Polishing's progress), big for the moment something's done
	if get_child_count() >= max_numbers:
		return
	var number := DAMAGE_NUMBER_SCENE.instantiate() as DamageNumber
	number.setup_text(text, camera.unproject_position(world_pos), color, big)
	add_child(number)

func spawn_drone_number(amount: float, world_pos: Vector3, is_crit: bool = false, color: Color = Color.CYAN,
		crit_color: Color = Color.TRANSPARENT) -> void:
	#drone crits always show; normal drone hits are capped so they don't flood the screen.
	#The colors come from the drone's type
	if get_child_count() >= max_numbers:
		return
	if not is_crit and active_drone_numbers >= max_drone_numbers:
		return
	var number := DAMAGE_NUMBER_SCENE.instantiate() as DamageNumber
	number.setup(amount, camera.unproject_position(world_pos), is_crit, color, true, crit_color)
	active_drone_numbers += 1
	number.tree_exited.connect(func(): active_drone_numbers -= 1)
	add_child(number)

func spawn_burn_number(amount: float, world_pos: Vector3) -> void:
	#burn ticks are small and orange, and capped like drone hits so fires don't flood the screen
	if get_child_count() >= max_numbers or active_burn_numbers >= max_burn_numbers:
		return
	var number := DAMAGE_NUMBER_SCENE.instantiate() as DamageNumber
	number.setup(amount, camera.unproject_position(world_pos), false, burn_color, true)
	active_burn_numbers += 1
	number.tree_exited.connect(func(): active_burn_numbers -= 1)
	add_child(number)
