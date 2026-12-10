extends Node3D
class_name Drone

#region - CONSTS
#once a drone is this close to its place around the core (radians), it locks there and stops moving
const CORE_LOCK_ANGLE: float = 0.03
#Dual, Tri and Quad-Tethers: the most beams one drone can have
const MAX_TETHERS: int = 4
#endregion

#region - EXPORTS
@export var move_speed: float = 1.5
@export var orbit_margin: float = 1.0
@export var attack_range: float = 0.45
@export var settle_angle: float = 0.1
@export var separation_angle: float = 0.35
@export var separation_strength: float = 0.6
@export var radius_smoothing: float = 5.0
@export var pulse_travel_time: float = 0.25
@export var tether_grow_time: float = 0.2
##covers the whole drone model; a rough, dull metal gray
@export var body_material: Material

@export_group("On the Core")
##the innermost ring around the black hole, outside the strongest lensing
@export var core_ring_radius: float = 2.5
##the gap between rings when there are too many drones for one
@export var core_ring_spacing: float = 0.3
@export var core_drones_per_ring: int = 12
@export var core_max_rings: int = 3
##drone size on the core, compared to its normal size
@export var core_drone_scale: float = 0.6
##beams to the core stop this far from its center, inside the black hole's shadow
@export var core_tether_end_radius: float = 0.75
##how much of a beam to the core fades out at its end, so it vanishes into the shadow
@export var core_tether_fade: float = 0.35
#endregion

#region - ONREADY
@onready var model: Node3D = $Model
@onready var tether: MeshInstance3D = %Tether
#endregion

#region - VARS
var grid: CubeGrid
var damage_numbers: DamageNumbers

var target: Cube
var dir: Vector3
var radius: float = 3.0
var click_timer: float = 0.0
var base_model_scale: Vector3
var locked_on_core: bool = false
var core_slot_key: Vector2i = Vector2i(-1, -1)
#beam 0 is the main tether to the target; the rest come from Dual, Tri and Quad-Tethers
var beams: Array[MeshInstance3D] = []
var beam_materials: Array[ShaderMaterial] = []
var beam_targets: Array[Cube] = []
var tether_target: Cube
var tether_reveal: float = 0.0
#endregion

func _ready() -> void:
	dir = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
	click_timer = randf() * GameState.drone_click_interval
	base_model_scale = model.scale
	apply_body_material()
	tether.top_level = true
	beams.append(tether)
	beam_materials.append(give_own_material(tether))
	#copies of the beam for Dual, Tri and Quad-Tethers
	for i in MAX_TETHERS - 1:
		var beam := tether.duplicate() as MeshInstance3D
		beam.unique_name_in_owner = false
		add_child(beam)
		beam.top_level = true
		beams.append(beam)
		beam_materials.append(give_own_material(beam))
	hide_beams()

func _process(delta: float) -> void:
	if not is_valid_cube(target):
		pick_target()

	var in_range := false
	var on_core := target != null and is_core(target)
	if on_core:
		hold_core_slot(delta)
		in_range = true
	else:
		locked_on_core = false
		var goal_radius := grid.get_visible_size() * (sqrt(3) / 2) + orbit_margin
		radius = lerpf(radius, goal_radius, 1.0 - exp(-radius_smoothing * delta))
		if target:
			var hover := get_hover_dir(target)
			move_toward_dir(hover, delta, settle_angle)
			in_range = dir.angle_to(hover) < attack_range
		apply_separation(delta)

	var goal_scale := base_model_scale * (core_drone_scale if on_core else 1.0)
	model.scale = model.scale.lerp(goal_scale, 1.0 - exp(-radius_smoothing * delta))
	position = dir * radius
	face(target.global_position if target else grid.global_position)
	update_tethers(in_range, delta)

	#only attack once the tether has fully latched on
	if in_range and tether_reveal >= 1.0:
		tick_click(delta)

#region - TARGETING
func is_core(cube: Cube) -> bool:
	return cube.position.length() < 0.01

func is_valid_cube(cube: Variant) -> bool:
	#untyped on purpose: Restart and Abandon free every cube, and passing a freed cube
	#as a Cube argument is an error before this check could even run
	if not is_instance_valid(cube):
		return false
	var checked := cube as Cube
	return checked != null and not checked.is_broken and not checked.is_locked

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

func pick_beam_targets(count: int) -> Array[Cube]:
	#the first beam hits the target; extra beams go to the touching cubes in its layer nearest this drone,
	#and double up on the target when there aren't enough of them
	var targets: Array[Cube] = [target]
	var touching: Array[Cube] = []
	for cube in grid.get_cubes_in_radius(target.grid_pos, 1):
		if cube.layer == target.layer and is_valid_cube(cube):
			touching.append(cube)
	touching.sort_custom(func(a: Cube, b: Cube) -> bool:
		return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position))
	for i in range(1, count):
		targets.append(touching[i - 1] if i - 1 < touching.size() else target)
	return targets

func has_invalid_beam_target() -> bool:
	#by index, so a freed cube goes straight to is_valid_cube
	for i in beam_targets.size():
		if not is_valid_cube(beam_targets[i]):
			return true
	return false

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
#endregion

#region - CORE RINGS
func hold_core_slot(delta: float) -> void:
	#fly to a fixed place around the black hole, then stay there, even while the grid is turned
	var key := Vector2i(get_index(), get_parent().get_child_count())
	if key != core_slot_key:
		#a drone was added or removed: fly to the new place instead of jumping there
		core_slot_key = key
		locked_on_core = false
	var slot := get_core_slot()
	if locked_on_core or dir.angle_to(slot) < CORE_LOCK_ANGLE:
		locked_on_core = true
		dir = slot
	else:
		move_toward_dir(slot, delta, 0.0)
	radius = lerpf(radius, get_core_ring_radius(), 1.0 - exp(-radius_smoothing * delta))

