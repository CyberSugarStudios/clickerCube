class_name GridPerks
extends RefCounted
#the Cosmic Perks that work on the grid over time or when a cube breaks: Irradiate's glow, the strikes of
#Lightning and Wrecking Ball, the waves of Aftershock and Shockwave, Fault Lines' cracks, Spaghettification and
#Stare Down on the core, Interest, and what a break sets off (Monopoly, Smelter, Quicksilver, Scrap Fuel)

#region - CONSTS
#the hits waiting to land (Aftershock, Shockwave, Wrecking Ball) get this long each frame, so a big layer's wave
#doesn't stall the game
const BUDGET_USEC: int = 3000
#Irradiate: a glowing cube loses this share of its max HP a second for IRRADIATE_SECONDS, worked out every
#IRRADIATE_TICK. Rank II passes the glow on when a glowing cube breaks (Fission); rank III makes glowing cubes take
#more from explosions and fire (Supercritical)
const IRRADIATE_SHARE: float = 0.02
const IRRADIATE_SECONDS: float = 5.0
const IRRADIATE_TICK: float = 0.25
const FISSION_RANK: int = 2
const SUPERCRITICAL_RANK: int = 3
const SUPERCRITICAL_MULT: float = 2.0
#Lightning: each strike is this many clicks' worth
const LIGHTNING_MULT: float = 10.0
#Wrecking Ball: how often it swings
const WRECKING_BALL_SECONDS: float = 30.0
#Fault Lines: how long a crack lasts, and what cracked cubes take
const FAULT_LINE_MSEC: int = 10000
const FAULT_LINE_MULT: float = 2.0
#Monopoly: every this many Metal or Gem Cubes broken
const MONOPOLY_EVERY: int = 10
#Scrap Fuel: how long a drone's boost lasts
const SCRAP_FUEL_MSEC: int = 3000
#Stare Down: the most it adds to drone damage
const STARE_DOWN_MAX: float = 2.0
#Interest: how often it pays (seconds); Patina: how often Copper Cubes are checked for age (seconds)
const INTEREST_TICK: float = 1.0
const PATINA_TICK: float = 1.0
#random cubes tried when a strike picks where to land
const PICK_TRIES: int = 20
const ZAP_COLOR := Color(0.6, 0.85, 1.0)
const WRECK_COLOR := Color(0.85, 0.7, 0.5)
const CRACK_COLOR := Color(1.0, 0.6, 0.3)
const MONOPOLY_COLOR := Color(0.4, 1.0, 0.5)
const SPOTLIGHT_COLOR := Color(1.0, 0.85, 0.3)
const GEODE_COLOR := Color(0.75, 0.45, 1.0)
const HATCH_COLOR := Color(0.6, 0.9, 1.0)
#Spotlight: how often it moves to the most valuable cube in reach
const SPOTLIGHT_SECONDS: float = 30.0
#Face Slam and Cheat Code: how often the damage they've built up is paid out, and how long a frame may spend on it
const AREA_SECONDS: float = 0.2
const AREA_BUDGET_USEC: int = 3000
#the three ways a row can run
const AXES: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 0, 1)]
#endregion

#region - VARS
var grid: CubeGrid
#Irradiate: each glowing cube's seconds left (a cube leaves as it breaks, see on_broken)
var glowing: Dictionary[Cube, float] = {}
var glow_timer: float = 0.0
#[cube, damage] pairs waiting to land, worked through from head
var hits: Array[Array] = []
var head: int = 0
var lightning_timer: float = 0.0
var wrecking_timer: float = 0.0
var interest_timer: float = 0.0
var patina_timer: float = 0.0
var spotlight_timer: float = 0.0
#Spotlight: the cube it's on (it may have been freed since)
var spotlit: Variant = null
#Face Slam and Cheat Code: damage owed to every cube in reach, and to the cubes on each face (axis * 2, +1 on the
#positive side), less what's owed to the clicked cubes themselves (keys may be freed cubes, so untyped)
var area_all: float = 0.0
var area_faces: PackedFloat64Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var area_skip: Dictionary = {}
var area_timer: float = 0.0
#the payout in progress: the cubes it goes through, how far it's got, and what it pays
var sweep_cubes: Array = []
var sweep_index: int = 0
var sweep_all: float = 0.0
var sweep_faces: PackedFloat64Array = []
var sweep_skip: Dictionary = {}
#Stare Down: how long the core has been exposed without you clicking it
var stare_seconds: float = 0.0
#Fault Lines and Monopoly: cubes broken so far, and Metal and Gem Cubes broken so far
var broken_count: int = 0
var rare_broken: int = 0
#Spaghettification: the drones on the core, counted once a frame
var tethered: int = 0
var tethered_frame: int = -1
#Hatching: Basic Drones hatched this frame, added all at once next frame
var hatching: int = 0
#endregion

