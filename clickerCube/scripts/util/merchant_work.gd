extends RefCounted
class_name MerchantWork
#picks the cubes Merchant Drones turn up the cube ladder. Each Merchant takes a cube of its own, with a beam on each
#of the cubes beside it that it can turn along with it, so they spread out over the layer. They always work the
#lowest step of the ladder that has a cube no other Merchant is on (plain, then Copper and on, and with Lapidary
#unpolished Diamonds last), so the layer goes up a step at a time. Damage drones don't keep them away: turning a cube
#up comes first. A Merchant looks around its last cube first, so it works its way across the layer; searching the
#whole layer takes a while on big cubes, so only one Merchant does it a frame. Everything here is static

#how far (in cubes) a Merchant looks around its last cube for its next one before it searches the whole layer
const SEARCH_RADIUS: int = 3

#the last frame a Merchant searched the whole layer
static var layer_search_frame: int = -1

static func pick_cube(drone: Drone) -> Cube:
	#its next cube, or null. Null with drone.search_waiting set means another Merchant searched the whole layer
	#this frame, so it tries again next frame. Once only the core is left, the core
	drone.search_waiting = false
	var grid := drone.grid
	var lowest := grid.work.get_lowest_step()
	if lowest < 0:
		var cubes := grid.get_active_cubes()
		if cubes.size() == 1 and drone.is_valid_cube(cubes[0]) and drone.is_core(cubes[0]):
			return cubes[0]
		return null
	var claimed := get_claims(drone)
	var step := get_free_step(grid, claimed)
	if step < 0:
		#every cube it could turn has a Merchant on it: it helps out on the lowest step
		step = lowest
		claimed.clear()
	var found := find_near(drone, step, claimed)
	if found == null:
		found = search_layer(drone, step, claimed)
	return found

static func get_claims(drone: Drone) -> Dictionary[Cube, bool]:
	#the cubes other Merchants are on: their targets, and every cube their beams hold. Cubes damage drones are on
	#don't count, so Merchants still turn those up
	var claimed: Dictionary[Cube, bool] = {}
	for other in get_other_merchants(drone):
		if is_instance_valid(other.target):
			claimed[other.target] = true
		#by index, so a freed cube goes straight to is_instance_valid
		for i in other.beam_targets.size():
			var cube: Variant = other.beam_targets[i]
			if is_instance_valid(cube):
				claimed[cube] = true
	return claimed

static func get_free_step(grid: CubeGrid, claimed: Dictionary[Cube, bool]) -> int:
	#the lowest step with a cube on it that no other Merchant is on (from the grid's count of each step), or -1
	var taken := PackedInt32Array()
	taken.resize(grid.work.counts.size())
	for cube: Cube in claimed:
		if cube.is_exposed:
			var step := grid.work.get_step(cube)
			if step >= 0:
				taken[step] += 1
	for step in grid.work.counts.size():
		if grid.work.counts[step] > taken[step] and grid.work.is_worked(step):
			return step
	return -1

static func find_near(drone: Drone, step: int, claimed: Dictionary[Cube, bool]) -> Cube:
	#the best cube in reach on the step within a few cubes of its last one (of the spot under it, the first time on
	#a layer; with Deep Breach that takes in the open layers under it). In order: one in its own patch (nearer to
	#it than to any other Merchant); one that takes it away from the nearest other Merchant at least as far as it
	#flies (so ones that start bunched up drift apart); then the nearest
	var grid := drone.grid
	var layer := grid.active_layer
	var center := drone.work_pos
	if drone.work_layer != layer:
		var to := drone.dir
		var widest := maxf(absf(to.x), maxf(absf(to.y), absf(to.z)))
		center = Vector3i((to * (layer / maxf(widest, 0.001))).round())
	var others := get_other_merchants(drone)
	var best: Cube = null
	var best_rank: Array = []
	for x in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
		for y in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
			for z in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
				var cube: Cube = grid.cells.get(center + Vector3i(x, y, z))
				if cube == null or not cube.is_exposed or grid.work.get_step(cube) != step or claimed.has(cube) \
						or not drone.is_valid_cube(cube):
					continue
				var hover := drone.get_hover_dir(cube)
				var angle := drone.dir.angle_to(hover)
				var clearance := PI
				for other in others:
					clearance = minf(clearance, other.dir.angle_to(hover))
				var rank := [1 if clearance >= angle else 0, snappedf(clearance - angle, 0.01), -angle]
				if best == null or is_ahead(rank, best_rank):
					best = cube
					best_rank = rank
	return best

