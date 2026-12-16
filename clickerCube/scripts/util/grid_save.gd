class_name GridSave
extends RefCounted
#the cubes in play, for the save file, and putting them back when the run resumes

static func get_state(grid: CubeGrid) -> Dictionary:
	#every open layer's cubes as they are now: per layer, one entry for each place in it (in get_layer_positions
	#order), "x" where the cube is gone, else its type, HP share, polish clicks and Merchant progress, left off when
	#plain, whole, 0 and 0. Types are listed once and entries give their place in that list
	if grid.active_layer < 0 or grid.shells.is_empty():
		return {}
	var types: Array[String] = []
	var layers: Dictionary = {}
	for layer in range(grid.inner_layer, grid.active_layer + 1):
		var entries := PackedStringArray()
		for pos in grid.get_layer_positions(layer):
			var cube: Cube = grid.cells.get(pos)
			entries.append(encode_cube(grid, cube, types) if cube and not cube.is_broken else "x")
		layers[str(layer)] = ";".join(entries)
	return {"size": grid.grid_size, "layer": grid.active_layer, "types": types, "layers": layers}

static func encode_cube(grid: CubeGrid, cube: Cube, types: Array[String]) -> String:
	var fields := PackedStringArray()
	if cube.cube_type == null:
		fields.append("")
	else:
		var id := String(cube.cube_type.id)
		if not types.has(id):
			types.append(id)
		fields.append(str(types.find(id)))
	var share := cube.cur_hp / cube.max_hp if cube.max_hp > 0.0 else 1.0
	fields.append("" if share >= 0.99995 else String.num(share, 4))
	fields.append(str(cube.polish_clicks) if cube.polish_clicks > 0 else "")
	var progress := grid.work.get_progress(cube)
	fields.append(String.num(progress, 2) if progress > 0.0 else "")
	while not fields.is_empty() and fields[fields.size() - 1] == "":
		fields.remove_at(fields.size() - 1)
	return ",".join(fields)

static func restore(grid: CubeGrid, state: Dictionary) -> void:
	#puts the cubes back as the save had them, for the grid and layer it was saved on: their types, HP, polish and
	#Merchant progress, and the broken ones gone
	if state.is_empty() or int(state.get("size", -1)) != grid.grid_size \
			or int(state.get("layer", -2)) != grid.active_layer:
		return
	var types: Array = state.get("types", [])
	var layers: Dictionary = state.get("layers", {})
	for key: Variant in layers:
		var layer := int(key)
		if layer < grid.inner_layer or layer > grid.active_layer:
			continue
		var positions := grid.get_layer_positions(layer)
		var entries := String(layers[key]).split(";")
		if entries.size() != positions.size():
			continue
		for i in positions.size():
			var cube: Cube = grid.cells.get(positions[i])
			if cube == null:
				continue
			if entries[i] == "x":
				grid.remove_cube(cube)
			else:
				restore_cube(grid, cube, entries[i].split(","), types)
	grid.hp_dirty = true

static func restore_cube(grid: CubeGrid, cube: Cube, fields: PackedStringArray, types: Array) -> void:
	#the core's type comes from Golden Core, so only its HP goes back
	if cube.layer > 0:
		var cube_type: CubeTypeData = null
		if fields[0] != "" and int(fields[0]) < types.size():
			cube_type = find_cube_type(StringName(String(types[int(fields[0])])))
		if cube_type != cube.cube_type:
			grid.change_cube_type(cube, cube_type, false)
	var share := float(fields[1]) if fields.size() > 1 and fields[1] != "" else 1.0
	var hp := cube.max_hp * clampf(share, 0.0001, 1.0)
	grid.total_hp += hp - cube.cur_hp
	grid.layer_hp[cube.layer] += hp - cube.cur_hp
	cube.cur_hp = hp
	var polish := int(fields[2]) if fields.size() > 2 and fields[2] != "" else 0
	if polish != cube.polish_clicks:
		grid.work.count_cube(cube, -1)
		cube.polish_clicks = polish
		grid.work.count_cube(cube, 1)
		cube.update_polish_look()
	if fields.size() > 3 and fields[3] != "":
		grid.work.progress[cube] = float(fields[3])

static func find_cube_type(id: StringName) -> CubeTypeData:
	#a cube type by its id: Explosive, or one on the metal and gem ladder
	if id == GameState.EXPLOSIVE_TYPE.id:
		return GameState.EXPLOSIVE_TYPE
	for cube_type in GameState.CUBE_LADDER:
		if cube_type.id == id:
			return cube_type
	return null
