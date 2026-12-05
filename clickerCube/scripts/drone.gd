extends Node3D
class_name Drone

#region - VARS
#region - EXPORTS
@export var move_speed: float = 1.5
@export var orbit_margin: float = 1.0
@export var attack_angle: float = 0.15
@export var separation_angle: float = 0.35
@export var separation_strength: float = 1.0
@export var radius_smoothing: float = 5.0
@export var core_margin: float = 2.0
@export var pulse_travel_time: float = 0.25
#endregion

@onready var tether: MeshInstance3D = $Tether

var grid: CubeGrid
var damage_numbers: DamageNumbers

var target: Cube
var dir: Vector3
var radius: float = 3.0
var click_timer: float = 0.0
var tether_material: ShaderMaterial
#endregion

func _ready() -> void:
	dir = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
	click_timer = randf() * GameState.drone_click_interval
	tether.top_level = true
	tether_material = tether.material_override.duplicate() as ShaderMaterial
	tether.material_override = tether_material
	tether.visible = false

func _process(delta: float) -> void:
	if not has_valid_target():
		pick_target()

	var on_core := target != null and is_core(target)
	radius = lerpf(radius, get_goal_radius(on_core), 1.0 - exp(-radius_smoothing * delta))

	var arrived := on_core
	if target and not on_core:
		var hover := get_hover_dir(target)
		move_toward_dir(hover, delta)
		arrived = dir.angle_to(hover) < attack_angle

	if not arrived:
		apply_separation(delta)

	position = dir * radius
	face(target.global_position if target else grid.global_position)
	update_tether(target != null and arrived)

	if target and arrived:
		tick_click(delta)

func is_core(cube: Cube) -> bool:
	return cube.position.length() < 0.01

func get_goal_radius(on_core: bool) -> float:
	if on_core:
		var camera := get_viewport().get_camera_3d()
		return camera.global_position.distance_to(grid.global_position) + core_margin
	return grid.get_visible_size() * (sqrt(3) / 2) + orbit_margin

func has_valid_target() -> bool:
	return is_instance_valid(target) and not target.is_broken and not target.is_locked

func pick_target() -> void:
	var claimed := get_claimed_targets()
	var best_free: Cube = null
	var best_free_angle := INF
	var best_any: Cube = null
	var best_any_angle := INF
	for cube: Cube in grid.get_active_cubes():
		var angle := dir.angle_to(get_hover_dir(cube))
		if angle < best_any_angle:
			best_any_angle = angle
			best_any = cube
		if angle < best_free_angle and not claimed.has(cube):
			best_free_angle = angle
			best_free = cube
	target = best_free if best_free else best_any

func get_claimed_targets() -> Dictionary[Cube, bool]:
	var claimed: Dictionary[Cube, bool] = {}
	for child in get_parent().get_children():
		var other := child as Drone
		if other and other != self and is_instance_valid(other.target):
			claimed[other.target] = true
	return claimed

func get_hover_dir(cube: Cube) -> Vector3:
	if is_core(cube):
		return dir
	return cube.position.normalized()

func move_toward_dir(goal: Vector3, delta: float) -> void:
	var angle := dir.angle_to(goal)
	if angle > 0.001:
		dir = dir.slerp(goal, minf(1.0, move_speed * delta / angle))

func apply_separation(delta: float) -> void:
	for child in get_parent().get_children():
		var other := child as Drone
		if other == null or other == self:
			continue
		var gap := dir.angle_to(other.dir)
		if gap < separation_angle:
			var push := (dir - other.dir).normalized()
			var strength := separation_strength * (1.0 - gap / separation_angle)
			dir = (dir + push * strength * delta).normalized()

func face(world_point: Vector3) -> void:
	var look_dir := (world_point - global_position).normalized()
	var up := Vector3.UP if absf(look_dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	look_at(world_point, up, true)

func update_tether(active: bool) -> void:
	if not active:
		tether.visible = false
		return
	var from := global_position
	var span := target.global_position - from
	var length := span.length()
	if length < 0.01:
		tether.visible = false
		return
	tether.visible = true

	# Stretch the beam's local Y axis from the drone to the cube; X and Z stay 1 unit wide.
	var along := span / length
	var side := along.cross(Vector3.UP)
	if side.length() < 0.01:
		side = along.cross(Vector3.RIGHT)
	side = side.normalized()
	var forward := side.cross(along)
	tether.global_transform = Transform3D(Basis(side, along * length, forward), from + span * 0.5)

	# The pulse leaves the drone so it reaches the cube exactly when the click lands.
	var travel := minf(pulse_travel_time, GameState.drone_click_interval * 0.8)
	var pulse := 1.0 - click_timer / travel if click_timer <= travel else -1.0
	tether_material.set_shader_parameter("pulse", pulse)

func tick_click(delta: float) -> void:
	click_timer -= delta
	if click_timer > 0.0:
		return
	click_timer = GameState.drone_click_interval
	var damage := GameState.get_drone_damage()
	if not target.take_damage(damage):
		return
	damage_numbers.spawn_drone_number(damage, target.global_position)
	if GameState.has_skill(GameState.DRONE_SPLASH_SKILL):
		grid.apply_splash(target.grid_pos, damage * GameState.splash_fraction)