static func search_layer(drone: Drone, step: int, claimed: Dictionary[Cube, bool]) -> Cube:
	#the nearest cube on the step anywhere in the layer, one in its own patch if there's one there
	var frame := Engine.get_process_frames()
	if layer_search_frame == frame:
		drone.search_waiting = true
		return null
	layer_search_frame = frame
	var grid := drone.grid
	var others := get_other_merchants(drone)
	var best: Cube = null
	var best_own := false
	var best_nearness := -INF
	for cube: Cube in grid.get_active_cubes():
		if grid.work.get_step(cube) != step or claimed.has(cube) or not drone.is_valid_cube(cube):
			continue
		var hover := drone.get_hover_dir(cube)
		var nearness := drone.dir.dot(hover)
		if best_own and nearness <= best_nearness:
			continue
		var own := is_own_patch(hover, nearness, others)
		if (own and not best_own) or (own == best_own and nearness > best_nearness):
			best = cube
			best_own = own
			best_nearness = nearness
	return best

static func is_own_patch(hover: Vector3, nearness: float, others: Array[Drone]) -> bool:
	#no other Merchant is nearer that way (nearness: how closely this one faces that way)
	for other in others:
		if other.dir.dot(hover) > nearness:
			return false
	return true

static func is_ahead(rank: Array, other: Array) -> bool:
	#compares two rankings place by place: the first place they differ in decides, higher is better
	for i in rank.size():
		if rank[i] != other[i]:
			return rank[i] > other[i]
	return false

static func get_mates(drone: Drone, count: int) -> Array[Cube]:
	#up to count cubes for a Merchant's other beams, one beam each: touching its cube in the layer, on the same
	#step, open on the same sides (so the beams go in through open faces from where it hovers) and with no other
	#Merchant on them. The ones beside its cube come before the ones across a corner from it
	var target := drone.target
	var claimed := get_claims(drone)
	var beside: Array[Cube] = []
	var across: Array[Cube] = []
	for cube in drone.grid.get_cubes_in_radius(target.grid_pos, 1):
		if cube.layer != target.layer or not cube.is_exposed or claimed.has(cube) or not can_transmute(drone, cube) \
				or get_ladder_step(cube) != drone.target_step or not opens_like(cube, target):
			continue
		var offset := cube.grid_pos - target.grid_pos
		if absi(offset.x) + absi(offset.y) + absi(offset.z) == 1:
			beside.append(cube)
		else:
			across.append(cube)
	beside.append_array(across)
	return beside.slice(0, count)

static func opens_like(cube: Cube, other: Cube) -> bool:
	#true when the cube (in the same layer) is open on every side the other is, so a beam from over the other
	#one goes in through an open face of it too
	for axis in 3:
		if absi(other.grid_pos[axis]) == other.layer and cube.grid_pos[axis] != other.grid_pos[axis]:
			return false
	return true

#region - DRONE CHECKS
#what a Merchant Drone checks about its own cubes
static func can_transmute(drone: Drone, cube: Variant) -> bool:
	#Merchant Drones work on plain cubes and cubes on the ladder below Diamond, never the core or Explosive Cubes.
	#With Lapidary they also polish Gem Cubes, Diamonds too, and with Abduction they beam Diamonds up
	if not drone.is_valid_cube(cube) or drone.is_core(cube):
		return false
	return can_work(cube as Cube) or GridWork.is_abductable(cube as Cube)

