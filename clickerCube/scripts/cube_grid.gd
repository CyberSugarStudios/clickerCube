extends Node3D
class_name CubeGrid
#the handler for building the grids of cubes needed for the recursion element of the game

#region - SIGNALS
signal hp_changed
#endregion

#region - CONSTS
const CUBE_SCENE: PackedScene = preload("res://scenes/cube.tscn")
const CUBE_SPACING: float = 1.0
#endregion

#region - EXPORTS
@export var camera: Camera3D
@export var damage_numbers: DamageNumbers
@export var base_cube_hp: float = 10.0
@export var base_cube_credits: float = 10.0
@export var hp_growth_per_depth: float = 3.0
@export var credit_growth_per_depth: float = 2.5
@export var explosion_delay: float = 0.12
##how far the camera pulls back on the black hole core when drones are out, so their ring fits on screen
@export var core_camera_distance: float = 5.0
#endregion

#region - ONREADY
@onready var locked_preview: MultiMeshInstance3D = $LockedPreview
@onready var preview_blocker: CollisionShape3D = $PreviewBlocker/CollisionShape3D
#endregion

#region - VARS
var grid_size: int = 1
var grid_half: int = 0
var active_layer: int = 0
var grid_generation: int = 0
var shells: Array[Array] = []
var cells: Dictionary[Vector3i, Cube] = {}
var total_hp: float = 0.0
var total_max_hp: float = 0.0
var layer_hp: Array[float] = []
var layer_max_hp: Array[float] = []
var player_target: Cube
var camera_tween: Tween
var hp_dirty: bool = false
#endregion

func _ready() -> void:
	GameState.run_started.connect(start_run)
	start_run()

func _process(_delta: float) -> void:
	if hp_dirty:
		hp_dirty = false
		hp_changed.emit()

#region - RUN CONTROL
func start_run() -> void:
	if GameState.run_waiting:
		return
	if GameState.resume_pending:
		GameState.resume_pending = false
		grid_size = GameState.current_grid_size
		build_grid(grid_size, GameState.current_layer)
		return
	grid_size = 1 if GameState.run_number == 1 else GameState.get_max_grid_size()
	build_grid(grid_size)

func restart_grid() -> void:
	clear_grid()
	build_grid(grid_size)

func abandon_run() -> void:
	clear_grid()
	GameState.abandon_run()

func clear_grid() -> void:
	for cube: Cube in get_active_cubes():
		cube.is_broken = true
		cube.queue_free()
	grid_generation += 1
	cells.clear()
	shells.clear()
	active_layer = -1
	total_hp = 0.0
	total_max_hp = 0.0
	layer_hp.clear()
	layer_max_hp.clear()
	player_target = null
	show_locked_preview(-1)
	hp_dirty = true
#endregion

#region - BUILDING
func build_grid(size: int, start_layer: int = -1) -> void:
	cells.clear()
	grid_generation += 1
	@warning_ignore("integer_division")
	grid_half = size / 2
	active_layer = grid_half if start_layer < 0 else mini(start_layer, grid_half)
	shells.clear()
	for i in range(grid_half + 1):
		shells.append([])
	layer_hp.resize(grid_half + 1)
	layer_max_hp.resize(grid_half + 1)
	total_hp = 0.0
	total_max_hp = 0.0
	player_target = null

	for layer in range(grid_half + 1):
		var layer_total := get_layer_count(layer) * get_cube_hp(grid_half - layer)
		layer_max_hp[layer] = layer_total
		total_max_hp += layer_total
		if layer <= active_layer:
			layer_hp[layer] = layer_total
			total_hp += layer_total
		else:
			layer_hp[layer] = 0.0

	spawn_layer(active_layer)
	show_locked_preview(active_layer - 1)
	zoom_camera_to(active_layer * 2 + 1)
	hp_dirty = true
	GameState.set_grid_progress(size, active_layer)

func spawn_layer(layer: int) -> void:
	var depth := grid_half - layer
	for pos in get_layer_positions(layer):
		spawn_cube(pos, layer, depth)