func _init(owner: CubeGrid) -> void:
	grid = owner

func clear() -> void:
	#a new grid: nothing glows and no hits are waiting
	glowing.clear()
	hits.clear()
	head = 0
	spotlit = null
	clear_area()

#region - EVERY FRAME
func tick(delta: float) -> void:
	if CosmicPerks.get_owned_count() == 0:
		return
	land_hits()
	tick_glow(delta)
	tick_lightning(delta)
	tick_wrecking_ball(delta)
	tick_stare_down(delta)
	tick_interest(delta)
	tick_patina(delta)
	tick_spotlight(delta)
	tick_area(delta)
	tick_hatching()

func land_hits() -> void:
	var start := Time.get_ticks_usec()
	while head < hits.size() and Time.get_ticks_usec() - start < BUDGET_USEC:
		var hit: Array = hits[head]
		head += 1
		var cube: Variant = hit[0]
		if is_instance_valid(cube) and not (cube as Cube).is_broken:
			(cube as Cube).take_damage(hit[1], LiveStats.DamageSource.PERK)
	if head >= hits.size():
		hits.clear()
		head = 0

func tick_glow(delta: float) -> void:
	#Irradiate: every glowing cube loses its share of HP, and stops glowing once its time is up
	if glowing.is_empty():
		return
	glow_timer += delta
	if glow_timer < IRRADIATE_TICK:
		return
	var step := glow_timer
	glow_timer = 0.0
	for key: Variant in glowing.keys():
		#a break this tick may have taken it out already (or passed the glow on)
		if not glowing.has(key):
			continue
		if not is_instance_valid(key):
			glowing.erase(key)
			continue
		var cube := key as Cube
		var left: float = glowing[cube]
		var seconds := minf(step, left)
		if left <= step:
			stop_glow(cube)
		else:
			glowing[cube] = left - step
		cube.take_damage(cube.max_hp * IRRADIATE_SHARE * seconds, LiveStats.DamageSource.PERK)

func tick_lightning(delta: float) -> void:
	#Lightning: a strike on a random cube in reach every few seconds
	if not CosmicPerks.has(CosmicPerks.LIGHTNING):
		return
	lightning_timer += delta
	if lightning_timer < CosmicPerks.get_value(CosmicPerks.LIGHTNING):
		return
	lightning_timer = 0.0
	var target := pick_exposed(true)
	if target:
		grid.cube_word.emit(target, "Zap!", ZAP_COLOR)
		target.take_damage(GameState.click_damage * LIGHTNING_MULT, LiveStats.DamageSource.PERK)

func tick_wrecking_ball(delta: float) -> void:
	#Wrecking Ball: every so often, a row across one face of the cube takes a share of each cube's max HP
	if not CosmicPerks.has(CosmicPerks.WRECKING_BALL):
		return
	wrecking_timer += delta
	if wrecking_timer < WRECKING_BALL_SECONDS:
		return
	wrecking_timer = 0.0
	var start := pick_exposed(false)
	if start == null:
		return
	#along the face it's on, not into the cube
	var normal := Drone.get_open_normal(start)
	var across: Array[Vector3i] = []
	for axis in AXES:
		if absf(Vector3(axis).dot(normal)) < 0.1:
			across.append(axis)
	var axis: Vector3i = across.pick_random() if not across.is_empty() else AXES.pick_random()
	grid.cube_word.emit(start, "Wrecking Ball!", WRECK_COLOR)
	var share := CosmicPerks.get_value(CosmicPerks.WRECKING_BALL)
	for cube in get_row(start.grid_pos, axis):
		if cube.is_exposed and not cube.is_black_hole:
			hits.append([cube, cube.max_hp * share])

