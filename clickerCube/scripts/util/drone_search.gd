class_name DroneSearch
extends RefCounted
#quick lookups that keep big swarms and big grids cheap: every drone (gathered once a frame), the drones near
#one (for keeping apart) and the nearest cube to one, found without looking at every cube in reach

#how far (in cubes) around the spot under a drone it looks for its nearest cube, a small patch and then a wider
#one, before Drone.pick_best looks at every cube in reach
const NEAR_RADII: Array[int] = [2, 5]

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
		#two directions this close are this far apart (the chord), so they're in the same or touching cells
		bucket_size = maxf(2.0 * sin(angle * 0.5), 0.05)
		for other in get_drones(drone.get_parent()):
			(buckets.get_or_add(get_bucket(other.dir), []) as Array).append(other)
	var found: Array[Drone] = []
	var home := get_bucket(drone.dir)
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var bucket: Array = buckets.get(home + Vector3i(x, y, z), [])
				if not bucket.is_empty():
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
	var claimed := drone.get_claimed_targets()
	for radius in NEAR_RADII:
		var best: Cube = null
		var best_angle := INF
		for x in range(-radius, radius + 1):
			for y in range(-radius, radius + 1):
				for z in range(-radius, radius + 1):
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
