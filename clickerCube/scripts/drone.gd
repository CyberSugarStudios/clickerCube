extends Node3D
class_name Drone
#one drone of its type (see DroneTypeData): it flies around the cube and attacks on a timer. Beam drones latch
#tethers onto a target, Capsule drones (Explosive) lob capsules that burst, and Flame drones (Incendiary) make
#strafing runs over rows of cubes with a flamethrower, or flame one cube nonstop once everything burns. How it
#picks targets and what its hits do come from its type. Merchant Drones hold beams on cubes to walk them up the
#cube ladder instead of hitting them (and appraise the core once it's all that's left), and Zealot Drones dive into
#the black hole once a run's core is exposed

#region - CONSTS
#once a drone is this close to its place around the core (radians), it locks there and stops moving
const CORE_LOCK_ANGLE: float = 0.03
#Dual, Tri and Quad-Tethers: the most beams one drone can have
const MAX_TETHERS: int = 4
const FLAME_SCENE: PackedScene = preload("res://scenes/fx/flame_jet.tscn")
const CAPSULE_SCENE: PackedScene = preload("res://scenes/fx/capsule_shot.tscn")
#endregion

#region - EXPORTS
@export var move_speed: float = 1.5
@export var orbit_margin: float = 1.0
@export var attack_range: float = 0.45
##Merchant Drones only put their beams on once they're this close (radians) to the spot over their cube, and stay
##that close while they're on, so the beams go in through its open faces
@export var latch_angle: float = 0.25
@export var settle_angle: float = 0.1
@export var separation_angle: float = 0.35
@export var separation_strength: float = 0.6
@export var radius_smoothing: float = 5.0
@export var pulse_travel_time: float = 0.25
@export var tether_grow_time: float = 0.2
##how far apart beams that share a cube land on it, so each one shows
@export var tether_spread: float = 0.2
##covers the whole drone model; a rough, dull metal gray
@export var body_material: Material

@export_group("Strafing Runs")
##Flame drones fly this far out from the centers of the cubes they flame (half a cube of it is inside the cube)
@export var strafe_height: float = 2.0
##seconds a run spends over each cube
@export var strafe_time_per_cube: float = 0.2
##a run starts once the drone is this close to its start (radians)
@export var strafe_start_angle: float = 0.05
##a run that starts farther away than this (radians) is flown to at orbit height, so the drone clears the edges
@export var strafe_climb_angle: float = 0.5
##where the flame comes out, in front of the drone's center
@export var flame_nose_offset: float = 0.12

@export_group("Capsules")
##the capsules of one attack launch this many seconds apart
@export var capsule_stagger: float = 0.07
##capsules burst this far out from the face of the cube they hit
@export var capsule_burst_offset: float = 0.15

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

@export_group("Zealot Dive")
##how fast a Zealot Drone falls into the black hole once the run's core is exposed
@export var dive_speed: float = 5.0
##how close to the center it is when it strikes the core
@export var dive_strike_radius: float = 0.6
#endregion

#region - ONREADY
@onready var model: Node3D = $Model
@onready var tether: MeshInstance3D = %Tether
#endregion

#region - STATIC
#each type's tinted copy of body_material, shared by every drone of that type
static var body_materials: Dictionary[StringName, Material] = {}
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
#Flame drones: a flame stream per tether, made as they're needed. They live in the grid's Effects node
var flames: Array[FlameJet] = []
#the strafing run being flown; null while holding on one cube (once everything burns)
var run: StrafeRuns.Run
#every cube the run burns, so other fire drones leave them alone
var run_cubes: Array[Cube] = []
#the flame damage each cube has built up since the last burn tick (keys can be freed cubes, so untyped)
var flame_damage: Dictionary = {}
var flame_tick: float = 0.0
var sweeping: bool = false
var sweep_progress: float = 0.0
var sweep_time: float = 0.0
#cubes a flame stream set on fire since the last burn tick: they weren't burning yet, so they can't crit
var lit_by_flame: Dictionary = {}
#Merchant Drones: the ladder step their cube was on when they picked it; once it goes up, they pick again
var target_step: int = 0
#Merchant Drones: where their last cube was, so they look around there for the next one
var work_pos: Vector3i = Vector3i.ZERO
var work_layer: int = -1
#Merchant Drones: another one searched the whole layer this frame, so this one waits for the next frame
var search_waiting: bool = false
#Zealot Drones: falling into the exposed core, and the core they'll strike; then gone until a new grid is up
var diving: bool = false
var dive_core: WeakRef
var dove: bool = false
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

