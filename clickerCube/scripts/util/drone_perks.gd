class_name DronePerks
extends RefCounted
#the Cosmic Perks that change how one drone type works: Afterburners (Incendiary), Carpet Bombing (Explosive),
#Combined Arms' core damage (Basic), and Focus Fire (every damage drone on the cube you clicked). Abduction
#(Merchant) is in GridWork, Resurrection (Zealot) in ZealotDive, Hatching in GridPerks. Everything is static

#region - CONSTS
#Afterburners: extra flame streams, how much faster they fly, and how many times as often they burn
const AFTERBURNERS_TETHERS: int = 1
const AFTERBURNERS_SPEED: float = 1.5
const AFTERBURNERS_RATE: float = 2.0
#Carpet Bombing: extra capsules, how much further out they orbit, how far their splash reaches (cubes), and how far
#apart (in cubes) the extra capsules land, looked for within SPREAD_REACH of the target
const CARPET_TETHERS: int = 2
const CARPET_ORBIT: float = 1.4
const CARPET_SPLASH_RADIUS: int = 2
const CARPET_SPREAD_GAP: int = 3
const CARPET_SPREAD_REACH: int = 5
#Combined Arms: what a Basic Drone hit adds on the core, as a share of its max HP
const BASIC_CORE_SHARE: float = 0.0025
#Abduction: how long a beamed-up Diamond takes to rise into the Merchant, and how small it gets on the way
const ABDUCT_RISE_SECONDS: float = 0.4
const ABDUCT_END_SCALE: float = 0.15
#endregion

#region - TYPE STATS
static func get_extra_tethers(type: DroneTypeData) -> int:
	if type == Drones.INCENDIARY and CosmicPerks.has(CosmicPerks.AFTERBURNERS):
		return AFTERBURNERS_TETHERS
	if type == Drones.EXPLOSIVE and CosmicPerks.has(CosmicPerks.CARPET_BOMBING):
		return CARPET_TETHERS
	return 0

static func get_attack_mult(type: DroneTypeData) -> float:
	#how many times as often it attacks
	if type == Drones.INCENDIARY and CosmicPerks.has(CosmicPerks.AFTERBURNERS):
		return AFTERBURNERS_RATE
	return 1.0

static func get_move_mult(type: DroneTypeData) -> float:
	if type == Drones.INCENDIARY and CosmicPerks.has(CosmicPerks.AFTERBURNERS):
		return AFTERBURNERS_SPEED
	return 1.0

static func get_orbit_mult(type: DroneTypeData) -> float:
	if type == Drones.EXPLOSIVE and CosmicPerks.has(CosmicPerks.CARPET_BOMBING):
		return CARPET_ORBIT
	return 1.0

static func is_carpet_bombing(type: DroneTypeData) -> bool:
	return type == Drones.EXPLOSIVE and CosmicPerks.has(CosmicPerks.CARPET_BOMBING)

static func get_core_bonus(type: DroneTypeData, cube: Cube) -> float:
	#Combined Arms: a Basic Drone hit on the core takes a share of its max HP on top
	if type == Drones.BASIC and cube.layer == 0 and CosmicPerks.has(CosmicPerks.COMBINED_ARMS):
		return cube.max_hp * BASIC_CORE_SHARE
	return 0.0
#endregion

#region - TARGETS
static func pick_spread_targets(drone: Drone, count: int) -> Array[Cube]:
	#Carpet Bombing: the first capsule hits the target, the rest land on cubes in its layer at least a few cubes from
	#it and from each other, so their blasts don't overlap (doubling up on the target when there's no room)
	var target := drone.target
	var targets: Array[Cube] = [target]
	var pool := drone.grid.get_cubes_in_radius(target.grid_pos, CARPET_SPREAD_REACH)
	pool.shuffle()
	for cube in pool:
		if targets.size() >= count:
			break
		if cube.layer != target.layer or not drone.is_valid_cube(cube):
			continue
		var clear := true
		for placed in targets:
			var gap := (cube.grid_pos - placed.grid_pos).abs()
			if maxi(gap.x, maxi(gap.y, gap.z)) < CARPET_SPREAD_GAP:
				clear = false
				break
		if clear:
			targets.append(cube)
	while targets.size() < count:
		targets.append(target)
	return targets

static func abduct(drone: Drone, cube: Cube) -> void:
	#Abduction (a Cosmic Perk): the Diamond rises into the Merchant like a cow into a UFO, shrinking on the way, and
	#breaks for twice its credits. A copy of it does the rising, so the real cube can go right away
	var grid := drone.grid
	grid.work.progress.erase(cube)
	var shown := cube.visible
	var value := grid.get_cube_value(cube) * grid.payout_mult
	cube.visible = false
	#far more than it has, so no damage cut leaves it standing
	if not cube.take_damage(cube.cur_hp * 1000.0 + 1.0, LiveStats.DamageSource.DRONE):
		cube.visible = shown
		return
	grid.pending_credits += value * (GridWork.ABDUCT_PAYOUT - 1.0)
	if shown:
		rise_into(drone, cube.model)

static func rise_into(drone: Drone, model: Node3D) -> void:
	#a copy of the cube's model, flying up into the drone (following it) as it shrinks, then gone
	var ghost := model.duplicate() as Node3D
	drone.grid.add_child(ghost)
	ghost.global_transform = model.global_transform
	var start := ghost.global_position
	var start_scale := ghost.scale
	var ufo: WeakRef = weakref(drone)
	var fly := func(t: float) -> void:
		var live: Variant = ufo.get_ref()
		var goal: Vector3 = (live as Drone).global_position if is_instance_valid(live) else start
		ghost.global_position = start.lerp(goal, t * t)
		ghost.scale = start_scale * lerpf(1.0, ABDUCT_END_SCALE, t)
	var tween := ghost.create_tween()
	tween.tween_method(fly, 0.0, 1.0, ABDUCT_RISE_SECONDS)
	tween.tween_callback(ghost.queue_free)

static func get_focus(drone: Drone) -> Cube:
	#Focus Fire: the cube you clicked last, for drones that hit with beams or capsules (flame drones keep to their
	#runs, Merchants to their work), until it breaks
	if not CosmicPerks.has(CosmicPerks.FOCUS_FIRE):
		return null
	var style := drone.drone_type.attack_style
	if style != DroneTypeData.AttackStyle.BEAM and style != DroneTypeData.AttackStyle.CAPSULE:
		return null
	var focus: Variant = drone.grid.focus_target
	if not drone.is_valid_cube(focus):
		return null
	return focus as Cube
#endregion
