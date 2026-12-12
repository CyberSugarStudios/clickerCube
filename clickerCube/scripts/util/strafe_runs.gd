extends RefCounted
class_name StrafeRuns
#plans Flame drones' strafing runs (Incendiary): a row of cubes in a straight line across one face of the
#current layer. Rows with cubes that aren't burning (and that no other fire drone is headed for) win, then
#longer rows, then rows that start closer to the drone. Everything here is static

#the six straight lines through the grid; the two that leave the drone's face end the row at once
const STEPS: Array[Vector3i] = [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]
#a row's score: this much for each cube in it to light, this much for each cube in it, less this much for
#each radian the drone has to fly to its start
const UNLIT_SCORE: float = 10.0
const LENGTH_SCORE: float = 1.0
const DISTANCE_COST: float = 3.0
#rows may start at any cube within this angle of the drone, at the nearest cube, or at the nearest cube to light
const NEAR_ANGLE: float = 0.6

static func plan(drone: Drone, length: int) -> Array[Cube]:
	#the cubes of the drone's next run, in the order it passes over them; empty when there's nothing to strafe
	var lit_soon := drone.get_lit_soon()
	var starts: Array[Cube] = []
	var nearest: Cube = null
	var nearest_angle := INF
	var nearest_unlit: Cube = null
	var nearest_unlit_angle := INF
	for cube: Cube in drone.grid.get_active_cubes():
		if not drone.is_valid_cube(cube):
			continue
		var angle := drone.dir.angle_to(drone.get_hover_dir(cube))
		if angle < NEAR_ANGLE:
			starts.append(cube)
		if angle < nearest_angle:
			nearest = cube
			nearest_angle = angle
		if angle < nearest_unlit_angle and drone.is_unlit(cube) and not lit_soon.has(cube):
			nearest_unlit = cube
			nearest_unlit_angle = angle
	if nearest == null:
		return []
	if drone.is_core(nearest):
		var core: Array[Cube] = [nearest]
		return core
	for extra: Cube in [nearest, nearest_unlit]:
		if extra and not starts.has(extra):
			starts.append(extra)
	var best: Array[Cube] = []
	var best_score := -INF
	for start in starts:
		var start_cost := DISTANCE_COST * drone.dir.angle_to(drone.get_hover_dir(start))
		for step in STEPS:
			var row := get_row(drone, start, step, length)
			var score := LENGTH_SCORE * row.size() - start_cost
			for cube in row:
				if drone.is_unlit(cube) and not lit_soon.has(cube):
					score += UNLIT_SCORE
			if score > best_score:
				best = row
				best_score = score
	return best

static func get_row(drone: Drone, start: Cube, step: Vector3i, length: int) -> Array[Cube]:
	#up to `length` cubes from start, one step at a time, stopping at the face's edge or a missing cube
	var row: Array[Cube] = [start]
	var pos := start.grid_pos
	while row.size() < length:
		pos += step
		var next: Variant = drone.grid.cells.get(pos)
		if not drone.is_valid_cube(next) or (next as Cube).layer != start.layer:
			break
		row.append(next)
	return row
