class_name GridWork
extends RefCounted
#the Merchant Drones' work on the grid's cubes: how far each cube is through its current step, and how many cubes
#in reach are on each step (MerchantWork is the drones' side: which cubes they pick)

var grid: CubeGrid
#Gem Cutter: finishing the gems around a polished one, so those don't finish their own neighbors
var cutting: bool = false
#the beam time each cube has had on its current ladder step (or toward its next polish click, with Lapidary).
#Every beam on it adds its own, so tethers and Merchants stack
var progress: Dictionary[Cube, float] = {}
#how many cubes in reach are on each step Merchant Drones can take up (0 plain ... 8 Ruby, and 9 for Diamonds that
#aren't polished yet, which they polish with Lapidary), so they know the lowest one left without looking at every
#cube
var counts: PackedInt32Array = []

func _init(owner: CubeGrid) -> void:
	grid = owner

func clear() -> void:
	#a new grid: no progress, and a step for each cube type below Diamond and one for plain cubes, then the
	#Diamond polishing step
	progress.clear()
	counts.resize(RareCubes.CUBE_LADDER.size() + 1)
	counts.fill(0)

func forget(cube: Cube) -> void:
	#the cube is gone: its progress, and its place in the counts
	progress.erase(cube)
	count_cube(cube, -1)

func add_time(cube: Cube, seconds: float) -> void:
	#one Merchant beam's time on a cube: once the beams on it have built up its step's time, it turns into the
	#next type up the ladder (keeping its share of HP) and starts on the step after. With Lapidary, a Gem Cube
	#that isn't polished yet gets polished first, a click at a time
	if cube.can_polish() and GameState.has_skill(Drones.LAPIDARY_SKILL):
		var polishing: float = progress.get(cube, 0.0) + seconds
		if polishing >= Drones.get_merchant_polish_time():
			polishing = 0.0
			if polish_cube(cube):
				grid.gem_polished.emit(cube)
		progress[cube] = polishing
		return
	var step := RareCubes.CUBE_LADDER.find(cube.cube_type) + 1
	if step >= RareCubes.CUBE_LADDER.size():
		return
	var built: float = progress.get(cube, 0.0) + seconds
	if built >= Drones.get_merchant_step_time(step):
		built = 0.0
		grid.change_cube_type(cube, RareCubes.CUBE_LADDER[step])
	progress[cube] = built

func get_progress(cube: Cube) -> float:
	return progress.get(cube, 0.0)

func get_fraction(cube: Cube) -> float:
	#how far the Merchants' beams on a cube are through its current step (or polish click, with Lapidary), 0 to 1,
	#or -1 when there's nothing to work on it
	if cube.can_polish() and GameState.has_skill(Drones.LAPIDARY_SKILL):
		return clampf(get_progress(cube) / Drones.get_merchant_polish_time(), 0.0, 1.0)
	var step := RareCubes.CUBE_LADDER.find(cube.cube_type) + 1
	if step >= RareCubes.CUBE_LADDER.size():
		return -1.0
	return clampf(get_progress(cube) / Drones.get_merchant_step_time(step), 0.0, 1.0)

func get_step(cube: Cube) -> int:
	#the ladder step a Merchant can take this cube up from (0 plain ... 8 Ruby), 9 for a Diamond that isn't
	#polished yet (Lapidary), or -1: the core, polished Diamonds and cubes off the ladder (Explosive)
	if cube.layer == 0:
		return -1
	if cube.cube_type == null:
		return 0
	var step := RareCubes.CUBE_LADDER.find(cube.cube_type) + 1
	if step == RareCubes.CUBE_LADDER.size():
		return step if cube.polish_clicks < cube.cube_type.polish_clicks else -1
	return step if step > 0 else -1

func get_step_count() -> int:
	#how many steps Merchants work: the Diamond polishing step only with Lapidary
	return counts.size() if GameState.has_skill(Drones.LAPIDARY_SKILL) else counts.size() - 1

func polish_cube(cube: Cube) -> bool:
	#one polish click (from a click with Polishing, or a Merchant with Lapidary), keeping the Merchants' counts
	#right: a Diamond leaves their work once it's polished. True if this finished polishing it
	count_cube(cube, -1)
	cube.polish()
	count_cube(cube, 1)
	var done := cube.is_polished()
	if done and not cutting and CosmicPerks.has(CosmicPerks.GEM_CUTTER):
		cut_around(cube)
	return done

func cut_around(cube: Cube) -> void:
	#Gem Cutter (a Cosmic Perk): finishing a gem's polish finishes every gem touching it (and not on from those)
	cutting = true
	for next in grid.get_cubes_in_radius(cube.grid_pos, 1):
		var cut := false
		while next.can_polish():
			polish_cube(next)
			cut = true
		if cut:
			grid.gem_polished.emit(next)
	cutting = false

func count_cube(cube: Cube, change: int) -> void:
	#only cubes in reach count: Merchants can't get at the rest yet
	if not cube.is_exposed:
		return
	var step := get_step(cube)
	if step >= 0:
		counts[step] += change

func get_lowest_step() -> int:
	#the lowest step any cube in the layer is on that Merchants can take up, or -1 if there's none
	for step in get_step_count():
		if counts[step] > 0:
			return step
	return -1

func get_core_appraisal() -> float:
	#Merchant Drones holding the core appraise it: each of their beams on it adds a share to the credits it pays
	var drones := grid.get_node_or_null(^"Drones")
	if drones == null:
		return 0.0
	var beams := 0
	for child in drones.get_children():
		var drone := child as Drone
		if drone and MerchantWork.is_appraising(drone):
			beams += drone.beam_targets.size()
	return beams * Drones.MERCHANT_APPRAISAL
