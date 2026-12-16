class_name GridFires
extends RefCounted
#the grid's fires, from Incendiary Clicks, Incendiary Drones and Fiery Explosions: a burning cube takes damage
#every BURN_TICK for Burn Duration, and may spread its fire to a cube touching it

const FLAMES_OF_MIDAS_SKILL: SkillNodeData = preload("res://resources/skills/flames_of_midas.tres")
#Flames of Midas: each burn tick on a Metal Cube has this share of the Midas Touch chance
const MIDAS_SHARE: float = 0.5
#how many frames it takes to work through every fire: a few of them each frame, each one about every tenth of
#a second at 60 fps. Lots of fires stay cheap, and they don't all land in the same frame
const SLICES: int = 6

#one cube's fire
class Burn:
	var dps: float = 0.0
	var spread_chance: float = 0.0
	var time_left: float = 0.0
	var tick_timer: float = 0.0
	#the fires' clock when it was last worked through
	var seen_at: float = 0.0

var grid: CubeGrid
var burns: Dictionary[Cube, Burn] = {}
#the time fires go by, and which slice of them is up this frame (see SLICES)
var clock: float = 0.0
var slice: int = 0

func _init(owner: CubeGrid) -> void:
	grid = owner

func clear() -> void:
	burns.clear()

func forget(cube: Cube) -> void:
	#the cube is gone, and its fire with it
	burns.erase(cube)

func is_burning(cube: Cube) -> bool:
	return burns.has(cube)

func burn_from_hit(cube: Cube, damage: float, burn_mult: float) -> void:
	#a hit that sets its cube on fire: the fire's strength and spread follow the burn upgrades,
	#scaled by burn_mult (1 for clicks and explosions, less for drones, 0 for no fire)
	if burn_mult > 0.0:
		ignite(cube, damage * GameState.burn_dps_fraction * burn_mult, GameState.burn_spread_chance * burn_mult)

func ignite(cube: Cube, dps: float, spread_chance: float) -> void:
	#sets a cube on fire, or refreshes its fire; a stronger fire replaces a weaker one
	if not is_instance_valid(cube) or cube.is_broken or cube.is_locked or dps <= 0.0:
		return
	var burn: Burn = burns.get(cube)
	if burn == null:
		burn = Burn.new()
		burn.tick_timer = GameState.BURN_TICK
		burn.seen_at = clock
		burns[cube] = burn
		cube.set_burning(true)
	burn.dps = maxf(burn.dps, dps)
	burn.spread_chance = maxf(burn.spread_chance, spread_chance)
	burn.time_left = GameState.burn_duration

func tick(delta: float) -> void:
	#this frame's slice of the fires, each by the time since it was last worked through. Burning can break cubes
	#and start new layers, so work on a copy of the list
	clock += delta
	slice = (slice + 1) % SLICES
	var keys := burns.keys()
	for i in range(slice, keys.size(), SLICES):
		var key: Variant = keys[i]
		if not is_instance_valid(key):
			burns.erase(key)
			continue
		var cube: Cube = key
		var burn: Burn = burns.get(cube)
		if burn == null:
			continue
		if cube.is_broken:
			burns.erase(cube)
			continue
		var passed := clock - burn.seen_at
		burn.seen_at = clock
		burn.time_left -= passed
		burn.tick_timer -= passed
		if burn.tick_timer <= 0.0:
			burn.tick_timer += GameState.BURN_TICK
			burn_tick(cube, burn)
		if burn.time_left <= 0.0 and burns.has(cube):
			burns.erase(cube)
			if is_instance_valid(cube) and not cube.is_broken:
				cube.set_burning(false)

func burn_tick(cube: Cube, burn: Burn) -> void:
	var amount := burn.dps * GameState.BURN_TICK
	#fire hurts Explosive Cubes more (only the plain Explosive type, not metal or gem cubes that burst)
	if cube.cube_type == GameState.EXPLOSIVE_TYPE:
		amount *= GameState.BURN_EXPLOSIVE_MULT
	if randf() < burn.spread_chance:
		spread(cube, burn)
	#Flames of Midas: before the fire hits, a burning Metal Cube may go up a metal
	if GameState.has_skill(FLAMES_OF_MIDAS_SKILL) and randf() < RareCubes.get_midas_chance() * MIDAS_SHARE:
		grid.try_midas(cube)
	if cube.take_damage(amount, LiveStats.DamageSource.BURN) and grid.damage_numbers:
		grid.damage_numbers.spawn_burn_number(amount, cube.global_position)

func spread(cube: Cube, burn: Burn) -> void:
	#fire jumps to a random touching cube in any open layer (not one that opened this frame), preferring one that
	#isn't burning yet
	var fresh: Array[Cube] = []
	var burning: Array[Cube] = []
	var now := Engine.get_process_frames()
	for other in grid.get_cubes_in_radius(cube.grid_pos, 1):
		if other.is_broken or other.is_locked or not grid.is_open_since(other, now):
			continue
		if burns.has(other):
			burning.append(other)
		else:
			fresh.append(other)
	var choices := fresh if not fresh.is_empty() else burning
	if not choices.is_empty():
		ignite(choices.pick_random(), burn.dps, burn.spread_chance)
