extends RefCounted
class_name OfflineSim
#works out what the game would have done if it had been left running, with nobody clicking, while you were away:
#drone hits (a hit bigger than its cube is wasted past it), Explosive Drone splash, Incendiary flames and the
#fires they keep lit, exploding cubes, Tithe, Metal and Gem Cubes, Bounty, Motherlode, Golden Core, and Merchant
#and Zealot Drones. Layers clear and runs finish at that pace, paying their Core Shards and going on as with
#Auto-Continue (never Collapsing). It goes layer by layer with averages instead of playing every hit, so a whole
#day away takes a moment. The cube really moves on; offline efficiency only cuts what it pays (see OfflinePopup)

#region - CONSTS
#tuned against the real game left idle (tests/offline_check). The share of drone attacks that land, after flying
#between cubes, growing their beams and picking new targets
const DRONE_UPTIME: float = 0.9
#seconds drones lose at each new layer, flying in and finding their first targets
const LAYER_OVERHEAD: float = 0.6
#how many of a cube's neighbors in its layer are still standing when it's hit, on average over the layer
const LIVE_NEIGHBOR_SHARE: float = 0.5
#the same for Explosive Drone capsules, which aim for the most HP around: most neighbors are there while the
#splash only chips them, fewer once it breaks them outright
const CAPSULE_NEIGHBOR_SHARE: float = 0.9
const CAPSULE_KILLING_SHARE: float = 0.45
#seconds an Incendiary Drone's flame takes to cross a cube while strafing, and flies between strafes
const STRAFE_SECONDS_PER_CUBE: float = 0.2
const STRAFE_TRAVEL_SECONDS: float = 0.15
#the share of Merchant Drones' ladder steps that pay off: they lose time flying between cubes, and other drones
#break cubes before the Merchants get to them
const MERCHANT_YIELD: float = 0.7
#fires that spread more than they die out still can't outnumber this many times the ones lit
const MAX_SPREAD_MULT: float = 20.0
#how long Auto-Continue waits between runs
const RUN_GAP_SECONDS: float = 1.5
#a safety stop for the layer loop
const MAX_LAYERS: int = 500000
#endregion

##what the time away came to. Credits are before your credit bonus and offline efficiency
class Result:
	var seconds: float = 0.0
	var drone_credits: float = 0.0
	var tithe_credits: float = 0.0
	var shards: Array[int] = [0, 0, 0]
	var runs_finished: int = 0
	var layers_cleared: int = 0
	#where the cube ends up: the run, its grid size and layer, and how much of that layer is broken (0 to 1)
	var run_number: int = 1
	var grid_size: int = 1
	var layer: int = 0
	var layer_progress: float = 0.0
	#the black hole the run it ends in pays from (kept from before if no run finished)
	var run_lean: CoreShards.Kind = CoreShards.Kind.RED
	var run_seed: int = 0

	func get_credits() -> float:
		return drone_credits + tithe_credits

	func has_progress() -> bool:
		return runs_finished > 0 or layers_cleared > 0 or layer_progress > 0.0

##the average new cube, from the type rolls: worked out once, as it's the same at every depth
class Mix:
	var hp_mult: float = 1.0
	var value_mult: float = 1.0
	#the last cube of a layer (Motherlode)
	var last_hp_mult: float = 1.0
	var last_value_mult: float = 1.0
	#Explosive Cubes, as a share of all cubes
	var blast_share: float = 0.0
	#the core (Golden Core)
	var core_hp_mult: float = 1.0
	var core_value_mult: float = 1.0

##one layer, from those averages
class Layer:
	var count: int = 1
	var cube_hp: float = 0.0
	var hp: float = 0.0
	#what breaking every cube pays, and what the cubes are worth by type alone (no Bounty or Scorched Earth)
	var value: float = 0.0
	var type_value: float = 0.0
	#damage exploding cubes deal to the rest as they break, which the drones don't have to
	var blast_damage: float = 0.0
	#what Merchant Drones add to type_value by the time the layer breaks
	var merchant_value: float = 0.0

	func get_average_value() -> float:
		#what Tithe pays its rate of each second: Merchant Drones' cubes count half, as they turn over the layer
		return (type_value - merchant_value * 0.5) / count