func get_core_ring_count() -> int:
	var count := get_parent().get_child_count()
	return clampi(ceili(count / float(core_drones_per_ring)), 1, core_max_rings)

func get_core_slot() -> Vector3:
	#evenly spaced on rings that face the camera; each ring is turned half a gap so drones don't line up
	var camera := get_viewport().get_camera_3d()
	var to_grid := grid.global_transform.basis.inverse()
	var cam_right := (to_grid * camera.global_transform.basis.x).normalized()
	var cam_up := (to_grid * camera.global_transform.basis.y).normalized()
	var rings := get_core_ring_count()
	var ring := get_index() % rings
	@warning_ignore("integer_division")
	var place := get_index() / rings
	@warning_ignore("integer_division")
	var in_ring := (get_parent().get_child_count() - ring + rings - 1) / rings
	var gap := TAU / in_ring
	var angle := PI / 2.0 + place * gap + gap * ring / rings
	return (cam_right * cos(angle) + cam_up * sin(angle)).normalized()

func get_core_ring_radius() -> float:
	return core_ring_radius + (get_index() % get_core_ring_count()) * core_ring_spacing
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

#region - TETHERS & ATTACK
func give_own_material(beam: MeshInstance3D) -> ShaderMaterial:
	#each beam gets its own copy of the material and its own lightning shape
	var material := beam.material_override.duplicate() as ShaderMaterial
	beam.material_override = material
	material.set_shader_parameter("seed", randf() * 100.0)
	return material

func apply_body_material() -> void:
	#the model comes from a .glb, so its look is set here instead of in the model file
	if body_material == null:
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = body_material

func hide_beams() -> void:
	for beam in beams:
		beam.visible = false

func update_tethers(active: bool, delta: float) -> void:
	if not active:
		tether_target = null
		tether_reveal = 0.0
		beam_targets.clear()
		hide_beams()
		return
	var count := GameState.get_drone_tether_count()
	if target != tether_target:
		#a new target: the beams grow out again from the drone
		tether_target = target
		tether_reveal = 0.0
		beam_targets = pick_beam_targets(count)
	elif beam_targets.size() != count or has_invalid_beam_target():
		beam_targets = pick_beam_targets(count)
	tether_reveal = minf(tether_reveal + delta / tether_grow_time, 1.0)

	# The pulse leaves the drone so it reaches the cube exactly when the click lands.
	var travel := minf(pulse_travel_time, GameState.drone_click_interval * 0.8)
	var pulse := 1.0 - click_timer / travel if click_timer <= travel and tether_reveal >= 1.0 else -1.0
	for i in beams.size():
		if i < beam_targets.size():
			draw_beam(beams[i], beam_materials[i], beam_targets[i], pulse)
		else:
			beams[i].visible = false

func draw_beam(beam: MeshInstance3D, material: ShaderMaterial, cube: Cube, pulse: float) -> void:
	var from := global_position
	var span := get_beam_end(cube) - from
	var length := span.length()
	if length < 0.01:
		beam.visible = false
		return
	beam.visible = true

	# Stretch the beam's local Y axis from the drone to the cube; X and Z stay 1 unit wide.
	var along := span / length
	var side := along.cross(Vector3.UP)
	if side.length() < 0.01:
		side = along.cross(Vector3.RIGHT)
	side = side.normalized()
	var forward := side.cross(along)
	beam.global_transform = Transform3D(Basis(side, along * length, forward), from + span * 0.5)
	material.set_shader_parameter("reveal", tether_reveal)
	material.set_shader_parameter("end_fade", core_tether_fade if is_core(cube) else 0.0)
	material.set_shader_parameter("pulse", pulse)

func get_beam_end(cube: Cube) -> Vector3:
	#beams to the core stop inside the black hole's shadow instead of crossing it to the center
	var center := cube.global_position
	if not is_core(cube):
		return center
	var outward := global_position - center
	if outward.length() <= core_tether_end_radius:
		return center
	return center + outward.normalized() * core_tether_end_radius

func tick_click(delta: float) -> void:
	click_timer -= delta
	if click_timer > 0.0:
		return
	click_timer = GameState.drone_click_interval
	#every beam hits its own cube; beams that doubled up on the target hit it again
	for i in beam_targets.size():
		if is_valid_cube(beam_targets[i]):
			hit(beam_targets[i])

func hit(cube: Cube) -> void:
	var is_crit := GameState.roll_drone_crit()
	var damage := GameState.get_drone_damage(is_crit)
	if not cube.take_damage(damage):
		return
	#on the core, numbers pop where each beam meets the black hole, so they don't stack in the middle
	damage_numbers.spawn_drone_number(damage, get_beam_end(cube), is_crit)
	if GameState.has_skill(GameState.DRONE_SPLASH_SKILL):
		grid.apply_splash(cube.grid_pos, damage * GameState.splash_fraction)
	if GameState.has_skill(GameState.INCENDIARY_DRONES_SKILL):
		var burn_mult := GameState.DRONE_BURN_MULT
		grid.ignite(cube, damage * GameState.BURN_DPS_FRACTION * burn_mult, GameState.BURN_SPREAD_CHANCE * burn_mult)
#endregion