func tick_stare_down(delta: float) -> void:
	#Stare Down: drones hit harder the longer the core is exposed without you clicking it (see click_core)
	if not CosmicPerks.has(CosmicPerks.STARE_DOWN):
		return
	if grid.active_layer == 0 and not grid.shells.is_empty() and not grid.shells[0].is_empty():
		stare_seconds += delta
	else:
		stare_seconds = 0.0
	CosmicPerks.stare_down_mult = 1.0 + minf(stare_seconds * CosmicPerks.get_value(CosmicPerks.STARE_DOWN),
			STARE_DOWN_MAX)

func tick_interest(delta: float) -> void:
	#Interest: unspent credits grow a little every second
	if not CosmicPerks.has(CosmicPerks.INTEREST):
		return
	interest_timer += delta
	if interest_timer < INTEREST_TICK:
		return
	CosmicPerks.pay_interest(GameState.credits * CosmicPerks.get_value(CosmicPerks.INTEREST) * interest_timer / 60.0)
	interest_timer = 0.0

func tick_patina(delta: float) -> void:
	#Patina: Copper Cubes in reach that nothing has hit for a while age into Silver
	if not CosmicPerks.has(CosmicPerks.PATINA):
		return
	patina_timer += delta
	if patina_timer < PATINA_TICK:
		return
	patina_timer = 0.0
	var oldest := Time.get_ticks_msec() - int(CosmicPerks.get_value(CosmicPerks.PATINA) * 1000.0)
	var aged: Array[Cube] = []
	for found: Variant in grid.exposed_cubes:
		if not is_instance_valid(found):
			continue
		var cube := found as Cube
		if cube.cube_type == RareCubes.COPPER_TYPE and cube.touched_msec < oldest and not cube.is_broken:
			aged.append(cube)
	for cube in aged:
		grid.change_cube_type(cube, RareCubes.SILVER_TYPE)
#endregion

#region - HITS
func get_taken_mult(cube: Cube, source: LiveStats.DamageSource) -> float:
	#what this class's perks multiply a hit on this cube by (see CubeGrid.get_damage_taken_mult)
	var mult := 1.0
	if cube.cracked_until > 0 and cube.cracked_until > Time.get_ticks_msec():
		mult *= FAULT_LINE_MULT
	if (cube.is_glowing and (source == LiveStats.DamageSource.BURN or source == LiveStats.DamageSource.EXPLOSION)
			and CosmicPerks.get_rank(CosmicPerks.IRRADIATE) >= SUPERCRITICAL_RANK):
		mult *= SUPERCRITICAL_MULT
	if cube.is_black_hole and CosmicPerks.has(CosmicPerks.SPAGHETTIFICATION):
		mult *= 1.0 + CosmicPerks.get_value(CosmicPerks.SPAGHETTIFICATION) * get_core_tethers(cube)
	return mult

func get_core_tethers(core: Cube) -> int:
	#Spaghettification: the drones working on the core
	var frame := Engine.get_process_frames()
	if frame != tethered_frame:
		tethered_frame = frame
		tethered = 0
		for drone in Drone.live:
			if drone.target == core:
				tethered += 1
	return tethered

func click_core() -> void:
	#Stare Down starts over when you click the core
	stare_seconds = 0.0

func irradiate(cube: Cube) -> void:
	#Irradiate: a clicked cube glows (or glows longer). Never the core
	if cube.is_black_hole or cube.is_broken or cube.is_locked or not CosmicPerks.has(CosmicPerks.IRRADIATE):
		return
	if not glowing.has(cube):
		cube.set_glowing(true)
	glowing[cube] = IRRADIATE_SECONDS