func spawn_cube(grid_pos: Vector3i, cube_layer: int, depth: int) -> void:
	var cube := CUBE_SCENE.instantiate() as Cube
	cube.position = Vector3(grid_pos) * CUBE_SPACING
	cube.layer = cube_layer
	cube.grid_pos = grid_pos
	cube.max_hp = get_cube_hp(depth)
	cube.credit_reward = get_cube_credits(depth)
	cube.damaged.connect(_on_cube_damaged.bind(cube))
	cube.broken.connect(_on_cube_broken.bind(cube))
	add_child(cube)
	cells[grid_pos] = cube
	if cube_layer == 0 and GameState.has_skill(GameState.GOLDEN_CORE_SKILL):
		#Golden Core: the core counts as golden for HP and credits, but still looks like a black hole
		apply_cube_type(cube, GameState.GOLDEN_TYPE)
	else:
		roll_cube_type(cube)
	cube.set_locked(false)
	if cube_layer == 0:
		cube.become_black_hole()
	shells[cube_layer].append(cube)

func show_locked_preview(layer: int) -> void:
	var multimesh := locked_preview.multimesh
	if layer < 0:
		multimesh.instance_count = 0
		preview_blocker.set_deferred("disabled", true)
		return
	var positions := get_layer_positions(layer)
	multimesh.instance_count = positions.size()
	for i in positions.size():
		var place := Transform3D(Basis(), Vector3(positions[i]) * CUBE_SPACING)
		multimesh.set_instance_transform(i, place)
	var box := preview_blocker.shape as BoxShape3D
	box.size = Vector3.ONE * (layer * 2 + 1) * CUBE_SPACING
	preview_blocker.set_deferred("disabled", false)

