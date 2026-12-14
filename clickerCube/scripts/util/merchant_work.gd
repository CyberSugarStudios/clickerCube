extends RefCounted
class_name MerchantWork
#picks the cubes Merchant Drones turn up the cube ladder. Each Merchant takes a cube of its own, with a beam on each
#of the cubes beside it that it can turn along with it, so they spread out over the layer. They always work the
#lowest step of the ladder that has a cube no other drone is on (plain, then Copper and on), so the layer goes up
#a step at a time. A Merchant looks around its last cube first, so it works its way across the layer; searching
#the whole layer takes a while on big cubes, so only one Merchant does it a frame. Everything here is static

#how far (in cubes) a Merchant looks around its last cube for its next one before it searches the whole layer
const SEARCH_RADIUS: int = 3

#the last frame a Merchant searched the whole layer
static var layer_search_frame: int = -1

static func pick_cube(drone: Drone) -> Cube:
	#its next cube, or null. Null with drone.search_waiting set means another Merchant searched the whole layer
	#this frame, so it tries again next frame. Once only the core is left, the core
	drone.search_waiting = false
	var grid := drone.grid
	var lowest := grid.get_lowest_work_step()
	if lowest < 0:
		var cubes := grid.get_active_cubes()
		if cubes.size() == 1 and drone.is_valid_cube(cubes[0]) and drone.is_core(cubes[0]):
			return cubes[0]
		return null
	var claimed := get_claims(drone)
	var step := get_free_step(grid, claimed)
	if step < 0:
		#every cube it could turn has a drone on it: it helps out on the lowest step
		step = lowest
		claimed.clear()
	var found := find_near(drone, step, claimed)
	if found == null:
		found = search_layer(drone, step, claimed)
	return found

static func get_claims(drone: Drone) -> Dictionary[Cube, bool]:
	#the cubes other drones are on: their targets, and every cube other Merchants' beams hold
	var claimed: Dictionary[Cube, bool] = {}
	for child in drone.get_parent().get_children():
		var other := child as Drone
		if other == null or other == drone:
			continue
		if is_instance_valid(other.target):
			claimed[other.target] = true
		if other.drone_type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE:
			#by index, so a freed cube goes straight to is_instance_valid
			for i in other.beam_targets.size():
				var cube: Variant = other.beam_targets[i]
				if is_instance_valid(cube):
					claimed[cube] = true
	return claimed

static func get_free_step(grid: CubeGrid, claimed: Dictionary[Cube, bool]) -> int:
	#the lowest step with a cube on it that no other drone is on (from the grid's count of each step), or -1
	var taken := PackedInt32Array()
	taken.resize(grid.work_counts.size())
	for cube: Cube in claimed:
		if cube.layer == grid.active_layer:
			var step := grid.get_work_step(cube)
			if step >= 0:
				taken[step] += 1
	for step in grid.work_counts.size():
		if grid.work_counts[step] > taken[step]:
			return step
	return -1

static func get_step_type(step: int) -> CubeTypeData:
	#what a cube on this step of the ladder is: plain (null) for 0, then Copper and on
	return null if step == 0 else GameState.CUBE_LADDER[step - 1]

static func find_near(drone: Drone, step: int, claimed: Dictionary[Cube, bool]) -> Cube:
	#the best cube on the step within a few cubes of its last one (of the spot under it, the first time on a
	#layer). In order: one in its own patch (nearer to it than to any other Merchant); one that takes it away
	#from the nearest other Merchant at least as far as it flies (so ones that start bunched up drift apart);
	#then the nearest
	var grid := drone.grid
	var layer := grid.active_layer
	var center := drone.work_pos
	if drone.work_layer != layer:
		var to := drone.dir
		var widest := maxf(absf(to.x), maxf(absf(to.y), absf(to.z)))
		center = Vector3i((to * (layer / maxf(widest, 0.001))).round())
	var step_type := get_step_type(step)
	var others := drone.get_other_merchants()
	var best: Cube = null
	var best_rank: Array = []
	for x in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
		for y in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
			for z in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
				var cube: Cube = grid.cells.get(center + Vector3i(x, y, z))
				if cube == null or cube.layer != layer or cube.cube_type != step_type or claimed.has(cube) \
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
	var step_type := get_step_type(step)
	var others := drone.get_other_merchants()
	var best: Cube = null
	var best_own := false
	var best_nearness := -INF
	for cube: Cube in drone.grid.get_active_cubes():
		if cube.cube_type != step_type or claimed.has(cube) or not drone.is_valid_cube(cube) or drone.is_core(cube):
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
	#drone on them. The ones beside its cube come before the ones across a corner from it
	var target := drone.target
	var claimed := get_claims(drone)
	var beside: Array[Cube] = []
	var across: Array[Cube] = []
	for cube in drone.grid.get_cubes_in_radius(target.grid_pos, 1):
		if cube.layer != target.layer or claimed.has(cube) or not drone.can_transmute(cube) \
				or Drone.get_ladder_step(cube) != drone.target_step or not opens_like(cube, target):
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