func stop_glow(cube: Cube) -> void:
	glowing.erase(cube)
	if not cube.is_broken:
		cube.set_glowing(false)

func shock_layer(layer: int) -> void:
	#Shockwave: a layer was cleared, and every cube of the one now outermost takes a share of its max HP
	if not CosmicPerks.has(CosmicPerks.SHOCKWAVE) or layer < 0 or layer >= grid.shells.size():
		return
	var share := CosmicPerks.get_value(CosmicPerks.SHOCKWAVE)
	for cube: Cube in grid.shells[layer]:
		if not cube.is_black_hole:
			hits.append([cube, cube.max_hp * share])
#endregion

#region - BREAKS
func on_broken(cube: Cube) -> void:
	#a cube broke (it's still in the grid's cells and its layer): what that sets off
	if CosmicPerks.get_owned_count() == 0:
		return
	var was_glowing := glowing.has(cube)
	glowing.erase(cube)
	if was_glowing and CosmicPerks.get_rank(CosmicPerks.IRRADIATE) >= FISSION_RANK:
		#Fission: the glow moves on to every touching cube
		for next in grid.get_cubes_in_radius(cube.grid_pos, 1):
			irradiate(next)
	if CosmicPerks.has(CosmicPerks.AFTERSHOCK):
		#Aftershock: every touching cube takes a share of this one's max HP, next frame
		var damage := cube.max_hp * CosmicPerks.get_value(CosmicPerks.AFTERSHOCK)
		for next in grid.get_cubes_in_radius(cube.grid_pos, 1):
			hits.append([next, damage])
	pay_monopoly(cube)
	pay_spotlight(cube)
	smelt(cube)
	if cube.cube_type == RareCubes.SILVER_TYPE and CosmicPerks.has(CosmicPerks.QUICKSILVER):
		CosmicPerks.quicksilver_clicks = maxi(CosmicPerks.quicksilver_clicks,
				int(CosmicPerks.get_value(CosmicPerks.QUICKSILVER)))
	fuel_drone()
	crack_fault_line(cube)
	try_hatch(cube)

func try_hatch(cube: Cube) -> void:
	#Hatching: a Gem Cube may hatch a free Basic Drone (added next frame, all at once)
	if CosmicPerks.has(CosmicPerks.HATCHING) and cube.layer > 0 and RareCubes.is_gem(cube.cube_type) \
			and Drones.has_drones() and randf() < CosmicPerks.get_value(CosmicPerks.HATCHING):
		hatching += 1
		grid.cube_word.emit(cube, "Hatched!", HATCH_COLOR)

func tick_hatching() -> void:
	#the drones Gem Cubes hatched this frame: free Basic Drones that sell for nothing (see Drones.get_refund)
	if hatching <= 0:
		return
	GameState.drone_counts[Drones.BASIC.id] = Drones.get_bought(Drones.BASIC) + hatching
	GameState.hatched_drones += hatching
	hatching = 0
	Drones.announce()

func pay_monopoly(cube: Cube) -> void:
	#Monopoly: every 10th Metal or Gem Cube pays many times over (on top of what its HP already paid)
	if not RareCubes.is_rare(cube.cube_type) or not CosmicPerks.has(CosmicPerks.MONOPOLY):
		return
	rare_broken += 1
	if rare_broken % MONOPOLY_EVERY != 0:
		return
	grid.pending_credits += (grid.get_cube_value(cube) * grid.payout_mult
			* (CosmicPerks.get_value(CosmicPerks.MONOPOLY) - 1.0))
	grid.cube_word.emit(cube, "Monopoly!", MONOPOLY_COLOR)

