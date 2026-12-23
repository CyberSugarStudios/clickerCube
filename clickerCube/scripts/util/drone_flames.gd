class_name DroneFlames
extends RefCounted
#Flame drones: strafing runs over cubes that aren't burning yet (see StrafeRuns), or holding a stream on one cube
#once everything burns, and the flame streams and damage that go with them. Everything here is static

#the quickest a hovering flame lands its hits (seconds apart); a bigger speed-up than that makes each hit bigger
const MIN_HOLD_TICK: float = 0.05

static func process_flame(drone: Drone, delta: float) -> void:
	#Flame drones: while there are cubes to light, strafing runs over them one after another; once everything
	#burns (or the core is all that's left), they hover over one cube and flame it nonstop. Either way the
	#flame does damage the whole time it's on a cube, landing it as a hit every burn tick. Hovering, the hits come
	#faster (half your crit multiplier, all of it with Mercenary Contracts), each as big as a strafing one.
	#Pyromania (a Cosmic Perk) makes every flame hit harder and land faster for each cube on fire
	#a run with no cube left standing ahead of the flame (its layer was cleared and a new one opened, or the rest
	#of it broke) is dropped right away, even partway through the sweep, and the next one is planned this frame
	if drone.run and not drone.run.has_live_cube(get_band_under(drone)):
		drone.sweeping = false
		set_run(drone, null)
	if drone.run == null:
		set_run(drone, StrafeRuns.plan(drone, Drones.get_strafe_length(), Drones.get_type_tethers(drone.drone_type)))
	var power := CosmicPerks.get_pyromania_mult(drone.grid.fires.burns.size())
	var speed := power
	if drone.run:
		strafe(drone, delta, power)
	else:
		speed = Drones.get_flame_hold_mult() * power
		hold_fire(drone, delta, speed, power)
	tick_flame(drone, delta, speed)

static func get_band_under(drone: Drone) -> int:
	#the path index under the flame partway through a sweep; 0 before the sweep starts (the whole run is ahead)
	if not drone.sweeping or drone.run == null:
		return 0
	return clampi(floori(drone.sweep_progress * drone.run.path.size()), 0, drone.run.path.size() - 1)

static func set_run(drone: Drone, new_run: StrafeRuns.Run) -> void:
	drone.run = new_run
	drone.run_cubes.clear()
	if drone.run:
		drone.run_cubes = drone.run.get_cubes()
	drone.sweep_progress = 0.0
	drone.beam_targets.clear()

static func strafe(drone: Drone, delta: float, power: float = 1.0) -> void:
	#fly to the start of the run, then sweep along it with the flame on, burning each band of cubes (one per
	#stream) as the drone passes over it. A new run starts as soon as the drone gets to it. power (Pyromania) makes
	#the flame land that many times as often, each hit that many times as big
	drone.locked_on_core = false
	var count := drone.run.path.size()
	if drone.sweeping:
		drone.sweep_progress = minf(drone.sweep_progress + delta / drone.sweep_time, 1.0)
		var point := drone.run.get_point(drone.sweep_progress * count)
		drone.ease_radius(point.length() + drone.strafe_height, delta)
		drone.dir = point.normalized()
	else:
		var start := drone.run.get_point(0.0)
		#far runs are flown to at orbit height, clearing the layer's edges; near ones drop down to strafe
		var far := drone.dir.angle_to(start.normalized()) > drone.strafe_climb_angle
		drone.ease_radius(drone.get_orbit_radius() if far else start.length() + drone.strafe_height, delta)
		drone.move_toward_dir(start.normalized(), delta, 0.0)
		if drone.dir.angle_to(start.normalized()) < drone.strafe_start_angle and drone.is_clear_of(start):
			drone.sweeping = true
			drone.sweep_time = drone.strafe_time_per_cube * count / DronePerks.get_move_mult(drone.drone_type)
	#the band under the flame now; by index, so a freed cube goes straight to is_live
	var along := drone.sweep_progress * count
	var under := clampi(floori(along), 0, count - 1)
	var current: Variant = drone.run.path[under]
	drone.target = null
	if Drone.is_live(current):
		drone.target = current
	var to_world := drone.get_parent() as Node3D
	drone.place_body(false, to_world.to_global(drone.run.get_point(along)), delta)
	var finished := drone.sweeping and drone.sweep_progress >= 1.0
	var aims: Array[Vector3] = []
	if drone.sweeping and not finished:
		for offset in drone.run.band_offsets[under]:
			aims.append(to_world.to_global(drone.run.get_side_point(along, offset)))
		for cube: Variant in drone.run.bands[under]:
			flame_on(drone, cube, delta, power, power)
	set_flames(drone, aims)
	if finished:
		drone.sweeping = false
		set_run(drone, null)

