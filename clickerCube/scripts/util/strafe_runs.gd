extends RefCounted
class_name StrafeRuns
#plans Flame drones' strafing runs (Incendiary): a line of cubes across the current layer that turns over a face's
#edge onto the next face when it runs out of room, with a row beside it for each extra flame stream (tethers).
#Runs start at a cube that isn't burning and that no other fire drone is headed for. Lines over more such cubes
#win, then longer lines, then lines that start closer to the drone. Everything here is static

#the six straight steps through the grid
const STEPS: Array[Vector3i] = [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]
#a line's score: this much for each cube in it to light, this much for each cube in it, less this much for
#each radian the drone has to fly to its start
const UNLIT_SCORE: float = 10.0
const LENGTH_SCORE: float = 1.0
const DISTANCE_COST: float = 3.0
#runs may start at any cube to light within this angle of the drone, or at the nearest one
const NEAR_ANGLE: float = 0.6

#one planned run
class Run:
	##the cubes the drone flies over, in order
	var path: Array[Cube] = []
	##for each cube in path, the cubes its flame streams burn: the path cube first, then the rows beside it.
	##Where a side row has no cube (past the layer's edge, or broken), that stream burns the path cube instead
	var bands: Array[Array] = []
	##for each cube in path, how far over each stream's cube is along `side` (0 for the path cube itself)
	var band_offsets: Array[PackedInt32Array] = []
	##the line the drone flies along, in grid space: half a cube before the first cube, each cube's center,
	##then half a cube past the last
	var points: PackedVector3Array = []
	##the direction the side rows lie in from the path; it stays the same around corners
	var side: Vector3i = Vector3i.ZERO
	##the step each path cube was reached by (the first cube's is the run's starting direction)
	var steps: Array[Vector3i] = []

	func get_point(along: float) -> Vector3:
		#the point `along` cubes down the line (0 to path.size()); cube k's center is at k + 0.5
		var count := path.size()
		if along <= 0.5:
			return points[0].lerp(points[1], clampf(along / 0.5, 0.0, 1.0))
		if along >= count - 0.5:
			return points[count].lerp(points[count + 1], clampf((along - (count - 0.5)) / 0.5, 0.0, 1.0))
		var from := floori(along - 0.5)
		return points[from + 1].lerp(points[from + 2], along - 0.5 - from)

	func get_side_point(along: float, offset: int) -> Vector3:
		return get_point(along) + Vector3(side) * offset

	func get_cubes() -> Array[Cube]:
		#every cube the run burns, once each
		var found: Dictionary[Cube, bool] = {}
		for band in bands:
			for i in band.size():
				var cube: Variant = band[i]
				if is_instance_valid(cube):
					found[cube] = true
		var cubes: Array[Cube] = []
		cubes.assign(found.keys())
		return cubes

	func has_live_cube(from: int = 0) -> bool:
		#a cube still standing in the bands from this path index on (all of them by default)
		for b in range(maxi(from, 0), bands.size()):
			var band: Array = bands[b]
			for i in band.size():
				if Drone.is_live(band[i]):
					return true
		return false

static func plan(drone: Drone, length: int, streams: int) -> Run:
	#the drone's next run, or null when there's no cube to light (then it holds on one cube instead)
	var layer := drone.grid.active_layer
	if layer <= 0:
		return null
	var lit_soon := drone.get_lit_soon()
	var starts: Array[Cube] = []
	var nearest: Cube = null
	var nearest_angle := INF
	for cube: Cube in drone.grid.get_active_cubes():
		#runs sweep the outermost layer's faces (Deep Breach's inner cubes in reach aren't on them)
		if cube.layer != layer or not drone.is_unlit(cube) or lit_soon.has(cube):
			continue
		var angle := drone.dir.angle_to(drone.get_hover_dir(cube))
		if angle < NEAR_ANGLE:
			starts.append(cube)
		if angle < nearest_angle:
			nearest = cube
			nearest_angle = angle
	if nearest == null:
		return null
	if not starts.has(nearest):
		starts.append(nearest)
	var best: Run = null
	var best_score := -INF
	for start in starts:
		var start_cost := DISTANCE_COST * drone.dir.angle_to(drone.get_hover_dir(start))
		for normal in get_normals(start.grid_pos, layer):
			for step in STEPS:
				if step == normal or step == -normal:
					continue
				var run := walk(drone, start, step, normal, length)
				var score := LENGTH_SCORE * run.path.size() - start_cost
				for cube in run.path:
					if drone.is_unlit(cube) and not lit_soon.has(cube):
						score += UNLIT_SCORE
				if score > best_score:
					best = run
					best_score = score
	add_bands(drone, best, streams, lit_soon)
	return best