func smelt(cube: Cube) -> void:
	#Smelter: a breaking Metal Cube turns one touching plain cube into Copper
	if not RareCubes.is_metal(cube.cube_type) or not CosmicPerks.has(CosmicPerks.SMELTER):
		return
	var plain: Array[Cube] = []
	for next in grid.get_cubes_in_radius(cube.grid_pos, 1):
		if next.cube_type == null and not next.is_broken and not next.is_black_hole and not next.is_locked:
			plain.append(next)
	if not plain.is_empty():
		grid.change_cube_type(plain.pick_random(), RareCubes.COPPER_TYPE)

func fuel_drone() -> void:
	#Scrap Fuel: a random drone attacks faster for a few seconds
	if not CosmicPerks.has(CosmicPerks.SCRAP_FUEL) or Drone.live.is_empty():
		return
	var drone: Drone = Drone.live.pick_random()
	drone.fuel_until = Time.get_ticks_msec() + SCRAP_FUEL_MSEC

func crack_fault_line(cube: Cube) -> void:
	#Fault Lines: every 25th cube broken cracks a row through it, and its cubes take double damage for a while
	if not CosmicPerks.has(CosmicPerks.FAULT_LINES):
		return
	broken_count += 1
	if broken_count % maxi(int(CosmicPerks.get_value(CosmicPerks.FAULT_LINES)), 1) != 0:
		return
	var row := get_row(cube.grid_pos, AXES.pick_random())
	var until := Time.get_ticks_msec() + FAULT_LINE_MSEC
	var shown := false
	for next in row:
		next.cracked_until = until
		if not shown and next.is_exposed:
			grid.cube_word.emit(next, "Fault line!", CRACK_COLOR)
			shown = true
#endregion

#region - AREA HITS
func add_area(face: int, face_damage: float, all_damage: float, clicked: Cube) -> void:
	#Face Slam (face_damage to one face) and Cheat Code (all_damage to every cube in reach): the clicked cube itself
	#is left out
	if face >= 0 and face_damage > 0.0:
		area_faces[face] += face_damage
	area_all += all_damage
	var skip := all_damage + (face_damage if face >= 0 and is_on_face(clicked, face) else 0.0)
	if skip > 0.0:
		area_skip[clicked] = float(area_skip.get(clicked, 0.0)) + skip

func is_on_face(cube: Cube, face: int) -> bool:
	var axis := floori(face / 2.0)
	var side := 1 if face % 2 == 1 else -1
	return cube.layer > 0 and cube.grid_pos[axis] == side * cube.layer

func tick_area(delta: float) -> void:
	#a payout goes through every cube in reach a frame's budget at a time; the next one starts a moment after
	if sweep_index < sweep_cubes.size():
		sweep_area()
		return
	if not has_area():
		area_timer = 0.0
		return
	area_timer += delta
	if area_timer < AREA_SECONDS:
		return
	area_timer = 0.0
	sweep_cubes = grid.exposed_cubes.duplicate()
	sweep_index = 0
	sweep_all = area_all
	sweep_faces = area_faces.duplicate()
	sweep_skip = area_skip
	area_all = 0.0
	area_faces.fill(0.0)
	area_skip = {}
	sweep_area()

func has_area() -> bool:
	if area_all > 0.0:
		return true
	for owed in area_faces:
		if owed > 0.0:
			return true
	return false

func sweep_area() -> void:
	var start := Time.get_ticks_usec()
	var generation := grid.grid_generation
	while sweep_index < sweep_cubes.size() and Time.get_ticks_usec() - start < AREA_BUDGET_USEC:
		var found: Variant = sweep_cubes[sweep_index]
		sweep_index += 1
		if not is_instance_valid(found):
			continue
		var cube := found as Cube
		if cube.is_broken or not cube.is_exposed:
			continue
		var damage := sweep_all - float(sweep_skip.get(cube, 0.0))
		for face in 6:
			if sweep_faces[face] > 0.0 and is_on_face(cube, face):
				damage += sweep_faces[face]
		if damage > 0.0:
			cube.take_damage(damage, LiveStats.DamageSource.PERK)
		if generation != grid.grid_generation:
			#the grid finished; what's left was for the old one
			clear_area()
			return
	if sweep_index >= sweep_cubes.size():
		sweep_cubes = []
		sweep_skip = {}