func _exit_tree() -> void:
	#the flame streams aren't children of the drone, so they go with it here. Read as Variants: the grid may
	#have freed them already
	for i in flames.size():
		var jet: Variant = flames[i]
		if is_instance_valid(jet):
			(jet as Node).queue_free()
	flames.clear()

func _process(delta: float) -> void:
	if drone_type.martyr and process_zealot(delta):
		return
	if drone_type.attack_style == DroneTypeData.AttackStyle.FLAME:
		process_flame(delta)
		return
	var merchant := drone_type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE
	if not is_valid_cube(target) or (merchant and needs_new_cube()):
		pick_target()

	var in_range := false
	var on_core := target != null and is_core(target)
	if on_core:
		hold_core_slot(delta)
		in_range = true
	else:
		locked_on_core = false
		ease_radius(get_orbit_radius(), delta)
		var perch := get_perch_dir(target) if target else dir
		if target:
			move_toward_dir(perch, delta, settle_angle)
			in_range = dir.angle_to(perch) < attack_range
		apply_separation(delta)
		if merchant and target:
			in_range = keep_over(perch)
	place_body(on_core, target.global_position if target else grid.global_position, delta)

	#Beam drones attack once their tether has latched on (Merchants start turning their cubes); Capsule drones
	#as soon as they're in range
	var beam_drone := drone_type.attack_style == DroneTypeData.AttackStyle.BEAM or merchant
	if beam_drone:
		update_tethers(in_range, delta)
	if merchant:
		transmute(delta if in_range and tether_reveal >= 1.0 else 0.0)
	elif in_range and (tether_reveal >= 1.0 or not beam_drone):
		tick_click(delta)
	elif drone_type.attacks_in_flight:
		#the timer runs on while it flies, so it attacks the moment it gets there
		click_timer = maxf(click_timer - delta, 0.0)

#region - TARGETING
func is_core(cube: Cube) -> bool:
	return cube.position.length() < 0.01

func is_valid_cube(cube: Variant) -> bool:
	#alive and in reach (Deep Breach: a cube under the outermost layer only once a cube over it is gone)
	return is_live(cube) and (cube as Cube).is_exposed

static func is_live(cube: Variant) -> bool:
	#untyped on purpose: Restart and Abandon free every cube, and passing a freed cube
	#as a Cube argument is an error before this check could even run
	if not is_instance_valid(cube):
		return false
	var checked := cube as Cube
	return checked != null and not checked.is_broken and not checked.is_locked

func pick_target() -> void:
	if drone_type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE:
		var picked := MerchantWork.pick_cube(self)
		if picked == null and search_waiting:
			#another Merchant searched the whole layer this frame: keep on the cubes it has until the next one
			if not is_valid_cube(target):
				target = null
			return
		target = picked
		target_step = get_ladder_step(target) if target else 0
		if target and not is_core(target):
			work_pos = target.grid_pos
			work_layer = target.layer
	elif drone_type.targeting == DroneTypeData.Targeting.SPREAD:
		target = find_unlit_cube(grid.get_active_cubes())
		if target == null:
			target = pick_nearest()
	elif drone_type.targeting == DroneTypeData.Targeting.HEAVIEST:
		target = pick_best(grid.get_active_cubes(), get_cluster_hp)
	else:
		target = pick_nearest()

func pick_nearest() -> Cube:
	#the nearest cube no other drone is on: around the spot under it first, which stays quick on big grids
	var near := DroneSearch.find_nearest_cube(self)
	return near if near else pick_best(grid.get_active_cubes(), Callable())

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

func is_unlit(cube: Variant) -> bool:
	return is_valid_cube(cube) and not grid.is_burning(cube)

func get_lit_soon() -> Dictionary[Cube, bool]:
	#the cubes other fire-setting drones are headed for: their target, beams and strafing run. They'll be lit
	#by those drones, so other fire drones leave them alone
	var lit_soon: Dictionary[Cube, bool] = {}
	for child in DroneSearch.get_drones(get_parent()):
		var other := child as Drone
		if other == null or other == self or other.drone_type.burn_mult <= 0.0:
			continue
		if is_instance_valid(other.target):
			lit_soon[other.target] = true
		for cubes: Array[Cube] in [other.beam_targets, other.run_cubes]:
			#by index, so a freed cube goes straight to is_instance_valid
			for i in cubes.size():
				var cube: Variant = cubes[i]
				if is_instance_valid(cube):
					lit_soon[cube] = true
	return lit_soon