static func simulate(grid: CubeGrid, seconds: float) -> Result:
	var result := Result.new()
	result.seconds = seconds
	result.run_number = GameState.run_number
	result.grid_size = grid.grid_size
	result.layer = grid.active_layer
	result.run_lean = GameState.run_lean
	result.run_seed = GameState.run_seed
	if grid.active_layer < 0 or seconds <= 0.0:
		return result
	var mix := get_mix(grid)
	var max_hp := grid.get_active_layer_max_hp()
	var done := clampf(1.0 - grid.get_active_layer_hp() / max_hp, 0.0, 1.0) if max_hp > 0.0 else 0.0
	var time_left := seconds
	for _i in MAX_LAYERS:
		@warning_ignore("integer_division")
		var layer := get_layer(grid, mix, result.grid_size / 2, result.layer)
		if result.layer == 0 and result.grid_size >= get_max_grid_size(result.run_number):
			add_zealots(layer)
		var tithe := layer.get_average_value() * GameState.tithe_rate
		var layer_time := get_layer_time(layer)
		var needed := layer_time * (1.0 - done)
		if needed > time_left:
			#the time runs out partway through this layer
			var share := time_left / layer_time if layer_time < INF else 0.0
			result.drone_credits += layer.value * share
			result.tithe_credits += tithe * time_left
			result.layer_progress = clampf(done + share, 0.0, 1.0)
			break
		result.drone_credits += layer.value * (1.0 - done)
		result.tithe_credits += tithe * needed
		time_left -= needed
		done = 0.0
		result.layers_cleared += 1
		result.layer -= 1
		if result.layer < 0:
			if result.grid_size < get_max_grid_size(result.run_number):
				#run 1 grows from a single cube to its full size
				result.grid_size += 2
			else:
				finish_run(result)
				time_left -= RUN_GAP_SECONDS
			@warning_ignore("integer_division")
			result.layer = result.grid_size / 2
		if time_left <= 0.0:
			break
	return result

static func finish_run(result: Result) -> void:
	#the core broke: the run pays its Core Shards (with one for each Zealot Drone) and the next one starts in a
	#random black hole, as with Auto-Continue
	var paid := CoreShards.get_mix(result.run_number, result.run_lean, result.run_seed)
	for kind in paid.size():
		result.shards[kind] += paid[kind]
	result.runs_finished += 1
	result.run_number += 1
	result.run_lean = CoreShards.get_random_lean()
	result.run_seed = randi()
	result.grid_size = get_max_grid_size(result.run_number)

static func get_max_grid_size(run: int) -> int:
	return run * 2 + 1

#region - CUBES
static func get_mix(grid: CubeGrid) -> Mix:
	var mix := Mix.new()
	var odds := get_type_odds()
	mix.hp_mult = 0.0
	mix.value_mult = 0.0
	for cube_type: CubeTypeData in odds:
		var share: float = odds[cube_type]
		mix.hp_mult += share * get_hp_mult(cube_type)
		mix.value_mult += share * get_value_mult(grid, cube_type)
		if cube_type and cube_type.explodes:
			mix.blast_share += share
	#Motherlode turns the last cube of a layer into a Gold, Iridium or Gem Cube
	mix.last_hp_mult = mix.hp_mult
	mix.last_value_mult = mix.value_mult
	if GameState.has_skill(RareCubes.MOTHERLODE_SKILL):
		var types := RareCubes.get_motherlode_types()
		if not types.is_empty():
			mix.last_hp_mult = get_weighted(types, func(cube_type: CubeTypeData) -> float:
				return get_hp_mult(cube_type))
			mix.last_value_mult = get_weighted(types, func(cube_type: CubeTypeData) -> float:
				return get_value_mult(grid, cube_type))
	#Golden Core
	var core_type := RareCubes.get_core_type()
	mix.core_hp_mult = get_hp_mult(core_type)
	mix.core_value_mult = get_value_mult(grid, core_type)
	return mix

static func get_hp_mult(cube_type: CubeTypeData) -> float:
	return RareCubes.get_type_hp_mult(cube_type) if cube_type else 1.0

static func get_value_mult(grid: CubeGrid, cube_type: CubeTypeData) -> float:
	return grid.get_type_value_mult(cube_type) if cube_type else 1.0