func clear_area() -> void:
	area_all = 0.0
	area_faces.fill(0.0)
	area_skip = {}
	area_timer = 0.0
	sweep_cubes = []
	sweep_index = 0
	sweep_skip = {}
#endregion

#region - SPOTLIGHT
func tick_spotlight(delta: float) -> void:
	#Spotlight: every so often the most valuable cube in reach (not the core) lights up gold
	if not CosmicPerks.has(CosmicPerks.SPOTLIGHT):
		return
	spotlight_timer += delta
	if spotlight_timer < SPOTLIGHT_SECONDS:
		return
	spotlight_timer = 0.0
	var best: Cube = null
	var best_value := 0.0
	for found: Variant in grid.exposed_cubes:
		var cube := found as Cube
		if cube == null or cube.is_broken or cube.layer == 0:
			continue
		if cube.credit_reward > best_value:
			best_value = cube.credit_reward
			best = cube
	if is_instance_valid(spotlit) and spotlit != best:
		(spotlit as Cube).set_spotlit(false)
	spotlit = best
	if best:
		best.set_spotlit(true)

func pay_spotlight(cube: Cube) -> void:
	#breaking the lit cube pays many times over (on top of what its HP already paid)
	if not is_instance_valid(spotlit) or spotlit != cube:
		return
	spotlit = null
	cube.set_spotlit(false)
	grid.pending_credits += (grid.get_cube_value(cube) * grid.payout_mult
			* (CosmicPerks.get_value(CosmicPerks.SPOTLIGHT) - 1.0))
	grid.cube_word.emit(cube, "Spotlight!", SPOTLIGHT_COLOR)
#endregion

#region - NEW CUBES
func get_plain_type(cube: Cube) -> CubeTypeData:
	#a new cube rolled plain. Philosopher's Stone: in the last layer of a run's biggest grid it's your best metal.
	#Geode: otherwise a few hide a gem (null keeps it plain)
	if CosmicPerks.get_owned_count() == 0:
		return null
	if (CosmicPerks.has(CosmicPerks.PHILOSOPHERS_STONE) and cube.layer == 1
			and grid.grid_size >= GameState.get_max_grid_size()):
		var metals := RareCubes.get_unlocked_metals()
		if not metals.is_empty():
			return metals.back()
	if CosmicPerks.has(CosmicPerks.GEODE) and not CubeRolls.gems.is_empty() and randf() < CosmicPerks.get_value(CosmicPerks.GEODE):
		cube.set_geode(true)
	return null

func crack_geode(cube: Cube) -> void:
	#Geode: its first hit cracks it open into a random unlocked gem, weighted like gems roll
	var gem := RareCubes.pick_weighted_type(RareCubes.get_unlocked_gems())
	if gem == null or cube.cube_type != null:
		cube.set_geode(false)
		return
	grid.change_cube_type(cube, gem, false)
	grid.cube_word.emit(cube, "Geode!", GEODE_COLOR)
#endregion

#region - HELPERS
func get_row(through: Vector3i, axis: Vector3i) -> Array[Cube]:
	#every cube in play on the straight line through this grid position along the axis (the position's own cube too)
	var row: Array[Cube] = []
	var index := 0 if axis.x != 0 else (1 if axis.y != 0 else 2)
	for step in range(-grid.grid_half, grid.grid_half + 1):
		var pos := through
		pos[index] = step
		var cube: Cube = grid.cells.get(pos)
		if cube and not cube.is_broken:
			row.append(cube)
	return row

func pick_exposed(allow_core: bool) -> Cube:
	#a random cube in reach that can be hit, or null
	if grid.exposed_cubes.is_empty():
		return null
	for _try in PICK_TRIES:
		var cube: Variant = grid.exposed_cubes[randi() % grid.exposed_cubes.size()]
		if not is_instance_valid(cube):
			continue
		var found := cube as Cube
		if not found.is_broken and not found.is_locked and (allow_core or not found.is_black_hole):
			return found
	return null
#endregion
