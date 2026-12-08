extends Node3D
class_name Drone

#region - EXPORTS
@export var move_speed: float = 1.5
@export var orbit_margin: float = 1.0
@export var attack_range: float = 0.45
@export var settle_angle: float = 0.1
@export var separation_angle: float = 0.35
@export var separation_strength: float = 0.6
@export var radius_smoothing: float = 5.0
@export var core_ring_radius: float = 2.2
@export var core_ring_spacing: float = 0.25
@export var core_ring_spin: float = 0.15
##how far (in world units) beams to the black hole core curve sideways; negative curves the other way
@export var core_tether_bend: float = 0.6
##beams to the core stop this far from its center, at the edge of the black hole's shadow
@export var core_tether_end_radius: float = 0.9
@export var pulse_travel_time: float = 0.25
@export var tether_grow_time: float = 0.2
#endregion

#region - ONREADY
@onready var tether: MeshInstance3D = %Tether
#endregion

#region - VARS
var grid: CubeGrid
var damage_numbers: DamageNumbers

var target: Cube
var dir: Vector3
var radius: float = 3.0
var click_timer: float = 0.0
var tether_material: ShaderMaterial
var tether_target: Cube
var tether_reveal: float = 0.0
#endregion

func _ready() -> void:
	dir = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
	click_timer = randf() * GameState.drone_click_interval
	tether.top_level = true
	tether_material = tether.material_override.duplicate() as ShaderMaterial
	tether.material_override = tether_material
	tether_material.set_shader_parameter("seed", randf() * 100.0)
	tether.visible = false

func _process(delta: float) -> void:
	if not has_valid_target():
		pick_target()

	var in_range := false
	if target != null and is_core(target):
		#on the core, every drone takes its own place on a ring around it, as seen from the camera
		move_toward_dir(get_core_slot(), delta, 0.0)
		radius = lerpf(radius, get_core_ring_radius(), 1.0 - exp(-radius_smoothing * delta))
		in_range = true
	else:
		var goal_radius := grid.get_visible_size() * (sqrt(3) / 2) + orbit_margin
		radius = lerpf(radius, goal_radius, 1.0 - exp(-radius_smoothing * delta))
		if target:
			var hover := get_hover_dir(target)
			move_toward_dir(hover, delta, settle_angle)
			in_range = dir.angle_to(hover) < attack_range
		apply_separation(delta)

	position = dir * radius
	face(target.global_position if target else grid.global_position)
	update_tether(in_range, delta)

	#only attack once the tether has fully latched on
	if in_range and tether_reveal >= 1.0:
		tick_click(delta)

#region - TARGETING
func is_core(cube: Cube) -> bool:
	return cube.position.length() < 0.01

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

func get_core_slot() -> Vector3:
	#evenly spaced around a ring that faces the camera, so drones frame the core instead of blocking it
	var camera := get_viewport().get_camera_3d()
	var to_grid := grid.global_transform.basis.inverse()
	var cam_right := (to_grid * camera.global_transform.basis.x).normalized()
	var cam_up := (to_grid * camera.global_transform.basis.y).normalized()
	var count := get_parent().get_child_count()
	var angle := TAU * get_index() / count + Time.get_ticks_msec() / 1000.0 * core_ring_spin
	return (cam_right * cos(angle) + cam_up * sin(angle)).normalized()

func get_core_ring_radius() -> float:
	#three rings at slightly different distances, so neighboring drones don't line up
	return core_ring_radius + (get_index() % 3) * core_ring_spacing
#endregion

#region - MOVEMENT
func move_toward_dir(goal: Vector3, delta: float, settle: float) -> void:
	#full speed when far away, easing to a stop `settle` radians from the goal
	var gap := dir.angle_to(goal)
	if gap <= settle:
		return
	var speed := move_speed * clampf((gap - settle) / maxf(settle, 0.05), 0.0, 1.0)
	dir = dir.slerp(goal, minf(1.0, speed * delta / gap))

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
#endregion

#region - TETHER & ATTACK
func update_tether(active: bool, delta: float) -> void:
	if not active:
		tether_target = null
		tether_reveal = 0.0
		tether.visible = false
		return
	if target != tether_target:
		#a new target: the beam grows out again from the drone
		tether_target = target
		tether_reveal = 0.0
	tether_reveal = minf(tether_reveal + delta / tether_grow_time, 1.0)

	var on_core := is_core(target)
	var from := global_position
	var to := get_tether_end(on_core)
	var span := to - from
	var length := span.length()
	if length < 0.01:
		tether.visible = false
		return
	tether.visible = true

	# Stretch the beam's local Y axis from the drone to the cube; X and Z stay 1 unit wide.
	var along := span / length
	var side := get_tether_side(along, to, on_core)
	var forward := side.cross(along)
	tether.global_transform = Transform3D(Basis(side, along * length, forward), from + span * 0.5)
	tether_material.set_shader_parameter("reveal", tether_reveal)
	# The shader pushes the beam along its local X axis (side), so beams into the core curve around it.
	tether_material.set_shader_parameter("bend", core_tether_bend if on_core else 0.0)

	# The pulse leaves the drone so it reaches the cube exactly when the click lands.
	var travel := minf(pulse_travel_time, GameState.drone_click_interval * 0.8)
	var pulse := 1.0 - click_timer / travel if click_timer <= travel and tether_reveal >= 1.0 else -1.0
	tether_material.set_shader_parameter("pulse", pulse)

func get_tether_end(on_core: bool) -> Vector3:
	var center := target.global_position
	if not on_core:
		return center
	#the beam disappears into the black hole's shadow instead of crossing it to the center
	var outward := global_position - center
	if outward.length() <= core_tether_end_radius:
		return center
	return center + outward.normalized() * core_tether_end_radius

func get_tether_side(along: Vector3, to: Vector3, on_core: bool) -> Vector3:
	var side := along.cross(Vector3.UP)
	if on_core:
		#sideways as seen from the camera, so every beam into the core curves the same way around it
		var camera := get_viewport().get_camera_3d()
		side = (to - camera.global_position).normalized().cross(along)
	if side.length() < 0.01:
		side = along.cross(Vector3.RIGHT)
	return side.normalized()

func tick_click(delta: float) -> void:
	click_timer -= delta
	if click_timer > 0.0:
		return
	click_timer = GameState.drone_click_interval
	var is_crit := GameState.roll_drone_crit()
	var damage := GameState.get_drone_damage(is_crit)
	if not target.take_damage(damage):
		return
	damage_numbers.spawn_drone_number(damage, target.global_position, is_crit)
	if GameState.has_skill(GameState.DRONE_SPLASH_SKILL):
		grid.apply_splash(target.grid_pos, damage * GameState.splash_fraction)
#endregion
