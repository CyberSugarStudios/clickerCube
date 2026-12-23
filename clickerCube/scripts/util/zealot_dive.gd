class_name ZealotDive
extends RefCounted
#Zealot Drones: once the run's core is all that's left, they dive into it, strike it on the way in, and come back
#with the next grid. Everything here is static

#Resurrection (a Cosmic Perk): how long a returning Zealot takes to grow back in at its orbit before it dives again
const RISE_SECONDS: float = 0.6

static func process_zealot(drone: Drone, delta: float) -> bool:
	#true while the Zealot is diving or gone, so it does nothing else. It dives as soon as the core is all that's left
	#(run 1's lone first core too), and comes back once a new grid is up (the grid growing, the next run, or
	#Restart)
	if drone.dove:
		if drone.grid.active_layer > 0:
			come_back(drone)
			return false
		if can_resurrect(drone):
			rise(drone)
		return true
	if drone.rise_left > 0.0:
		#Resurrection: it grows back in where it orbits, then dives again
		drone.rise_left = maxf(drone.rise_left - delta, 0.0)
		drone.model.scale = drone.base_model_scale * maxf(1.0 - drone.rise_left / RISE_SECONDS, 0.01)
		drone.position = drone.dir * drone.radius
		drone.face(drone.grid.global_position)
		return true
	if not drone.diving:
		var core := drone.grid.get_lone_core()
		if core == null:
			return false
		start_dive(drone, core)
	dive(drone, delta)
	return true

static func start_dive(drone: Drone, core: Cube) -> void:
	drone.diving = true
	drone.dive_core = weakref(core)
	drone.target = null
	drone.tether_target = null
	drone.tether_reveal = 0.0
	drone.beam_targets.clear()
	drone.hide_beams()

static func dive(drone: Drone, delta: float) -> void:
	#straight down into the center, shrinking as it goes: it strikes the core on the way in, then it's gone
	drone.radius = move_toward(drone.radius, 0.0, drone.dive_speed * delta)
	drone.model.scale = drone.base_model_scale * clampf(drone.radius / drone.core_ring_radius, 0.05, 1.0)
	drone.position = drone.dir * drone.radius
	drone.face(drone.grid.global_position)
	if drone.dive_core and drone.radius <= drone.dive_strike_radius:
		strike_core(drone)
		drone.dive_core = null
	if drone.radius <= 0.05:
		drone.visible = false
		drone.diving = false
		drone.dove = true
		drone.dove_msec = Time.get_ticks_msec()

static func can_resurrect(drone: Drone) -> bool:
	#Resurrection (a Cosmic Perk): a while after diving, the Zealot comes back and can dive into the core again
	if not CosmicPerks.has(CosmicPerks.RESURRECTION) or drone.grid.get_lone_core() == null:
		return false
	return Time.get_ticks_msec() - drone.dove_msec >= CosmicPerks.get_value(CosmicPerks.RESURRECTION) * 1000.0

static func strike_core(drone: Drone) -> void:
	#a share of the core's max HP, whatever the drone upgrades (another Zealot may have broken it already)
	var core: Variant = drone.dive_core.get_ref()
	if not Drone.is_live(core):
		return
	var damage := (core as Cube).max_hp * Drones.ZEALOT_CORE_DAMAGE
	if (core as Cube).take_damage(damage, LiveStats.DamageSource.DRONE):
		drone.damage_numbers.spawn_drone_number(damage, drone.global_position, false, drone.drone_type.number_color,
				drone.drone_type.crit_number_color)

static func rise(drone: Drone) -> void:
	#Resurrection: it shows up again at its orbit, tiny, and grows back in (see process_zealot)
	come_back(drone)
	#not quite zero: a zero scale can't be inverted
	drone.model.scale = drone.base_model_scale * 0.01
	drone.position = drone.dir * drone.radius
	drone.rise_left = RISE_SECONDS

static func come_back(drone: Drone) -> void:
	drone.rise_left = 0.0
	drone.dove = false
	drone.visible = true
	drone.model.scale = drone.base_model_scale
	drone.radius = drone.get_orbit_radius()
