extends Node3D
class_name Drone
#one drone of its type (see DroneTypeData): it flies around the cube, latches its tethers onto a target and
#attacks on a timer. How it picks targets and what its hits do come from its type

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

#region - STATIC
#each type's tinted copy of body_material, shared by every drone of that type
static var body_materials: Dictionary[StringName, Material] = {}
#for drones that spread out (Incendiary): the cubes each such type has hit since it last hit them all, by
#type id, then by cube instance id
static var spread_hits: Dictionary[StringName, Dictionary] = {}
#for drones that go after the heaviest cluster (Explosive): each cube's HP plus its neighbors', worked out
#once per frame for every such drone to share
static var cluster_hp: Dictionary[Cube, float] = {}
static var cluster_hp_frame: int = -1
#endregion

#region - VARS
var grid: CubeGrid
var damage_numbers: DamageNumbers
##set before the drone is added to the tree
var drone_type: DroneTypeData = Drones.BASIC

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
	click_timer = randf() * Drones.get_interval(drone_type)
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
	var cubes := grid.get_active_cubes()
	if drone_type.targeting == DroneTypeData.Targeting.SPREAD:
		target = pick_spread_target(cubes)
	elif drone_type.targeting == DroneTypeData.Targeting.HEAVIEST:
		target = pick_best(cubes, get_cluster_hp)
	else:
		target = pick_best(cubes, Callable())

func pick_best(cubes: Array, score: Callable) -> Cube:
	#the highest-scoring cube no other drone is on (any cube, if they all are); ties go to the nearest.
	#With no score, that's just the nearest
	var claimed := get_claimed_targets()
	var best_free: Cube = null
	var best_free_score := -INF
	var best_free_angle := INF
	var best_any: Cube = null
	var best_any_score := -INF
	var best_any_angle := INF
	for cube: Cube in cubes:
		if not is_valid_cube(cube):
			continue
		var value: float = score.call(cube) if score.is_valid() else 0.0
		var angle := dir.angle_to(get_hover_dir(cube))
		if is_better(value, angle, best_any_score, best_any_angle):
			best_any_score = value
			best_any_angle = angle
			best_any = cube
		if not claimed.has(cube) and is_better(value, angle, best_free_score, best_free_angle):
			best_free_score = value
			best_free_angle = angle
			best_free = cube
	return best_free if best_free else best_any

func is_better(value: float, angle: float, best_value: float, best_angle: float) -> bool:
	#a higher score wins; scores within rounding of each other go to the smaller angle
	if is_inf(best_value):
		return true
	var tolerance := absf(best_value) * 1e-9
	if value > best_value + tolerance:
		return true
	return value >= best_value - tolerance and angle < best_angle

func pick_spread_target(cubes: Array) -> Cube:
	#the nearest cube that isn't on fire, so fires spread wider, preferring ones this type hasn't hit yet in the
	#layer (see get_spread_score). Once it has hit every cube in the layer, its hit list starts over
	var hits := get_spread_hits()
	var valid := cubes.filter(is_valid_cube)
	if valid.all(func(option: Cube) -> bool: return hits.has(option.get_instance_id())):
		hits.clear()
	var cube := pick_best(valid, get_spread_score)
	if cube:
		hits[cube.get_instance_id()] = true
	return cube

func get_spread_score(cube: Cube) -> float:
	#what a spreading drone wants most: a cube that isn't burning (2), then one it hasn't hit yet (1)
	var score := 0.0 if grid.is_burning(cube) else 2.0
	if not get_spread_hits().has(cube.get_instance_id()):
		score += 1.0
	return score

func get_spread_hits() -> Dictionary:
	if not spread_hits.has(drone_type.id):
		spread_hits[drone_type.id] = {}
	return spread_hits[drone_type.id]

func get_cluster_hp(cube: Cube) -> float:
	#the cube's HP plus every living cube's touching it in its layer: what a splash centered on it could hit
	var frame := Engine.get_process_frames()
	if frame != cluster_hp_frame:
		cluster_hp_frame = frame
		cluster_hp.clear()
	if cluster_hp.has(cube):
		return cluster_hp[cube]
	var total := cube.cur_hp
	for other in grid.get_cubes_in_radius(cube.grid_pos, 1):
		if other.layer == cube.layer and is_valid_cube(other):
			total += other.cur_hp
	cluster_hp[cube] = total
	return total

func pick_beam_targets(count: int) -> Array[Cube]:
	#the first beam hits the target; extra beams go to the touching cubes in its layer nearest this drone,
	#and double up on the target when there aren't enough of them. Spreading drones (Incendiary) send them to
	#cubes that aren't burning first, then ones they haven't hit, so each attack lights as many as it can
	var targets: Array[Cube] = [target]
	var touching: Array[Cube] = []
	var scores: Dictionary[Cube, float] = {}
	var spreads := drone_type.targeting == DroneTypeData.Targeting.SPREAD
	for cube in grid.get_cubes_in_radius(target.grid_pos, 1):
		if cube.layer == target.layer and is_valid_cube(cube):
			touching.append(cube)
			scores[cube] = get_spread_score(cube) if spreads else 0.0
	touching.sort_custom(func(a: Cube, b: Cube) -> bool:
		if scores[a] != scores[b]:
			return scores[a] > scores[b]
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
	material.set_shader_parameter("beam_color", drone_type.beam_color)
	return material

func apply_body_material() -> void:
	#the model comes from a .glb, so its look is set here instead of in the model file, tinted for its type
	if body_material == null:
		return
	var material: Material = body_materials.get(drone_type.id)
	if material == null:
		material = body_material.duplicate()
		if material is BaseMaterial3D:
			(material as BaseMaterial3D).albedo_color = drone_type.body_color
		body_materials[drone_type.id] = material
	for node in model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = material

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
	var count := Drones.get_tether_count()
	if target != tether_target:
		#a new target: the beams grow out again from the drone
		tether_target = target
		tether_reveal = 0.0
		beam_targets = pick_beam_targets(count)
	elif beam_targets.size() != count or has_invalid_beam_target():
		beam_targets = pick_beam_targets(count)
	tether_reveal = minf(tether_reveal + delta / tether_grow_time, 1.0)

	# The pulse leaves the drone so it reaches the cube exactly when the click lands.
	var travel := minf(pulse_travel_time, Drones.get_interval(drone_type) * 0.8)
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
	click_timer = Drones.get_interval(drone_type)
	#every beam hits its own cube; beams that doubled up on the target hit it again
	for i in beam_targets.size():
		if is_valid_cube(beam_targets[i]):
			hit(beam_targets[i])
	if drone_type.targeting == DroneTypeData.Targeting.SPREAD:
		#spreading drones hit once and move on, counting every cube their beams touched as hit
		var hits := get_spread_hits()
		for i in beam_targets.size():
			if is_instance_valid(beam_targets[i]):
				hits[beam_targets[i].get_instance_id()] = true
		target = null

func hit(cube: Cube) -> void:
	var is_crit := Drones.roll_crit()
	var damage := Drones.get_damage(is_crit)
	if not cube.take_damage(damage, LiveStats.DamageSource.DRONE):
		return
	#on the core, numbers pop where each beam meets the black hole, so they don't stack in the middle
	damage_numbers.spawn_drone_number(damage, get_beam_end(cube), is_crit, drone_type.number_color, drone_type.crit_number_color)
	var burn_mult := drone_type.burn_mult
	if drone_type.splash:
		grid.apply_splash(cube.grid_pos, damage * GameState.splash_fraction, burn_mult)
	grid.burn_from_hit(cube, damage, burn_mult)
#endregion