static func get_type_odds() -> Dictionary:
	#how likely a new cube is to be each type (null for plain): the same rolls as CubeRolls.choose_cube_type
	var odds: Dictionary = {}
	var rest := 1.0
	if GameState.has_skill(GameState.EXPLOSIVE_CUBES_SKILL):
		odds[GameState.EXPLOSIVE_TYPE] = GameState.explosive_chance
		rest -= GameState.explosive_chance
	var types := RareCubes.get_rollable_rare_types()
	var total := 0.0
	for cube_type in types:
		total += RareCubes.get_rare_chance(cube_type)
	var scale := 1.0 / maxf(total, 1.0)
	#Transmutation: a share of metal cubes come out as one of your gems instead, weighted like pick_weighted_type
	var gems := RareCubes.get_unlocked_gems()
	var transmute := 0.0
	if GameState.has_skill(RareCubes.TRANSMUTATION_SKILL) and not gems.is_empty():
		transmute = RareCubes.TRANSMUTATION_CHANCE
	var gem_weight := 0.0
	for gem in gems:
		gem_weight += gem.base_chance
	var plain := rest
	for cube_type in types:
		var share := rest * RareCubes.get_rare_chance(cube_type) * scale
		plain -= share
		if RareCubes.is_metal(cube_type) and transmute > 0.0:
			for gem in gems:
				odds[gem] = odds.get(gem, 0.0) + share * transmute * gem.base_chance / gem_weight
			share *= 1.0 - transmute
		odds[cube_type] = odds.get(cube_type, 0.0) + share
	odds[null] = maxf(plain, 0.0)
	return odds

static func get_weighted(types: Array[CubeTypeData], value_of: Callable) -> float:
	#the average of value_of over these types, weighted by their base chances like pick_weighted_type
	var total := 0.0
	var weight := 0.0
	for cube_type in types:
		total += value_of.call(cube_type) * cube_type.base_chance
		weight += cube_type.base_chance
	return total / weight if weight > 0.0 else 1.0

static func get_layer(grid: CubeGrid, mix: Mix, half: int, layer_index: int) -> Layer:
	var layer := Layer.new()
	var depth := half - layer_index
	var plain_hp := grid.get_cube_hp(depth)
	var plain_value := grid.get_cube_credits(depth)
	#Bounty pays the last cube left in each layer (the core too) several times over
	var bounty := GameState.bounty_mult if GameState.has_skill(RareCubes.BOUNTY_SKILL) else 1.0
	if layer_index == 0:
		layer.hp = plain_hp * mix.core_hp_mult
		layer.cube_hp = layer.hp
		layer.type_value = plain_value * mix.core_value_mult
		layer.value = layer.type_value * bounty * (1.0 + get_appraisal())
		return layer
	layer.count = grid.get_layer_count(layer_index)
	var others := layer.count - 1
	layer.hp = plain_hp * (mix.hp_mult * others + mix.last_hp_mult)
	layer.type_value = plain_value * (mix.value_mult * others + mix.last_value_mult)
	layer.cube_hp = layer.hp / layer.count
	add_merchants(grid, layer, plain_hp, plain_value)
	layer.value = layer.type_value + plain_value * mix.last_value_mult * (bounty - 1.0)
	#Scorched Earth: cubes pay more while they burn
	if GameState.has_skill(GameState.SCORCHED_EARTH_SKILL):
		layer.value *= 1.0 + (GameState.SCORCHED_EARTH_MULT - 1.0) * get_burning_share(layer)
	#each Explosive Cube's blast hits the cubes still standing within its radius, band by band, for a share of
	#its own HP; blast damage pays more
	if mix.blast_share > 0.0:
		var blast_hp := plain_hp * GameState.EXPLOSIVE_TYPE.hp_mult
		var shares := GridBlasts.get_band_shares(GameState.explosion_radius)
		var per_blast := 0.0
		for band in shares.size():
			var area := get_blast_area(band + 1) - get_blast_area(band)
			per_blast += minf(blast_hp * shares[band], layer.cube_hp) * get_live_share(area, layer.count)
		layer.blast_damage += layer.count * mix.blast_share * per_blast
		var blasted := minf(layer.blast_damage / layer.hp, 0.9)
		layer.value *= 1.0 + (GridBlasts.CREDITS_MULT - 1.0) * blasted
	return layer