func find_unlit_cube(cubes: Array) -> Cube:
	#the nearest cube that isn't burning and no other fire-setting drone is on; null if there's none
	var lit_soon := get_lit_soon()
	var best: Cube = null
	var best_angle := INF
	for cube: Cube in cubes:
		if not is_unlit(cube) or lit_soon.has(cube):
			continue
		var angle := dir.angle_to(get_hover_dir(cube))
		if angle < best_angle:
			best = cube
			best_angle = angle
	return best

func get_cluster_hp(cube: Cube) -> float:
	#the cube's HP plus every living cube's touching it (in any open layer): what a splash centered on it could hit
	var frame := Engine.get_process_frames()
	if frame != cluster_hp_frame:
		cluster_hp_frame = frame
		cluster_hp.clear()
	if cluster_hp.has(cube):
		return cluster_hp[cube]
	var total := cube.cur_hp
	for other in grid.get_cubes_in_radius(cube.grid_pos, 1):
		if is_live(other):
			total += other.cur_hp
	cluster_hp[cube] = total
	return total

func pick_beam_targets(count: int) -> Array[Cube]:
	#the first beam (or capsule) hits the target; extra ones go to the touching cubes in its layer nearest this
	#drone, and double up on the target when there aren't enough of them. Fire-setting drones send them to
	#cubes that aren't burning first (ones no other fire drone is on before those). Merchants send theirs to
	#cubes beside theirs that they can turn along with it (see MerchantWork); on the core, all of them hold it
	var targets: Array[Cube] = [target]
	if drone_type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE:
		var mates: Array[Cube] = []
		if not is_core(target):
			mates = MerchantWork.get_mates(self, count - 1)
		for i in range(1, count):
			targets.append(mates[i - 1] if i - 1 < mates.size() else target)
		return targets
	var touching: Array[Cube] = []
	var scores: Dictionary[Cube, float] = {}
	var sets_fire := drone_type.burn_mult > 0.0
	var lit_soon: Dictionary[Cube, bool] = {}
	if sets_fire:
		lit_soon = get_lit_soon()
	for cube in grid.get_cubes_in_radius(target.grid_pos, 1):
		if cube.layer == target.layer and is_valid_cube(cube):
			touching.append(cube)
			scores[cube] = 0.0
			if sets_fire and is_unlit(cube):
				scores[cube] = 1.0 if lit_soon.has(cube) else 2.0
	touching.sort_custom(func(a: Cube, b: Cube) -> bool:
		if scores[a] != scores[b]:
			return scores[a] > scores[b]
		return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position))
	for i in range(1, count):
		targets.append(touching[i - 1] if i - 1 < touching.size() else target)
	return targets

func has_invalid_beam_target() -> bool:
	#by index, so a freed cube goes straight to is_valid_cube. A Merchant's cubes also have to stay on the step
	#its own cube was on: one that went up (or that it can't take further) gets swapped for another
	var merchant := drone_type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE and is_valid_cube(target) \
			and not is_core(target)
	for i in beam_targets.size():
		var cube: Variant = beam_targets[i]
		if not is_valid_cube(cube):
			return true
		if merchant and (not can_transmute(cube) or not is_work_step(cube)):
			return true
	return false

func get_claimed_targets() -> Dictionary[Cube, bool]:
	var claimed: Dictionary[Cube, bool] = {}
	for child in DroneSearch.get_drones(get_parent()):
		var other := child as Drone
		if other and other != self and is_instance_valid(other.target):
			claimed[other.target] = true
	return claimed

func get_hover_dir(cube: Cube) -> Vector3:
	#straight out from the center through the cube: quick, for weighing up cubes and planning runs
	if is_core(cube):
		return dir
	return cube.position.normalized()

func get_perch_dir(cube: Cube) -> Vector3:
	#where to hover to work on the cube: over its open face at orbit height (between its faces on an edge or a
	#corner), so beams go straight in through the faces that show instead of through the cubes beside it
	if is_core(cube):
		return dir
	var normal := get_open_normal(cube)
	var center := cube.position
	var along := center.dot(normal)
	var orbit := get_orbit_radius()
	#how far out along the normal the orbit is
	var out := -along + sqrt(maxf(along * along - center.length_squared() + orbit * orbit, 0.0))
	return (center + normal * out).normalized()

static func get_open_normal(cube: Cube) -> Vector3:
	#the way its open faces point: one axis on a face, two on an edge, three on a corner
	var pos := cube.grid_pos
	var normal := Vector3.ZERO
	for axis in 3:
		if absi(pos[axis]) == cube.layer:
			normal[axis] = signi(pos[axis])
	return normal.normalized()
