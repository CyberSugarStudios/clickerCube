class_name FaceCulling
extends RefCounted
#hides the cubes the camera can't see, so big grids draw far fewer of them. A face only shows from the side it
#points to, so a cube shows while one of its open faces (nothing against it) points toward the camera. That
#hides most of the far side of the cube, and every cube under the others (Deep Breach's inner layers)

#the six ways a cube's faces point, in the order of Cube.open_faces' bits (two per axis: + then -)
const DIRS: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1)]

var grid: CubeGrid
#for each direction, the cubes with an open face that way, by their place along its axis
var slabs: Array[Dictionary] = []
#for each direction, where its faces stop showing: +x faces show at x below limits[0], -x faces at x above
#limits[1], and so on
var limits: PackedInt32Array = [0, 0, 0, 0, 0, 0]

func _init(owner: CubeGrid) -> void:
	grid = owner

func reset() -> void:
	#a new grid: nothing filed yet, and the limits as the camera is now
	slabs.clear()
	for i in DIRS.size():
		slabs.append({})
	limits = get_view_limits()

func clear() -> void:
	slabs.clear()

func is_filled(pos: Vector3i) -> bool:
	#a cube is there, or the place is in the locked layers under the open ones (the locked preview covers them)
	if grid.cells.has(pos):
		return true
	return maxi(absi(pos.x), maxi(absi(pos.y), absi(pos.z))) < grid.inner_layer

func refresh_faces(cube: Cube) -> void:
	#works out which of the cube's faces are open, files the new ones by direction and shows or hides the cube.
	#Faces only ever open (cubes go, they don't come back), so each is filed once
	var faces := 0
	for d in DIRS.size():
		if not is_filled(cube.grid_pos + DIRS[d]):
			faces |= 1 << d
	var added := faces & ~cube.open_faces
	cube.open_faces = faces
	for d in DIRS.size():
		if added & (1 << d):
			(slabs[d].get_or_add(cube.grid_pos[d >> 1], []) as Array).append(cube)
	update_cube(cube)

func reveal_around(pos: Vector3i) -> void:
	#a cube is gone: each cube beside it has the face toward it open now (the one pointing the other way, which is
	#the other of its pair in DIRS), and nothing else about it changed
	for d in DIRS.size():
		var beside: Cube = grid.cells.get(pos + DIRS[d])
		if beside:
			open_face(beside, d ^ 1)

func open_face(cube: Cube, d: int) -> void:
	var bit := 1 << d
	if cube.open_faces & bit:
		return
	cube.open_faces |= bit
	var along := cube.grid_pos[d >> 1]
	(slabs[d].get_or_add(along, []) as Array).append(cube)
	if not cube.visible and is_face_shown(d, along):
		cube.set_shown(true)

func is_face_shown(d: int, along: int) -> bool:
	#a face pointing DIRS[d], this far along its axis, can be seen from the camera
	return along < limits[d] if d % 2 == 0 else along > limits[d]

func update_cube(cube: Cube) -> void:
	var shown := false
	for d in DIRS.size():
		if cube.open_faces & (1 << d) and is_face_shown(d, cube.grid_pos[d >> 1]):
			shown = true
			break
	if cube.visible != shown:
		cube.set_shown(shown)

func get_view_limits() -> PackedInt32Array:
	#where faces of each direction stop showing for the camera as it is now. A face counts as showing once the
	#camera is past the middle of its cube, which errs toward showing one too many. Past the grid's edge it's
	#all the same, so the limits stop there
	var found := PackedInt32Array([0, 0, 0, 0, 0, 0])
	var reach := grid.grid_half + 1
	if grid.camera == null:
		for d in found.size():
			found[d] = reach if d % 2 == 0 else -reach
		return found
	var cam := grid.to_local(grid.camera.global_position) / CubeGrid.CUBE_SPACING
	for d in found.size():
		var along := cam[d >> 1]
		found[d] = clampi(ceili(along) if d % 2 == 0 else floori(along), -reach, reach)
	return found

func update_view() -> void:
	#every frame: the slabs of faces that just turned toward or away from the camera have their cubes shown or
	#hidden. Usually nothing changes; turning past one of the grid's faces changes that face's cubes
	if slabs.is_empty():
		return
	var now := get_view_limits()
	for d in now.size():
		var old := limits[d]
		if now[d] == old:
			continue
		limits[d] = now[d]
		for along in range(mini(old, now[d]), maxi(old, now[d]) + 1):
			var slab: Array = slabs[d].get(along, [])
			if slab.is_empty():
				continue
			#broken cubes drop out of the slab as it goes
			var kept: Array = []
			for item: Variant in slab:
				if is_instance_valid(item) and not (item as Cube).is_broken:
					kept.append(item)
					update_cube(item)
			slabs[d][along] = kept