static func add_merchants(grid: CubeGrid, layer: Layer, plain_hp: float, plain_value: float) -> void:
	#Merchant Drones raise the layer a step at a time while it lasts: each one's beams stack on a cube of its own,
	#every plain one first, then every Copper one and on. Those cubes get tougher and worth more. With Lapidary
	#they polish each gem they reach too (a gem keeps its polish going up, so only the clicks the next one adds),
	#which takes a little longer and pays double
	var beams := Drones.get_owned(Drones.MERCHANT) * Drones.get_tether_count()
	if beams <= 0:
		return
	var lapidary := GameState.has_skill(Drones.LAPIDARY_SKILL)
	var beam_time := (get_layer_time(layer) - LAYER_OVERHEAD) * beams
	var hp_gain := 0.0
	var value_gain := 0.0
	var below: CubeTypeData = null
	var below_value := 1.0
	for reached in RareCubes.CUBE_LADDER:
		var cost := Drones.get_merchant_step_time(RareCubes.CUBE_LADDER.find(reached))
		var value := get_value_mult(grid, reached)
		if lapidary and reached.polish_clicks > 0:
			var kept := below.polish_clicks if below else 0
			cost += (reached.polish_clicks - kept) * Drones.get_merchant_polish_time()
			value *= RareCubes.POLISHED_CREDITS_MULT
		var cubes := minf(beam_time / cost, layer.count)
		if cubes <= 0.0:
			break
		hp_gain += cubes * (get_hp_mult(reached) - get_hp_mult(below))
		value_gain += cubes * (value - below_value)
		below_value = value
		beam_time -= cubes * cost
		below = reached
		if cubes < layer.count:
			break
	layer.hp += plain_hp * hp_gain * MERCHANT_YIELD
	layer.merchant_value = plain_value * value_gain * MERCHANT_YIELD
	layer.type_value += layer.merchant_value
	layer.cube_hp = layer.hp / layer.count

static func get_appraisal() -> float:
	#Merchant Drones on the core: each beam adds a share to what it pays, once they've flown over to it
	return Drones.get_owned(Drones.MERCHANT) * Drones.get_tether_count() * Drones.MERCHANT_APPRAISAL * DRONE_UPTIME

static func add_zealots(layer: Layer) -> void:
	#Zealot Drones dive into the run's core as soon as it's exposed, each taking a share of its HP
	var share := minf(Drones.get_owned(Drones.ZEALOT) * Drones.ZEALOT_CORE_DAMAGE, 1.0)
	layer.blast_damage += layer.hp * share
#endregion

#region - DAMAGE
static func get_layer_time(layer: Layer) -> float:
	#seconds to break the whole layer with nobody clicking
	var dps := get_idle_dps(layer)
	if dps <= 0.0:
		return INF
	return maxf(layer.hp - layer.blast_damage, layer.hp * 0.1) / dps + LAYER_OVERHEAD

static func get_idle_dps(layer: Layer) -> float:
	#drone damage per second that goes into breaking this layer's cubes
	var tethers := Drones.get_tether_count()
	var dps := 0.0
	for type in Drones.TYPES:
		var owned := Drones.get_owned(type)
		if owned <= 0:
			continue
		match type.attack_style:
			DroneTypeData.AttackStyle.TRANSMUTE:
				continue
			DroneTypeData.AttackStyle.FLAME:
				dps += owned * get_flame_dps(type, layer)
			_:
				var hit := Drones.get_damage(type) * Drones.get_crit_factor()
				var attack := get_landed(hit, layer.cube_hp)
				if type.splash:
					attack += get_landed(hit * GameState.splash_fraction, layer.cube_hp) \
							* get_capsule_neighbors(hit * GameState.splash_fraction, layer)
				dps += owned * tethers * attack / Drones.get_interval(type)
	return dps * DRONE_UPTIME + get_sleep_click_dps(layer)

static func get_sleep_click_dps(layer: Layer) -> float:
	#Sleepwalking (a Cosmic Perk): you go on clicking in your sleep a few times a second, with crits and splash
	if not CosmicPerks.has(CosmicPerks.SLEEPWALKING):
		return 0.0
	var plain := GameState.get_click_damage(false)
	var crit := clampf(GameState.get_click_crit_chance(), 0.0, 1.0)
	var hit := lerpf(plain, GameState.get_click_damage(true), crit)
	var attack := get_landed(hit, layer.cube_hp)
	if GameState.has_skill(GameState.SPLASH_SKILL):
		var splash := hit * GameState.splash_fraction
		attack += get_landed(splash, layer.cube_hp) * get_capsule_neighbors(splash, layer)
	return attack * CosmicPerks.get_value(CosmicPerks.SLEEPWALKING)

static func get_landed(hit: float, cube_hp: float) -> float:
	#what one hit takes off a cube's HP, on average: it can't take more than the cube has left
	if hit <= 0.0 or cube_hp <= 0.0:
		return 0.0
	return cube_hp / ceilf(cube_hp / hit)