static func can_work(checked: Cube) -> bool:
	#the cube's type is one a Merchant can turn (or, with Lapidary, polish)
	var step := RareCubes.CUBE_LADDER.find(checked.cube_type)
	if checked.cube_type == null or (step >= 0 and step < RareCubes.CUBE_LADDER.size() - 1):
		return true
	return checked.can_polish() and GameState.has_skill(Drones.LAPIDARY_SKILL)

static func is_work_step(drone: Drone, cube: Cube) -> bool:
	#the cube is on the step this Merchant's cube was on when it picked it. With Lapidary, a polished gem it turned
	#up keeps its polish (the next gem takes more clicks), so it stays on that one until it's polished too
	var step := get_ladder_step(cube)
	if step == drone.target_step:
		return true
	return step == drone.target_step + 1 and cube.polish_clicks > 0 and cube.can_polish() \
			and GameState.has_skill(Drones.LAPIDARY_SKILL)

static func get_ladder_step(cube: Cube) -> int:
	#how far up the ladder it is: 0 plain, 1 Copper ... 9 Diamond
	return RareCubes.CUBE_LADDER.find(cube.cube_type) + 1

static func keep_over(drone: Drone, perch: Vector3) -> bool:
	#true once the Merchant is right over its cube and out past the layer's corners, so its beams can go on and go
	#in through open faces. While they're on, other drones nudging it can't push it off its spot
	var off := drone.dir.angle_to(perch)
	var hold := drone.latch_angle * 0.9
	if drone.tether_target == drone.target and drone.tether_reveal > 0.0 and off > hold:
		drone.dir = perch.slerp(drone.dir, hold / off)
		off = hold
	return off < drone.latch_angle and drone.radius > drone.get_orbit_radius() - drone.orbit_margin

static func needs_new_cube(drone: Drone) -> bool:
	#its cube went up a step (or can't go further). On the core it stays until the core breaks. A Diamond it just
	#polished waits to be beamed up (Abduction) until the layer has nothing lower left
	if drone.is_core(drone.target):
		return false
	if GridWork.is_abductable(drone.target) \
			and drone.grid.work.get_lowest_step() < drone.grid.work.get_step(drone.target):
		return true
	return not can_transmute(drone, drone.target) or not is_work_step(drone, drone.target)

static func get_other_merchants(drone: Drone) -> Array[Drone]:
	var found: Array[Drone] = []
	for child in DroneSearch.get_drones(drone.get_parent()):
		var other := child as Drone
		if other and other != drone and other.drone_type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE:
			found.append(other)
	return found

static func is_appraising(drone: Drone) -> bool:
	#a Merchant with its beams on the core: each one adds to the credits the core pays (see CubeGrid)
	return drone.drone_type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE and drone.tether_reveal >= 1.0 \
			and drone.is_valid_cube(drone.target) and drone.is_core(drone.target)

static func get_work_pulse(drone: Drone, cube: Variant) -> float:
	#where a Merchant beam's pulse is: how far its cube is through the step (or polish click), none on the core
	if drone.tether_reveal < 1.0 or not can_transmute(drone, cube):
		return -1.0
	return drone.grid.work.get_fraction(cube)

static func transmute(drone: Drone, delta: float) -> void:
	#every beam adds its time to its cube's step; once the beams on a cube have built up enough, it turns into
	#the next type (see GridWork.add_time)
	if delta <= 0.0:
		return
	for i in drone.beam_targets.size():
		var cube: Variant = drone.beam_targets[i]
		if not can_transmute(drone, cube):
			continue
		if GridWork.is_abductable(cube):
			abduct_time(drone, cube, delta)
		else:
			drone.grid.work.add_time(cube, delta)

static func abduct_time(drone: Drone, cube: Cube, seconds: float) -> void:
	#Abduction (a Cosmic Perk): once the beams on a Diamond add up to its time, the Merchant beams it up
	var work := drone.grid.work
	var built := work.get_progress(cube) + seconds
	work.progress[cube] = built
	if built >= GridWork.ABDUCT_SECONDS:
		DronePerks.abduct(drone, cube)
#endregion