static func hold_fire(drone: Drone, delta: float, speed: float, power: float = 1.0) -> void:
	#nothing to light: hover over one cube (the nearest no other drone is on) and flame it nonstop, with a
	#stream per tether on it and the cubes touching it, each hitting `speed` times as often as a strafing one, and
	#each hit `power` times as big (Pyromania)
	if not drone.is_valid_cube(drone.target):
		drone.target = drone.pick_nearest()
	if drone.target == null:
		#the grid is empty or being rebuilt: wait at orbit height
		set_flames(drone, [])
		drone.beam_targets.clear()
		drone.ease_radius(drone.get_orbit_radius(), delta)
		drone.place_body(false, drone.grid.global_position, delta)
		return
	var on_core := drone.is_core(drone.target)
	var in_range := true
	if on_core:
		drone.hold_core_slot(delta)
	else:
		drone.locked_on_core = false
		drone.ease_radius(drone.target.position.length() + drone.strafe_height, delta)
		var hover := drone.get_hover_dir(drone.target)
		drone.move_toward_dir(hover, delta, drone.settle_angle)
		in_range = drone.dir.angle_to(hover) < drone.attack_range and drone.is_clear_of(drone.target.position)
		drone.apply_separation(delta)
	var count := Drones.get_type_tethers(drone.drone_type)
	if not in_range:
		drone.beam_targets.clear()
	elif drone.beam_targets.size() != count or drone.has_invalid_beam_target() or drone.beam_targets[0] != drone.target:
		drone.beam_targets = drone.pick_beam_targets(count)
	drone.place_body(on_core, drone.get_beam_end(drone.target), delta)
	var aims: Array[Vector3] = []
	for cube in drone.beam_targets:
		aims.append(drone.get_beam_end(cube))
		flame_on(drone, cube, delta, speed, power)
	set_flames(drone, aims)

static func flame_on(drone: Drone, cube: Variant, delta: float, speed: float = 1.0, power: float = 1.0) -> void:
	#a cube under a stream: it catches fire as the flame reaches it (at the type's share of a click's burn),
	#and builds up the stream's damage for as long as it stays in the flame. speed is how many times faster than a
	#plain strafing stream it lands its hits (see tick_flame), and power how many times bigger each hit is
	if not Drone.is_live(cube):
		return
	if not drone.flame_damage.has(cube):
		drone.flame_damage[cube] = 0.0
		drone.grid.fires.burn_from_hit(cube, Drones.get_damage(drone.drone_type), drone.drone_type.burn_mult)
	drone.flame_damage[cube] += Drones.get_flame_dps(drone.drone_type) * speed * power * delta

static func tick_flame(drone: Drone, delta: float, speed: float = 1.0) -> void:
	#every burn tick (speed times as often while hovering), each cube that was in a flame takes what it built up
	#as one hit (flames never crit). One number shows the total, at the cube flamed last. Cubes still in the flame
	#catch fire again on the next hit, keeping their fire going
	drone.flame_tick -= delta
	if drone.flame_tick > 0.0:
		return
	drone.flame_tick = maxf(drone.flame_tick + maxf(GameState.BURN_TICK / speed, MIN_HOLD_TICK), 0.0)
	var total := 0.0
	var number_point := Vector3.ZERO
	for cube: Variant in drone.flame_damage:
		var amount: float = drone.flame_damage[cube]
		if amount <= 0.0 or not Drone.is_live(cube):
			continue
		var point := drone.get_beam_end(cube)
		if not (cube as Cube).take_damage(amount, LiveStats.DamageSource.DRONE):
			continue
		total += amount
		number_point = point
		if drone.drone_type.splash:
			drone.grid.apply_splash((cube as Cube).grid_pos, amount * GameState.splash_fraction, drone.drone_type.burn_mult)
	drone.flame_damage.clear()
	if total > 0.0:
		drone.damage_numbers.spawn_drone_number(total, number_point, false, drone.drone_type.number_color, drone.drone_type.crit_number_color)

static func set_flames(drone: Drone, aims: Array[Vector3]) -> void:
	#a flame stream from the nose to each aim point (world space), the rest off. The streams sit in the grid's
	#Effects node, so their puffs turn with the cube when the player rotates it
	var effects := drone.grid.get_effects_root()
	for i in range(drone.flames.size() - 1, -1, -1):
		var jet: Variant = drone.flames[i]
		if not is_instance_valid(jet):
			drone.flames.remove_at(i)
	while drone.flames.size() < aims.size():
		var jet := Drone.FLAME_SCENE.instantiate() as FlameJet
		effects.add_child(jet)
		drone.flames.append(jet)
	var nose := effects.to_local(drone.to_global(Vector3(0.0, 0.0, drone.flame_nose_offset)))
	for i in drone.flames.size():
		var on := i < aims.size()
		drone.flames[i].set_on(on)
		if on:
			drone.flames[i].aim(nose, effects.to_local(aims[i]))