#endregion

#region - FLAMETHROWER
func process_flame(delta: float) -> void:
	#Flame drones: while there are cubes to light, strafing runs over them one after another; once everything
	#burns (or the core is all that's left), they hover over one cube and flame it nonstop. Either way the
	#flame does damage the whole time it's on a cube
	if not sweeping and (run == null or not run.has_live_cube()):
		set_run(StrafeRuns.plan(self, Drones.get_strafe_length(), Drones.get_tether_count()))
	if run:
		strafe(delta)
	else:
		hold_fire(delta)
	tick_flame(delta)

func set_run(new_run: StrafeRuns.Run) -> void:
	run = new_run
	run_cubes.clear()
	if run:
		run_cubes = run.get_cubes()
	sweep_progress = 0.0
	beam_targets.clear()

func strafe(delta: float) -> void:
	#fly to the start of the run, then sweep along it with the flame on, burning each band of cubes (one per
	#stream) as the drone passes over it. A new run starts as soon as the drone gets to it
	locked_on_core = false
	var count := run.path.size()
	if sweeping:
		sweep_progress = minf(sweep_progress + delta / sweep_time, 1.0)
		var point := run.get_point(sweep_progress * count)
		ease_radius(point.length() + strafe_height, delta)
		dir = point.normalized()
	else:
		var start := run.get_point(0.0)
		#far runs are flown to at orbit height, clearing the layer's edges; near ones drop down to strafe
		var far := dir.angle_to(start.normalized()) > strafe_climb_angle
		ease_radius(get_orbit_radius() if far else start.length() + strafe_height, delta)
		move_toward_dir(start.normalized(), delta, 0.0)
		if dir.angle_to(start.normalized()) < strafe_start_angle and is_clear_of(start):
			sweeping = true
			sweep_time = strafe_time_per_cube * count
	#the band under the flame now; by index, so a freed cube goes straight to is_live
	var along := sweep_progress * count
	var under := clampi(floori(along), 0, count - 1)
	var current: Variant = run.path[under]
	target = null
	if is_live(current):
		target = current
	var to_world := get_parent() as Node3D
	place_body(false, to_world.to_global(run.get_point(along)), delta)
	var finished := sweeping and sweep_progress >= 1.0
	var aims: Array[Vector3] = []
	if sweeping and not finished:
		for offset in run.band_offsets[under]:
			aims.append(to_world.to_global(run.get_side_point(along, offset)))
		for cube: Variant in run.bands[under]:
			flame_on(cube, delta)
	set_flames(aims)
	if finished:
		sweeping = false
		set_run(null)

func hold_fire(delta: float) -> void:
	#nothing to light: hover over one cube (the nearest no other drone is on) and flame it nonstop, with a
	#stream per tether on it and the cubes touching it
	if not is_valid_cube(target):
		target = pick_nearest()
	if target == null:
		#the grid is empty or being rebuilt: wait at orbit height
		set_flames([])
		beam_targets.clear()
		ease_radius(get_orbit_radius(), delta)
		place_body(false, grid.global_position, delta)
		return
	var on_core := is_core(target)
	var in_range := true
	if on_core:
		hold_core_slot(delta)
	else:
		locked_on_core = false
		ease_radius(target.position.length() + strafe_height, delta)
		var hover := get_hover_dir(target)
		move_toward_dir(hover, delta, settle_angle)
		in_range = dir.angle_to(hover) < attack_range and is_clear_of(target.position)
		apply_separation(delta)
	var count := Drones.get_tether_count()
	if not in_range:
		beam_targets.clear()
	elif beam_targets.size() != count or has_invalid_beam_target() or beam_targets[0] != target:
		beam_targets = pick_beam_targets(count)
	place_body(on_core, get_beam_end(target), delta)
	var aims: Array[Vector3] = []
	for cube in beam_targets:
		aims.append(get_beam_end(cube))
		flame_on(cube, delta)
	set_flames(aims)

func flame_on(cube: Variant, delta: float) -> void:
	#a cube under a stream: it catches fire as the flame reaches it (at the type's share of a click's burn),
	#and builds up the stream's damage for as long as it stays in the flame
	if not is_live(cube):
		return
	if not flame_damage.has(cube):
		flame_damage[cube] = 0.0
		if not grid.is_burning(cube):
			lit_by_flame[cube] = true
		grid.burn_from_hit(cube, Drones.get_damage(drone_type), drone_type.burn_mult)
	flame_damage[cube] += Drones.get_flame_dps(drone_type) * delta

