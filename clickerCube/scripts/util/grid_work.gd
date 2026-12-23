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
#how many cubes in reach are on each step Merchant Drones can take up (0 plain ... 8 Ruby, 9 for Diamonds that
#aren't polished yet, which they polish with Lapidary, and 10 for polished ones, which they beam up with Abduction),
#so they know the lowest one left without looking at every cube
var counts: PackedInt32Array = []

#the last two steps: polishing Diamonds (Lapidary) and beaming them up (Abduction, a Cosmic Perk)
const POLISH_STEP: int = 9
const ABDUCT_STEP: int = 10
#Abduction: the beam time a Diamond takes to beam up (beams on it add up), and how many times its credits it pays
const ABDUCT_SECONDS: float = 0.5
const ABDUCT_PAYOUT: float = 2.0

func _init(owner: CubeGrid) -> void:
	grid = owner

func clear() -> void:
	#a new grid: no progress, and a step for each cube type below Diamond and one for plain cubes, then the
	#Diamond polishing and beaming up steps
	progress.clear()
	counts.resize(ABDUCT_STEP + 1)
	counts.fill(0)

func forget(cube: Cube) -> void:
	#the cube is gone: its progress, and its place in the counts
	progress.erase(cube)
	count_cube(cube, -1)

func add_time(cube: Cube, seconds: float) -> void:
	#one Merchant beam's time on a cube: once the beams on it have built up its step's time, it turns into the
	#next type up the ladder (keeping its share of HP) and starts on the step after. With Lapidary, a Gem Cube
	#that isn't polished yet gets polished first, a click at a time. With Abduction, a Diamond they're done with gets
	#beamed up instead (see MerchantWork.transmute)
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
	#how far the Merchants' beams on a cube are through its current step (or polish click, with Lapidary, or beaming
	#up, with Abduction), 0 to 1, or -1 when there's nothing to work on it
	if is_abductable(cube):
		return clampf(get_progress(cube) / ABDUCT_SECONDS, 0.0, 1.0)
	if cube.can_polish() and GameState.has_skill(Drones.LAPIDARY_SKILL):
		return clampf(get_progress(cube) / Drones.get_merchant_polish_time(), 0.0, 1.0)
	var step := RareCubes.CUBE_LADDER.find(cube.cube_type) + 1
	if step >= RareCubes.CUBE_LADDER.size():
		return -1.0
	return clampf(get_progress(cube) / Drones.get_merchant_step_time(step), 0.0, 1.0)

func get_step(cube: Cube) -> int:
	#the ladder step a Merchant can take this cube up from (0 plain ... 8 Ruby), 9 for a Diamond that isn't
	#polished yet (Lapidary), 10 for a polished one (Abduction), or -1: the core and cubes off the ladder (Explosive).
	#It only follows the cube, never the perks you own, so the counts stay right when you buy one
	if cube.layer == 0:
		return -1
	if cube.cube_type == null:
		return 0
	var step := RareCubes.CUBE_LADDER.find(cube.cube_type) + 1
	if step == RareCubes.CUBE_LADDER.size():
		return POLISH_STEP if cube.polish_clicks < cube.cube_type.polish_clicks else ABDUCT_STEP
	return step if step > 0 else -1

func is_worked(step: int) -> bool:
	#Merchants take up every step below Diamond; unpolished Diamonds with Lapidary (or Abduction, which beams them
	#up as they are without it), and polished ones with Abduction
	if step < POLISH_STEP:
		return true
	var abduction := CosmicPerks.has(CosmicPerks.ABDUCTION)
	if step == POLISH_STEP:
		return abduction or GameState.has_skill(Drones.LAPIDARY_SKILL)
	return abduction

static func is_abductable(cube: Cube) -> bool:
	#Abduction (a Cosmic Perk): a Diamond the Merchants are done with (polished, or there's no Lapidary to polish it)
	return cube.cube_type == RareCubes.DIAMOND_TYPE and CosmicPerks.has(CosmicPerks.ABDUCTION) and not cube.is_broken \
			and (not cube.can_polish() or not GameState.has_skill(Drones.LAPIDARY_SKILL))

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
	for step in counts.size():
		if counts[step] > 0 and is_worked(step):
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