static func get_blast_area(radius: int) -> int:
	#how many cubes of a layer's face are within this radius of a blast's center, not counting the center: the same
	#round reach as GridBlasts.get_reach
	var reach := GridBlasts.get_reach(radius)
	var area := 0
	for x in range(-radius, radius + 1):
		for y in range(-radius, radius + 1):
			if x * x + y * y <= reach:
				area += 1
	return area - 1

static func get_live_share(around: int, count: int) -> float:
	#of that many cubes around a blast, how many are still standing when it goes off
	return minf(around * LIVE_NEIGHBOR_SHARE, count - 1)

static func get_live_neighbors(radius: int, count: int, share: float = LIVE_NEIGHBOR_SHARE) -> float:
	#cubes in the same layer within this radius of one, still standing when it's hit
	var around := pow(radius * 2 + 1, 2) - 1.0
	return minf(around * share, count - 1)

static func get_capsule_neighbors(splash: float, layer: Layer) -> float:
	var kills := clampf(splash / layer.cube_hp, 0.0, 1.0)
	return get_live_neighbors(1, layer.count, lerpf(CAPSULE_NEIGHBOR_SHARE, CAPSULE_KILLING_SHARE, kills))

static func get_flame_dps(type: DroneTypeData, layer: Layer) -> float:
	#one Incendiary Drone: its streams' damage, and the fires they light on every cube they cross (and the fires
	#those spread to), each burning for Burn Duration or until its cube breaks. It can't break cubes faster than
	#its streams and fires reach them, nor burn more cubes than are left
	var streams := Drones.get_tether_count()
	#offline, they're counted as strafing (hovering, once everything burns, is faster: see Drones.get_flame_hold_mult)
	var stream := Drones.get_flame_dps(type) * streams
	var burn := get_burn_per_second(type)
	var lit := get_lit_per_second(type, layer, Drones.get_owned(type)) / Drones.get_owned(type)
	var fires := minf(lit * minf(layer.cube_hp, burn * GameState.burn_duration), burn * get_live_cubes(layer))
	return minf(stream + fires, lit * layer.cube_hp)

static func get_lit_per_second(type: DroneTypeData, layer: Layer, drones: int) -> float:
	#fires these drones start each second: every cube their streams cross, and the fires those spread to. They
	#only strafe cubes that aren't burning yet, so the more of the layer burns, the slower new fires start
	var reached := drones * Drones.get_tether_count() * get_crossed_per_second() * get_spread_mult(type, layer)
	return reached / (1.0 + reached * get_fire_life(type, layer) / get_live_cubes(layer))

static func get_fire_life(type: DroneTypeData, layer: Layer) -> float:
	#how long a fire lasts: Burn Duration, or until it breaks its cube
	var burn := get_burn_per_second(type)
	return minf(GameState.burn_duration, layer.cube_hp / burn) if burn > 0.0 else GameState.burn_duration

static func get_burn_per_second(type: DroneTypeData) -> float:
	#what a fire this type lights deals each second
	return Drones.get_damage(type) * GameState.burn_dps_fraction * type.burn_mult

static func get_crossed_per_second() -> float:
	#cubes one flame stream crosses each second, strafing runs and the flights between them together
	var run := Drones.get_strafe_length() * STRAFE_SECONDS_PER_CUBE
	return Drones.get_strafe_length() / (run + STRAFE_TRAVEL_SECONDS)

static func get_spread_mult(type: DroneTypeData, layer: Layer) -> float:
	#each fire rolls to spread every burn tick it lasts, so fires that break their cube fast spread less
	var ticks := get_fire_life(type, layer) / GameState.BURN_TICK
	var spread := GameState.burn_spread_chance * type.burn_mult * maxf(ticks, 1.0)
	return 1.0 / (1.0 - spread) if spread < 1.0 - 1.0 / MAX_SPREAD_MULT else MAX_SPREAD_MULT

static func get_live_cubes(layer: Layer) -> float:
	#cubes still standing in a layer, on average over it
	return maxf(layer.count * LIVE_NEIGHBOR_SHARE, 1.0)

static func get_burning_share(layer: Layer) -> float:
	#how many of the layer's cubes are on fire, on average (Scorched Earth)
	var incendiary := Drones.get_owned(Drones.INCENDIARY)
	if incendiary <= 0:
		return 0.0
	var lit := get_lit_per_second(Drones.INCENDIARY, layer, incendiary)
	return minf(lit * get_fire_life(Drones.INCENDIARY, layer) / get_live_cubes(layer), 1.0)
#endregion