func tick_flame(delta: float) -> void:
	#every burn tick, each cube that was in a flame takes what it built up. With Mercenary Contracts it can crit,
	#unless the flame only just set it on fire. One number shows the total, at the cube flamed last. Cubes still
	#in the flame catch fire again, keeping their fire going
	flame_tick -= delta
	if flame_tick > 0.0:
		return
	flame_tick = maxf(flame_tick + GameState.BURN_TICK, 0.0)
	var total := 0.0
	var number_point := Vector3.ZERO
	var any_crit := false
	for cube: Variant in flame_damage:
		var amount: float = flame_damage[cube]
		if amount <= 0.0 or not is_live(cube):
			continue
		if not lit_by_flame.has(cube) and Drones.roll_crit():
			amount *= Drones.get_crit_mult()
			any_crit = true
		var point := get_beam_end(cube)
		if not (cube as Cube).take_damage(amount, LiveStats.DamageSource.DRONE):
			continue
		total += amount
		number_point = point
		if drone_type.splash:
			grid.apply_splash((cube as Cube).grid_pos, amount * GameState.splash_fraction, drone_type.burn_mult)
	flame_damage.clear()
	lit_by_flame.clear()
	if total > 0.0:
		damage_numbers.spawn_drone_number(total, number_point, any_crit, drone_type.number_color, drone_type.crit_number_color)

func set_flames(aims: Array[Vector3]) -> void:
	#a flame stream from the nose to each aim point (world space), the rest off. The streams sit in the grid's
	#Effects node, so their puffs turn with the cube when the player rotates it
	var effects := grid.get_effects_root()
	for i in range(flames.size() - 1, -1, -1):
		var jet: Variant = flames[i]
		if not is_instance_valid(jet):
			flames.remove_at(i)
	while flames.size() < aims.size():
		var jet := FLAME_SCENE.instantiate() as FlameJet
		effects.add_child(jet)
		flames.append(jet)
	var nose := effects.to_local(to_global(Vector3(0.0, 0.0, flame_nose_offset)))
	for i in flames.size():
		var on := i < aims.size()
		flames[i].set_on(on)
		if on:
			flames[i].aim(nose, effects.to_local(aims[i]))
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
func get_orbit_radius() -> float:
	#just outside the corners of the current layer
	return grid.get_visible_size() * (sqrt(3) / 2) + orbit_margin

func ease_radius(goal: float, delta: float) -> void:
	radius = lerpf(radius, goal, 1.0 - exp(-radius_smoothing * delta))

func move_toward_dir(goal: Vector3, delta: float, settle: float) -> void:
	#full speed when far away, easing to a stop `settle` radians from the goal
	var gap := dir.angle_to(goal)
	if gap <= settle:
		return
	if gap < 0.001:
		#close enough to snap: slerping between nearly parallel directions loses precision
		dir = goal
		return
	var speed := move_speed * drone_type.move_speed_mult * clampf((gap - settle) / maxf(settle, 0.05), 0.0, 1.0)
	dir = dir.slerp(goal, minf(1.0, speed * delta / gap))

func apply_separation(delta: float) -> void:
	#only the drones near this one are looked at (see DroneSearch.get_nearby)
	for other in DroneSearch.get_nearby(self, separation_angle):
		if other == self:
			continue
		var gap := dir.angle_to(other.dir)
		if gap < separation_angle:
			var push := (dir - other.dir).normalized()
			var strength := separation_strength * (1.0 - gap / separation_angle)
			dir = (dir + push * strength * delta).normalized()

func place_body(on_core: bool, look_point: Vector3, delta: float) -> void:
	#shrinks on the core, sits at its radius along its direction, and faces what it's attacking
	var goal_scale := base_model_scale * (core_drone_scale if on_core else 1.0)
	model.scale = model.scale.lerp(goal_scale, 1.0 - exp(-radius_smoothing * delta))
	position = dir * radius
	face(look_point)