func zoom_camera_to(visible_size: int) -> void:
	#closer for smaller grids, further away for larger grids
	if camera == null:
		return
	if camera_tween:
		camera_tween.kill()
	var target_z := visible_size * 1.6 + 1.0
	if visible_size <= 1 and GameState.get_drone_count() > 0:
		target_z = maxf(target_z, core_camera_distance)
	camera_tween = create_tween()
	camera_tween.tween_property(camera, "position:z", target_z, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
#endregion

#region - GRID MATH
func get_cube_hp(depth: int) -> float:
	return base_cube_hp * pow(hp_growth_per_depth, depth)

func get_cube_credits(depth: int) -> float:
	return base_cube_credits * pow(credit_growth_per_depth, depth)

func get_credits_per_hp() -> float:
	if active_layer < 0:
		return 0.0
	var depth := grid_half - active_layer
	return get_cube_credits(depth) / get_cube_hp(depth)

func get_layer_count(layer: int) -> int:
	return 1 if layer == 0 else 24 * layer * layer + 2

func get_layer_positions(layer: int) -> Array[Vector3i]:
	var positions: Array[Vector3i] = []
	for x in range(-layer, layer + 1):
		for y in range(-layer, layer + 1):
			for z in range(-layer, layer + 1):
				if maxi(absi(x), maxi(absi(y), absi(z))) == layer:
					positions.append(Vector3i(x, y, z))
	return positions
#endregion

#region - CUBE TYPES
func choose_cube_type() -> CubeTypeData:
	if GameState.has_skill(GameState.EXPLOSIVE_CUBES_SKILL) and randf() < GameState.explosive_chance:
		return GameState.EXPLOSIVE_TYPE
	if GameState.has_skill(GameState.GOLD_CUBE_SKILL) and randf() < GameState.gold_cube_chance:
		return GameState.GOLDEN_TYPE
	if GameState.has_skill(GameState.SILVER_SKILL) and randf() < GameState.BASE_SILVER_CHANCE:
		return GameState.SILVER_TYPE
	if GameState.has_skill(GameState.COPPER_SKILL) and randf() < GameState.BASE_COPPER_CHANCE:
		return GameState.COPPER_TYPE
	return null

func roll_cube_type(cube: Cube) -> void:
	var chosen := choose_cube_type()
	if chosen:
		apply_cube_type(cube, chosen)

func apply_cube_type(cube: Cube, cube_type: CubeTypeData) -> void:
	var old_max := cube.max_hp
	cube.cube_type = cube_type
	cube.max_hp *= cube_type.hp_mult
	cube.cur_hp = cube.max_hp
	cube.credit_reward *= cube_type.credit_mult
	var extra := cube.max_hp - old_max
	total_hp += extra
	total_max_hp += extra
	layer_hp[cube.layer] += extra
	layer_max_hp[cube.layer] += extra

func get_cube_value(cube: Cube) -> float:
	var value := cube.credit_reward
	if cube.cube_type == GameState.GOLDEN_TYPE:
		value *= 1.0 + GameState.gold_payout_bonus / GameState.GOLDEN_TYPE.credit_mult
		if GameState.has_skill(GameState.GOLDEN_BURST_SKILL):
			value *= GameState.GOLDEN_BURST_CREDITS_MULT
	return value
#endregion

#region - DAMAGE & BREAKING
func _on_cube_damaged(amount: float, cube: Cube) -> void:
	total_hp -= amount
	layer_hp[cube.layer] -= amount
	hp_dirty = true
	GameState.add_credits(get_cube_value(cube) * amount / cube.max_hp)

func _on_cube_broken(_credit_reward: float, cube: Cube) -> void:
	shells[cube.layer].erase(cube)
	cells.erase(cube.grid_pos)
	if cube_explodes(cube):
		explode_after_delay(cube.grid_pos, grid_generation, cube.layer)

	if not shells[active_layer].is_empty():
		return

	layer_hp[active_layer] = 0.0

	active_layer -= 1
	if active_layer < 0:
		total_hp = 0.0
		hp_dirty = true
		if grid_size >= GameState.get_max_grid_size():
			GameState.complete_run()
		else:
			grid_size += 2
			build_grid(grid_size)
	else:
		spawn_layer(active_layer)
		show_locked_preview(active_layer - 1)
		zoom_camera_to(active_layer * 2 + 1)
		hp_dirty = true
		GameState.set_grid_progress(grid_size, active_layer)

func get_active_layer_hp() -> float:
	return layer_hp[active_layer] if active_layer >= 0 else 0.0

func get_active_layer_max_hp() -> float:
	return layer_max_hp[active_layer] if active_layer >= 0 else 0.0
#endregion

#region - DRONE SUPPORT
func get_active_cubes() -> Array:
	if active_layer < 0 or shells.is_empty():
		return []
	return shells[active_layer]

func get_visible_size() -> int:
	return maxi(active_layer, 0) * 2 + 1
#endregion

#region - EXPLOSIONS & SPLASH
func cube_explodes(cube: Cube) -> bool:
	if cube.cube_type == null:
		return false
	if cube.cube_type.explodes:
		return true
	return cube.cube_type == GameState.GOLDEN_TYPE and GameState.has_skill(GameState.GOLDEN_BURST_SKILL)

func explode_after_delay(center: Vector3i, generation: int, layer: int) -> void:
	await get_tree().create_timer(explosion_delay).timeout
	if generation != grid_generation:
		return
	var damage := GameState.click_damage * GameState.explosion_damage_mult
	for cube in get_cubes_in_radius(center, GameState.explosion_radius):
		if cube.layer != layer:
			continue
		var hit := damage
		if cube_explodes(cube):
			hit = maxf(damage, cube.cur_hp)
		if cube.take_damage(hit) and damage_numbers:
			damage_numbers.spawn(hit, cube.global_position, false)

func get_cubes_in_radius(center: Vector3i, radius: int) -> Array[Cube]:
	var found: Array[Cube] = []
	for x in range(-radius, radius + 1):
		for y in range(-radius, radius + 1):
			for z in range(-radius, radius + 1):
				if x == 0 and y == 0 and z == 0:
					continue
				var cube: Cube = cells.get(center + Vector3i(x, y, z))
				if cube:
					found.append(cube)
	return found

func apply_splash(center: Vector3i, amount: float) -> void:
	for cube in get_cubes_in_radius(center, 1):
		cube.take_damage(amount)
#endregion