static func get_normals(pos: Vector3i, layer: int) -> Array[Vector3i]:
	#the outward directions of the layer's faces this cube is on: one, or two or three on an edge or corner
	var normals: Array[Vector3i] = []
	for axis in 3:
		if absi(pos[axis]) == layer:
			var normal := Vector3i.ZERO
			normal[axis] = signi(pos[axis])
			normals.append(normal)
	return normals

static func walk(drone: Drone, start: Cube, step: Vector3i, normal: Vector3i, length: int) -> Run:
	#up to `length` cubes from start, one step at a time. At a face's edge the line turns down over it onto the
	#next face; it stops at a missing cube, or before it would come back around to a cube it already crossed
	var run := Run.new()
	run.side = Vector3i(Vector3(step).cross(Vector3(normal)).round())
	run.path.append(start)
	run.steps.append(step)
	var pos := start.grid_pos
	var layer := start.layer
	while run.path.size() < length:
		var next := pos + step
		if absi(next.x) > layer or absi(next.y) > layer or absi(next.z) > layer:
			#over the edge: the old face's outward direction turns into the way down the new face
			var down := -normal
			normal = step
			step = down
			next = pos + step
		var cube: Variant = drone.grid.cells.get(next)
		if not drone.is_valid_cube(cube) or (cube as Cube).layer != layer or run.path.has(cube):
			break
		run.path.append(cube)
		run.steps.append(step)
		pos = next
	run.points.append(start.position - Vector3(run.steps[0]) * 0.5)
	for cube in run.path:
		run.points.append(cube.position)
	var last := run.path.size() - 1
	run.points.append(run.path[last].position + Vector3(run.steps[last]) * 0.5)
	return run

static func add_bands(drone: Drone, run: Run, streams: int, lit_soon: Dictionary[Cube, bool]) -> void:
	#with more than one stream, the side rows go on whichever side lights the most (then has the most cubes,
	#then is the most centered); every path cube gets the same offsets
	var offsets: Array[int] = [0]
	var best_score := -INF
	for first in range(1 - streams, 1):
		var window: Array[int] = []
		for offset in range(first, first + streams):
			if offset != 0:
				window.append(offset)
		var score := -absf(first + (streams - 1) / 2.0) * 0.01
		for cube in run.path:
			for offset in window:
				var beside: Variant = get_beside(drone, cube, run.side, offset)
				if beside != null:
					score += 1.0
					if drone.is_unlit(beside) and not lit_soon.has(beside):
						score += UNLIT_SCORE
		if score > best_score:
			best_score = score
			offsets = [0]
			offsets.append_array(window)
	for cube in run.path:
		var band: Array = []
		var used := PackedInt32Array()
		for offset in offsets:
			var beside: Variant = cube if offset == 0 else get_beside(drone, cube, run.side, offset)
			band.append(beside if beside != null else cube)
			used.append(offset if beside != null else 0)
		run.bands.append(band)
		run.band_offsets.append(used)

static func get_beside(drone: Drone, cube: Cube, side: Vector3i, offset: int) -> Variant:
	#the living cube `offset` rows over from cube in the same layer, or null
	var beside: Variant = drone.grid.cells.get(cube.grid_pos + side * offset)
	if drone.is_valid_cube(beside) and (beside as Cube).layer == cube.layer:
		return beside
	return null