func face(world_point: Vector3) -> void:
	var to_point := world_point - global_position
	if to_point.length_squared() < 0.0001:
		#right on the point, where look_at() fails: keep the facing it has
		return
	var look_dir := to_point.normalized()
	var up := Vector3.UP if absf(look_dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	look_at(world_point, up, true)

func is_clear_of(point: Vector3) -> bool:
	#Flame drones only flame from outside the cube. Drones start close to the center (inside any cube bigger
	#than 5x5x5), so a new one climbs out first, instead of flaming its way out through the cubes
	return radius > point.length() + strafe_height * 0.5
#endregion

#region - MERCHANTS
func can_transmute(cube: Variant) -> bool:
	#Merchant Drones work on plain cubes and cubes on the ladder below Diamond, never the core or Explosive Cubes.
	#With Lapidary they also polish Gem Cubes, Diamonds too
	if not is_valid_cube(cube) or is_core(cube):
		return false
	var checked := cube as Cube
	var step := GameState.CUBE_LADDER.find(checked.cube_type)
	if checked.cube_type == null or (step >= 0 and step < GameState.CUBE_LADDER.size() - 1):
		return true
	return checked.can_polish() and GameState.has_skill(Drones.LAPIDARY_SKILL)

func is_work_step(cube: Cube) -> bool:
	#the cube is on the step this Merchant's cube was on when it picked it. With Lapidary, a polished gem it turned
	#up keeps its polish (the next gem takes more clicks), so it stays on that one until it's polished too
	var step := get_ladder_step(cube)
	if step == target_step:
		return true
	return step == target_step + 1 and cube.polish_clicks > 0 and cube.can_polish() \
			and GameState.has_skill(Drones.LAPIDARY_SKILL)

static func get_ladder_step(cube: Cube) -> int:
	#how far up the ladder it is: 0 plain, 1 Copper ... 9 Diamond
	return GameState.CUBE_LADDER.find(cube.cube_type) + 1

func keep_over(perch: Vector3) -> bool:
	#true once the Merchant is right over its cube and out past the layer's corners, so its beams can go on and go
	#in through open faces. While they're on, other drones nudging it can't push it off its spot
	var off := dir.angle_to(perch)
	var hold := latch_angle * 0.9
	if tether_target == target and tether_reveal > 0.0 and off > hold:
		dir = perch.slerp(dir, hold / off)
		off = hold
	return off < latch_angle and radius > get_orbit_radius() - orbit_margin

func needs_new_cube() -> bool:
	#its cube went up a step (or can't go further). On the core it stays until the core breaks
	if is_core(target):
		return false
	return not can_transmute(target) or not is_work_step(target)

func get_other_merchants() -> Array[Drone]:
	var found: Array[Drone] = []
	for child in DroneSearch.get_drones(get_parent()):
		var other := child as Drone
		if other and other != self and other.drone_type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE:
			found.append(other)
	return found

func is_appraising() -> bool:
	#a Merchant with its beams on the core: each one adds to the credits the core pays (see CubeGrid)
	return drone_type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE and tether_reveal >= 1.0 \
			and is_valid_cube(target) and is_core(target)

func get_work_pulse(cube: Variant) -> float:
	#where a Merchant beam's pulse is: how far its cube is through the step (or polish click), none on the core
	if tether_reveal < 1.0 or not can_transmute(cube):
		return -1.0
	return grid.get_work_fraction(cube)

func transmute(delta: float) -> void:
	#every beam adds its time to its cube's step; once the beams on a cube have built up enough, it turns into
	#the next type (see CubeGrid.add_transmute_time)
	if delta <= 0.0:
		return
	for i in beam_targets.size():
		var cube: Variant = beam_targets[i]
		if can_transmute(cube):
			grid.add_transmute_time(cube, delta)
#endregion

#region - ZEALOTS
func process_zealot(delta: float) -> bool:
	#true while the Zealot is diving or gone, so it does nothing else. It dives as soon as the run's core is all
	#that's left, and comes back once a new grid is up (the next run, or Restart)
	if dove:
		if grid.active_layer > 0:
			come_back()
			return false
		return true
	if not diving:
		var core := grid.get_exposed_core()
		if core == null:
			return false
		start_dive(core)
	dive(delta)
	return true

func start_dive(core: Cube) -> void:
	diving = true
	dive_core = weakref(core)
	target = null
	tether_target = null
	tether_reveal = 0.0
	beam_targets.clear()
	hide_beams()

func dive(delta: float) -> void:
	#straight down into the center, shrinking as it goes: it strikes the core on the way in, then it's gone
	radius = move_toward(radius, 0.0, dive_speed * delta)
	model.scale = base_model_scale * clampf(radius / core_ring_radius, 0.05, 1.0)
	position = dir * radius
	face(grid.global_position)
	if dive_core and radius <= dive_strike_radius:
		strike_core()
		dive_core = null
	if radius <= 0.05:
		visible = false
		diving = false
		dove = true

func strike_core() -> void:
	#a share of the core's max HP, whatever the drone upgrades (another Zealot may have broken it already)
	var core: Variant = dive_core.get_ref()
	if not is_live(core):
		return
	var damage := (core as Cube).max_hp * Drones.ZEALOT_CORE_DAMAGE
	if (core as Cube).take_damage(damage, LiveStats.DamageSource.DRONE):
		damage_numbers.spawn_drone_number(damage, global_position, false, drone_type.number_color,
				drone_type.crit_number_color)

func come_back() -> void:
	dove = false
	visible = true
	model.scale = base_model_scale
	radius = get_orbit_radius()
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
		#a new target: the beams grow out again from the drone. Merchants' beams swing straight over to their
		#next cubes instead (they're close by, and they move on often)
		tether_target = target
		if drone_type.attack_style != DroneTypeData.AttackStyle.TRANSMUTE:
			tether_reveal = 0.0
		beam_targets = pick_beam_targets(count)
	elif beam_targets.size() != count or has_invalid_beam_target():
		beam_targets = pick_beam_targets(count)
	tether_reveal = minf(tether_reveal + delta / tether_grow_time, 1.0)

	# The pulse leaves the drone so it reaches the cube exactly when the click lands. A Merchant's crawls down each
	# beam as its cube's step builds up, reaching the cube as it turns up
	var merchant := drone_type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE
	var travel := minf(pulse_travel_time, Drones.get_interval(drone_type) * 0.8)
	var pulse := 1.0 - click_timer / travel if click_timer <= travel and tether_reveal >= 1.0 else -1.0
	for i in beams.size():
		if i < beam_targets.size():
			var beam_pulse := get_work_pulse(beam_targets[i]) if merchant else pulse
			draw_beam(beams[i], beam_materials[i], beam_targets[i], beam_pulse, get_beam_slot(i))
		else:
			beams[i].visible = false

func get_beam_slot(index: int) -> Vector2i:
	#which of the beams on its cube this one is (x), out of how many (y)
	var slot := Vector2i.ZERO
	for i in beam_targets.size():
		if beam_targets[i] == beam_targets[index]:
			if i < index:
				slot.x += 1
			slot.y += 1
	return slot

func draw_beam(beam: MeshInstance3D, material: ShaderMaterial, cube: Cube, pulse: float, slot: Vector2i) -> void:
	var from := global_position
	var span := get_beam_end(cube) - from
	if slot.y > 1:
		#beams sharing a cube land spread out around its middle, so each one shows
		var across := get_beam_sides(span.normalized())
		var angle := TAU * slot.x / slot.y + PI / 4.0
		span += (across[0] * cos(angle) + across[1] * sin(angle)) * tether_spread
	var length := span.length()
	if length < 0.01:
		beam.visible = false
		return
	beam.visible = true

	# Stretch the beam's local Y axis from the drone to the cube; X and Z stay 1 unit wide.
	var along := span / length
	var sides := get_beam_sides(along)
	var side := sides[0]
	var forward := sides[1]
	beam.global_transform = Transform3D(Basis(side, along * length, forward), from + span * 0.5)
	material.set_shader_parameter("reveal", tether_reveal)
	material.set_shader_parameter("end_fade", core_tether_fade if is_core(cube) else 0.0)
	material.set_shader_parameter("pulse", pulse)

static func get_beam_sides(along: Vector3) -> Array[Vector3]:
	#two directions square to the beam and each other
	var side := along.cross(Vector3.UP)
	if side.length() < 0.01:
		side = along.cross(Vector3.RIGHT)
	side = side.normalized()
	return [side, side.cross(along)]

func get_beam_end(cube: Cube) -> Vector3:
	#beams to the core stop inside the black hole's shadow instead of crossing it to the center. Merchants' beams
	#stop on the open face of their cube that faces the drone, so they never cut through a cube beside it
	if is_core(cube):
		return get_core_end(cube.global_position)
	if drone_type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE:
		return grid.to_global(get_open_face_point(cube))
	return cube.global_position

func get_open_face_point(cube: Cube) -> Vector3:
	#the middle of the cube's open face that faces this drone most, in grid space (the drones sit at its center)
	var to_drone := position - cube.position
	var facing := -1
	var reach := -INF
	for axis in 3:
		if absi(cube.grid_pos[axis]) == cube.layer and to_drone[axis] * signi(cube.grid_pos[axis]) > reach:
			facing = axis
			reach = to_drone[axis] * signi(cube.grid_pos[axis])
	var point := cube.position
	if facing >= 0:
		point[facing] += signi(cube.grid_pos[facing]) * CubeGrid.CUBE_SPACING * 0.5
	return point

func get_core_end(center: Vector3) -> Vector3:
	var outward := global_position - center
	if outward.length() <= core_tether_end_radius:
		return center
	return center + outward.normalized() * core_tether_end_radius

func tick_click(delta: float) -> void:
	click_timer -= delta
	if click_timer > 0.0:
		return
	click_timer = Drones.get_interval(drone_type)
	if drone_type.attack_style == DroneTypeData.AttackStyle.CAPSULE:
		launch_capsules(pick_beam_targets(Drones.get_tether_count()))
		return
	#every beam hits its own cube; beams that doubled up on the target hit it again. A hit can finish the run or
	#put a new layer up, so this works on a copy
	for cube in beam_targets.duplicate():
		if is_valid_cube(cube):
			hit(cube)

func hit(cube: Cube) -> void:
	var is_crit := Drones.roll_crit()
	#on the core, numbers pop where each beam meets the black hole, so they don't stack in the middle
	land_hit(grid, damage_numbers, drone_type, cube, Drones.get_damage(drone_type, is_crit), is_crit, get_beam_end(cube))

static func land_hit(on_grid: CubeGrid, numbers: DamageNumbers, type: DroneTypeData, cube: Cube, damage: float,
		is_crit: bool, number_point: Vector3) -> void:
	#one drone hit: the damage, its number, the type's splash and fire
	if not cube.take_damage(damage, LiveStats.DamageSource.DRONE):
		return
	numbers.spawn_drone_number(damage, number_point, is_crit, type.number_color, type.crit_number_color)
	if type.splash:
		on_grid.apply_splash(cube.grid_pos, damage * GameState.splash_fraction, type.burn_mult)
	on_grid.burn_from_hit(cube, damage, type.burn_mult)
#endregion

#region - CAPSULES
func launch_capsules(targets: Array[Cube]) -> void:
	#one capsule per tether, a moment apart; each rolls its own crit now and lands its hit when it bursts
	var effects := grid.get_effects_root()
	var center := effects.to_local(grid.global_position)
	for i in targets.size():
		var cube := targets[i]
		var is_crit := Drones.roll_crit()
		var damage := Drones.get_damage(drone_type, is_crit)
		var shot := CAPSULE_SCENE.instantiate() as CapsuleShot
		effects.add_child(shot)
		var start := effects.to_local(global_position)
		var end := effects.to_local(get_burst_point(cube))
		shot.launch(start, end, end - center, make_capsule_impact(grid, damage_numbers, drone_type, cube, damage, is_crit),
			i * capsule_stagger)

func get_burst_point(cube: Cube) -> Vector3:
	#just outside the cube, where a line from its center to the drone leaves it (or where a beam would meet
	#the core). Worked out in grid space, where the cube's faces line up with the axes
	if is_core(cube):
		return get_beam_end(cube)
	var toward := (position - cube.position).normalized()
	var widest := maxf(absf(toward.x), maxf(absf(toward.y), absf(toward.z)))
	var leave := CubeGrid.CUBE_SPACING * 0.5 / maxf(widest, 0.01)
	return (get_parent() as Node3D).to_global(cube.position + toward * (leave + capsule_burst_offset))

static func make_capsule_impact(on_grid: CubeGrid, numbers: DamageNumbers, type: DroneTypeData, cube: Cube,
		damage: float, is_crit: bool) -> Callable:
	#what a capsule does when it bursts. Made in a static function so it holds no drone, and still lands if
	#its drone is sold mid-flight. If its cube broke first, the blast still splashes the cubes around it;
	#if the grid was rebuilt (Restart, Abandon, a new run), it does nothing
	#the cube is held weakly, so a cube freed in flight (Restart, a new layer) reads as null instead of an error
	var struck: WeakRef = weakref(cube)
	var grid_pos := cube.grid_pos
	var generation := on_grid.grid_generation
	return func(burst_point: Vector3) -> void:
		if not is_instance_valid(on_grid) or on_grid.grid_generation != generation:
			return
		var still_there: Variant = struck.get_ref()
		if is_live(still_there):
			land_hit(on_grid, numbers, type, still_there, damage, is_crit, burst_point)
		elif type.splash:
			on_grid.apply_splash(grid_pos, damage * GameState.splash_fraction, type.burn_mult)
#endregion
