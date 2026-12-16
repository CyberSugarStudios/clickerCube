class_name DroneSearch
extends RefCounted
#quick lookups that keep big swarms and big grids cheap: every drone (gathered once a frame), the drones near
#one (for keeping apart) and the nearest cube to one, found without looking at every cube in reach

#how far (in cubes) around the spot under a drone it looks for its nearest cube, a small patch and then a wider
#one, before sample_nearest and then Drone.pick_best take over
const NEAR_RADII: Array[int] = [2, 5]
#how many cubes sample_nearest looks at
const SAMPLE_SIZE: int = 256

static var drones: Array[Drone] = []
static var drones_frame: int = -1
#the drones by which way they are from the grid, in cells about as wide as the separation angle, so the ones
#near a drone are in its cell or the cells touching it. Rebuilt once a frame
static var buckets: Dictionary[Vector3i, Array] = {}
static var bucket_size: float = 1.0
static var buckets_frame: int = -1

static func get_drones(manager: Node) -> Array[Drone]:
	#every drone under the drone manager, gathered once a frame for all of them to share
	var frame := Engine.get_process_frames()
	if frame != drones_frame or manager == null:
		drones_frame = frame
		drones.clear()
		if manager:
			for child in manager.get_children():
				var drone := child as Drone
				if drone:
					drones.append(drone)
	return drones

static func get_nearby(drone: Drone, angle: float) -> Array[Drone]:
	#the drones within about this angle of this one (it's one of them), and a few a bit further off
	var frame := Engine.get_process_frames()
	if frame != buckets_frame:
		buckets_frame = frame
		buckets.clear()
		#two directions this close are this far apart (the chord). The cells are twice that, so the ones it's near
		#are in its own cell or the one beside it on the side of the cell it's on: 8 cells, not 27
		bucket_size = maxf(4.0 * sin(angle * 0.5), 0.1)
		for other in get_drones(drone.get_parent()):
			(buckets.get_or_add(get_bucket(other.dir), []) as Array).append(other)
	var found: Array[Drone] = []
	var spot := drone.dir / bucket_size
	var home := Vector3i(spot.floor())
	var side := Vector3i(
			1 if spot.x - home.x >= 0.5 else -1,
			1 if spot.y - home.y >= 0.5 else -1,
			1 if spot.z - home.z >= 0.5 else -1)
	for x in 2:
		for y in 2:
			for z in 2:
				var bucket: Variant = buckets.get(home + Vector3i(side.x * x, side.y * y, side.z * z))
				if bucket != null:
					found.append_array(bucket)
	return found

static func get_bucket(dir: Vector3) -> Vector3i:
	return Vector3i((dir / bucket_size).floor())

static func find_nearest_cube(drone: Drone) -> Cube:
	#the nearest cube in reach that no other drone is on, from the ones around the spot under the drone (on the
	#outermost layer, and the open ones under it); null when there's none close by
	var grid := drone.grid
	var layer := grid.active_layer
	if layer < 1:
		return null
	var to := drone.dir
	var widest := maxf(absf(to.x), maxf(absf(to.y), absf(to.z)))
	var center := Vector3i((to * (layer / maxf(widest, 0.001))).round())
	#the face the spot is on, and how deep the open layers go under it: there are no cubes past those, so the
	#patch looked at is only that deep (on the faces beside it at an edge too: past that, sample_nearest finds them)
	var axis := 0 if widest == absf(to.x) else (1 if widest == absf(to.y) else 2)
	var depth := grid.get_open_layers() - 1
	var claimed := drone.get_claimed_targets()
	for radius in NEAR_RADII:
		var best: Cube = null
		var best_angle := INF
		var low := Vector3i(-radius, -radius, -radius)
		var high := Vector3i(radius, radius, radius)
		low[axis] = -depth if center[axis] > 0 else 0
		high[axis] = 0 if center[axis] > 0 else depth
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				for z in range(low.z, high.z + 1):
					var cube: Cube = grid.cells.get(center + Vector3i(x, y, z))
					if cube == null or claimed.has(cube) or not drone.is_valid_cube(cube):
						continue
					var angle := to.angle_to(drone.get_hover_dir(cube))
					if angle < best_angle:
						best = cube
						best_angle = angle
		if best:
			return best
	return null

static func sample_nearest(drone: Drone, cubes: Array) -> Cube:
	#on a big layer, the nearest free cube out of an even spread of SAMPLE_SIZE of them (looking at all of them
	#every time a drone moves on is what made big grids slow); null when there are few cubes or none is free
	if cubes.size() <= SAMPLE_SIZE * 2:
		return null
	var claimed := drone.get_claimed_targets()
	var step := cubes.size() / float(SAMPLE_SIZE)
	var at := randf() * step
	var best: Cube = null
	var best_angle := INF
	while at < cubes.size():
		var cube: Cube = cubes[int(at)]
		at += step
		if claimed.has(cube) or not drone.is_valid_cube(cube):
			continue
		var angle := drone.dir.angle_to(drone.get_hover_dir(cube))
		if angle < best_angle:
			best = cube
			best_angle = angle
	return best
