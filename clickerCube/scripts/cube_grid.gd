extends Node3D
class_name CubeGrid
#the handler for building the grids of cubes needed for the recursion element of the game

#region - SIGNALS
signal hp_changed
#Midas Touch turned a Metal Cube into the next metal up (from a click, its splash or a burn)
signal midas_raised(cube: Cube)
#a Merchant Drone finished polishing a Gem Cube (Lapidary)
signal gem_polished(cube: Cube)
#endregion

#region - CONSTS
const CUBE_SCENE: PackedScene = preload("res://scenes/cube.tscn")
const BLAST_SCENE: PackedScene = preload("res://scenes/fx/blast.tscn")
const CUBE_SPACING: float = 1.0
#each band of an Explosive Cube's blast, innermost first, takes this share of the Explosive Cube's max HP, by the
#blast's radius (each Explosion Radius level adds a band). An Explosive Cube has half a plain cube's HP, so only the
#200% band breaks plain cubes, and Metal and Gem Cubes outlast every band
const BLAST_BAND_SHARES: Array[Array] = [[], [2.0], [2.0, 0.5], [2.0, 1.0, 0.5], [2.0, 1.0, 0.5, 0.25]]
#Explosive Cubes: blast damage pays this many times the credits other damage does
const BLAST_CREDITS_MULT: float = 1.5
const MIDAS_REACH_SKILL: SkillNodeData = preload("res://resources/skills/midas_reach.tres")
const FLAMES_OF_MIDAS_SKILL: SkillNodeData = preload("res://resources/skills/flames_of_midas.tres")
#Flames of Midas: each burn tick on a Metal Cube has this share of the Midas Touch chance
const BURN_MIDAS_SHARE: float = 0.5
#the group the grid is in, so the save can find it
const GROUP: StringName = &"cube_grid"
#seconds between passes over the fires
const BURN_STEP: float = 0.1
#endregion

#region - STATIC
#every grid step from a blast's center out to its radius, for each radius (see get_blast_offsets)
static var blast_offsets: Dictionary[int, Array] = {}
#endregion

#region - INNER CLASSES
#one cube's fire from Incendiary Clicks, Incendiary Drones or Fiery Explosions
class Burn:
	var dps: float = 0.0
	var spread_chance: float = 0.0
	var time_left: float = 0.0
	var tick_timer: float = 0.0
#endregion

#region - EXPORTS
@export var camera: Camera3D
@export var damage_numbers: DamageNumbers
@export var base_cube_hp: float = 10.0
@export var base_cube_credits: float = 10.0
@export var hp_growth_per_depth: float = 3.0
@export var credit_growth_per_depth: float = 2.5
@export var explosion_delay: float = 0.12
##how many Explosive Cube blasts can show their flash at once; a long chain past this still breaks every cube
@export var max_blast_effects: int = 12
##how far the camera pulls back on the black hole core when drones are out, so their ring fits on screen
@export var core_camera_distance: float = 5.5
#endregion

#region - ONREADY
@onready var locked_preview: MultiMeshInstance3D = $LockedPreview
@onready var preview_blocker: CollisionShape3D = $PreviewBlocker/CollisionShape3D
#endregion

#region - VARS
var grid_size: int = 1
var grid_half: int = 0
var active_layer: int = 0
#Deep Breach: the innermost layer spawned so far (the outermost, active_layer, without it). Layers between the two
#are open too
var inner_layer: int = 0
var grid_generation: int = 0
#seconds of Tithe not paid out yet
var tithe_timer: float = 0.0
var shells: Array[Array] = []
var cells: Dictionary[Vector3i, Cube] = {}
var total_hp: float = 0.0
var total_max_hp: float = 0.0
var layer_hp: Array[float] = []
var layer_max_hp: Array[float] = []
var player_target: Cube
var camera_tween: Tween
var hp_dirty: bool = false
var burns: Dictionary[Cube, Burn] = {}
var active_blasts: int = 0
#what damage pays next to its usual credits: raised while a blast lands (BLAST_CREDITS_MULT)
var payout_mult: float = 1.0
#Merchant Drones: the beam time each cube has had on its current ladder step (or toward its next polish click,
#with Lapidary). Every beam on it adds its own, so tethers and Merchants stack
var transmute_progress: Dictionary[Cube, float] = {}
#how many cubes in the current layer are on each step Merchant Drones can take up (0 plain ... 8 Ruby, and 9 for
#Diamonds that aren't polished yet, which they polish with Lapidary), so they know the lowest one left without
#looking at every cube
var work_counts: PackedInt32Array = []
#each layer's mix of cube types as it was made (Motherlode and Merchant Drones update it), for Tithe's average:
#how many of each type, and how many plain cubes
var layer_types: Array[Dictionary] = []
var layer_plain: PackedInt32Array = []
#the cubes drones and Merchants can reach: every cube of the outermost layer, and (Deep Breach) cubes of the open
#layers under it once a cube over one of their faces is gone
var exposed_cubes: Array = []
#the process frame each layer opened on: blasts, splash and fire reach every open layer, but never one that the
#same hit opened (see is_open_since)
var opened_frames: PackedInt64Array = []
#hides the cubes the camera can't see (see FaceCulling)
var culling: FaceCulling = FaceCulling.new(self)
#fires are worked through a few times a second instead of every frame (BURN_STEP), so lots of them stay cheap
var burn_clock: float = 0.0
#endregion

func _ready() -> void:
	add_to_group(GROUP)
	GameState.run_started.connect(start_run)
	start_run()

func _process(delta: float) -> void:
	culling.update_view()
	burn_clock += delta
	if burn_clock >= BURN_STEP:
		tick_burns(burn_clock)
		burn_clock = 0.0
	#Tithe: pays out a few times a second, a share of a cube in the current layer for each second
	tithe_timer += delta
	if tithe_timer >= GameState.TITHE_TICK:
		var tithe := get_tithe_per_second()
		if tithe > 0.0:
			GameState.add_credits(tithe * tithe_timer)
		tithe_timer = 0.0
	if hp_dirty:
		hp_dirty = false
		hp_changed.emit()

#region - RUN CONTROL
func start_run() -> void:
	if GameState.run_waiting:
		return
	#the cubes the save had in play: put back when resuming that run, dropped otherwise
	var saved := SaveManager.take_saved_cubes()
	if GameState.resume_pending:
		GameState.resume_pending = false
		grid_size = GameState.current_grid_size
		build_grid(grid_size, GameState.current_layer)
		restore_cubes(saved)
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
	#every open layer's cubes (Deep Breach can have more than one open)
	for shell in shells:
		for cube: Cube in shell:
			cube.is_broken = true
			cube.queue_free()
	grid_generation += 1
	cells.clear()
	shells.clear()
	exposed_cubes.clear()
	culling.clear()
	burns.clear()
	transmute_progress.clear()
	clear_work_counts()
	active_layer = -1
	inner_layer = 0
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
	burns.clear()
	transmute_progress.clear()
	clear_work_counts()
	grid_generation += 1
	@warning_ignore("integer_division")
	grid_half = size / 2
	active_layer = grid_half if start_layer < 0 else mini(start_layer, grid_half)
	inner_layer = active_layer + 1
	exposed_cubes.clear()
	shells.clear()
	layer_types.clear()
	layer_plain.clear()
	layer_plain.resize(grid_half + 1)
	for i in range(grid_half + 1):
		shells.append([])
		layer_types.append({})
	layer_hp.resize(grid_half + 1)
	layer_max_hp.resize(grid_half + 1)
	opened_frames.resize(grid_half + 1)
	culling.reset()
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
	open_inner_layers()
	zoom_camera_to(active_layer * 2 + 1)
	hp_dirty = true
	GameState.set_grid_progress(size, active_layer)

func spawn_layer(layer: int) -> void:
	var depth := grid_half - layer
	inner_layer = mini(inner_layer, layer)
	opened_frames[layer] = Engine.get_process_frames()
	for pos in get_layer_positions(layer):
		spawn_cube(pos, layer, depth)
	#the outermost layer is all in reach; an inner one (Deep Breach) only where the layer over it has a gap
	for cube: Cube in shells[layer]:
		if layer == active_layer or has_open_face(cube):
			expose(cube)
		culling.refresh_faces(cube)
	#the Stats panel's damage rates start over with each layer
	LiveStats.clear_damage()

func get_open_layers() -> int:
	#Deep Breach: how many layers are open at once
	return maxi(1, int(GameState.get_radiation_perk_value(GameState.DEEP_BREACH_PERK)))

func open_inner_layers() -> void:
	#Deep Breach: spawns the layers under the outermost that should be open, then shows the next one in as locked.
	#The core waits until it's the outermost, so it's still the last cube of the run
	var lowest := active_layer if active_layer <= 1 else maxi(active_layer - get_open_layers() + 1, 1)
	while inner_layer > lowest:
		spawn_layer(inner_layer - 1)
	show_locked_preview(inner_layer - 1)

func has_open_face(cube: Cube) -> bool:
	#a cube with no cube over one of its outer faces (in the layer outside it)
	for axis in 3:
		if absi(cube.grid_pos[axis]) == cube.layer and cube.layer > 0:
			var over := cube.grid_pos
			over[axis] += signi(cube.grid_pos[axis])
			if not cells.has(over):
				return true
	return false

func expose(cube: Cube) -> void:
	#puts the cube in reach of drones and Merchants
	if cube.is_exposed or cube.is_broken:
		return
	cube.is_exposed = true
	exposed_cubes.append(cube)
	count_work(cube, 1)

func expose_under(cube: Cube) -> void:
	#a cube is gone: the cubes it was over, in the open layer under it, are in reach now
	for axis in 3:
		if absi(cube.grid_pos[axis]) == cube.layer and cube.layer > 0:
			var under_pos := cube.grid_pos
			under_pos[axis] -= signi(cube.grid_pos[axis])
			var under: Cube = cells.get(under_pos)
			if under and under.layer == cube.layer - 1:
				expose(under)

func remove_cube(cube: Cube) -> void:
	#takes a cube away without paying for it or setting off anything (offline wear, and cubes a save had broken)
	shells[cube.layer].erase(cube)
	cells.erase(cube.grid_pos)
	burns.erase(cube)
	transmute_progress.erase(cube)
	count_work(cube, -1)
	exposed_cubes.erase(cube)
	total_hp -= cube.cur_hp
	layer_hp[cube.layer] -= cube.cur_hp
	cube.is_broken = true
	cube.queue_free()
	expose_under(cube)
	culling.reveal_around(cube.grid_pos)
	hp_dirty = true

func spawn_cube(grid_pos: Vector3i, cube_layer: int, depth: int) -> void:
	var cube := CUBE_SCENE.instantiate() as Cube
	cube.position = Vector3(grid_pos) * CUBE_SPACING
	cube.layer = cube_layer
	cube.grid_pos = grid_pos
	cube.max_hp = get_cube_hp(depth)
	cube.credit_reward = get_cube_credits(depth)
	cube.damaged.connect(_on_cube_damaged.bind(cube))
	cube.broken.connect(_on_cube_broken.bind(cube))
	#an inner layer (Deep Breach) opens under the outer one, where nobody sees it: it starts hidden and doesn't
	#grow in (FaceCulling shows the ones that can be seen)
	cube.visible = cube_layer == active_layer
	cube.pop_in = cube.visible
	add_child(cube)
	cells[grid_pos] = cube
	if cube_layer == 0:
		#Golden Core: the core counts as its rank's type for HP and credits, but still looks like a black hole
		var core_type := GameState.get_core_type()
		if core_type:
			apply_cube_type(cube, core_type)
	else:
		roll_cube_type(cube)
	count_type(cube.layer, cube.cube_type, 1)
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
	if visible_size <= 1 and Drones.get_total() > 0:
		target_z = maxf(target_z, core_camera_distance)
	camera_tween = create_tween()
	camera_tween.tween_property(camera, "position:z", target_z, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
#endregion

#region - GRID MATH
func get_cube_hp(depth: int) -> float:
	return base_cube_hp * pow(hp_growth_per_depth, depth)

func get_cube_credits(depth: int) -> float:
	return base_cube_credits * pow(credit_growth_per_depth, depth)

func get_layer_cube_credits() -> float:
	#what a plain cube in the current layer pays (before credit bonuses); 0 between runs, when no layer is up
	if active_layer < 0:
		return 0.0
	return get_cube_credits(grid_half - active_layer)

func count_type(layer: int, cube_type: CubeTypeData, change: int) -> void:
	if cube_type == null:
		layer_plain[layer] += change
	else:
		layer_types[layer][cube_type] = layer_types[layer].get(cube_type, 0) + change

func get_layer_average_value() -> float:
	#what the average cube in the current layer is worth (before credit bonuses), counting every cube it was
	#made with, broken or not, at its type's credits and payouts. A core-only layer is just the core
	if active_layer < 0 or layer_types.is_empty():
		return 0.0
	var plain := get_layer_cube_credits()
	var total := plain * layer_plain[active_layer]
	var types: Dictionary = layer_types[active_layer]
	for cube_type: CubeTypeData in types:
		total += plain * get_type_value_mult(cube_type) * types[cube_type]
	return total / get_layer_count(active_layer)

func get_type_value_mult(cube_type: CubeTypeData) -> float:
	#a cube of this type's worth next to a plain one: its credits, and Metal or Gem Payout
	return cube_type.credit_mult * GameState.get_rare_payout_mult(cube_type)

func get_tithe_per_second() -> float:
	#what Tithe pays each second (before credit bonuses): nothing between runs, when no layer is up
	if GameState.tithe_rate <= 0.0:
		return 0.0
	return get_layer_average_value() * GameState.tithe_rate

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
	var rare := choose_rare_type()
	#Transmutation: metal cubes can turn out as one of your unlocked gems instead
	var gems := GameState.get_unlocked_gems()
	if GameState.is_metal(rare) and not gems.is_empty() and GameState.has_skill(GameState.TRANSMUTATION_SKILL) \
			and randf() < GameState.TRANSMUTATION_CHANCE:
		return GameState.pick_weighted_type(gems)
	return rare

func choose_rare_type() -> CubeTypeData:
	#one roll for every metal and gem you own: each type takes a slice of 0..1 the size of its chance,
	#and a roll past all the slices means a plain cube. If the slices add up past 1, they're scaled to fit
	var types := GameState.get_rollable_rare_types()
	var total := 0.0
	for cube_type in types:
		total += GameState.get_rare_chance(cube_type)
	var roll := randf() * maxf(total, 1.0)
	for cube_type in types:
		roll -= GameState.get_rare_chance(cube_type)
		if roll < 0.0:
			return cube_type
	return null

func roll_cube_type(cube: Cube) -> void:
	var chosen := choose_cube_type()
	if chosen:
		apply_cube_type(cube, chosen)

func apply_cube_type(cube: Cube, cube_type: CubeTypeData) -> void:
	var old_max := cube.max_hp
	cube.cube_type = cube_type
	cube.max_hp *= GameState.get_type_hp_mult(cube_type)
	cube.cur_hp = cube.max_hp
	cube.credit_reward *= cube_type.credit_mult
	var extra := cube.max_hp - old_max
	total_hp += extra
	total_max_hp += extra
	layer_hp[cube.layer] += extra
	layer_max_hp[cube.layer] += extra

func change_cube_type(cube: Cube, cube_type: CubeTypeData, squash: bool = true) -> void:
	#turns a cube that's already in play into another type (Motherlode), keeping the share of HP it has left. Null
	#makes it plain (a save putting a cube back)
	var depth := grid_half - cube.layer
	var old_max := cube.max_hp
	var old_hp := cube.cur_hp
	count_type(cube.layer, cube.cube_type, -1)
	count_type(cube.layer, cube_type, 1)
	count_work(cube, -1)
	cube.cube_type = cube_type
	count_work(cube, 1)
	cube.max_hp = get_cube_hp(depth) * (GameState.get_type_hp_mult(cube_type) if cube_type else 1.0)
	cube.cur_hp = cube.max_hp * old_hp / old_max
	cube.credit_reward = get_cube_credits(depth) * (cube_type.credit_mult if cube_type else 1.0)
	total_hp += cube.cur_hp - old_hp
	total_max_hp += cube.max_hp - old_max
	layer_hp[cube.layer] += cube.cur_hp - old_hp
	layer_max_hp[cube.layer] += cube.max_hp - old_max
	#set_locked puts the new type's material on
	cube.set_locked(cube.is_locked)
	if squash:
		cube.play_hit_squash()
	hp_dirty = true

func apply_motherlode(layer: int) -> void:
	#Motherlode: the last cube left in a layer turns into an unlocked Gold, Iridium or Gem Cube, unless it already is one
	if layer <= 0 or not GameState.has_skill(GameState.MOTHERLODE_SKILL):
		return
	var shell: Array = shells[layer]
	if shell.size() != 1:
		return
	var last: Cube = shell[0]
	var types := GameState.get_motherlode_types()
	if types.is_empty() or last.cube_type in types:
		return
	change_cube_type(last, GameState.pick_weighted_type(types))

func get_cube_value(cube: Cube) -> float:
	var value := get_base_value(cube)
	if GameState.has_skill(GameState.BOUNTY_SKILL) and is_last_in_layer(cube):
		value *= GameState.bounty_mult
	if GameState.has_skill(GameState.SCORCHED_EARTH_SKILL) and burns.has(cube):
		value *= GameState.SCORCHED_EARTH_MULT
	if cube.is_polished():
		value *= GameState.POLISHED_CREDITS_MULT
	if cube.layer == 0:
		value *= 1.0 + get_core_appraisal()
	return value

func get_base_value(cube: Cube) -> float:
	#its credits with its type's payouts, before Bounty, Scorched Earth and Polishing
	return cube.credit_reward * GameState.get_rare_payout_mult(cube.cube_type)

func is_last_in_layer(cube: Cube) -> bool:
	#Bounty: the last cube left in its layer
	var shell: Array = shells[cube.layer]
	return shell.size() == 1 and shell[0] == cube
#endregion

#region - DAMAGE & BREAKING
func _on_cube_damaged(amount: float, cube: Cube) -> void:
	total_hp -= amount
	layer_hp[cube.layer] -= amount
	hp_dirty = true
	GameState.add_credits(get_cube_value(cube) * amount / cube.max_hp * payout_mult)

func _on_cube_broken(_credit_reward: float, cube: Cube) -> void:
	shells[cube.layer].erase(cube)
	cells.erase(cube.grid_pos)
	burns.erase(cube)
	transmute_progress.erase(cube)
	count_work(cube, -1)
	exposed_cubes.erase(cube)
	expose_under(cube)
	culling.reveal_around(cube.grid_pos)
	if cube_explodes(cube):
		explode_after_delay(cube.grid_pos, cube.position, grid_generation, Engine.get_process_frames(),
				GameState.explosion_radius, cube.max_hp)
	apply_motherlode(cube.layer)

	if not shells[active_layer].is_empty():
		return
	#the outermost layer is cleared: the next one in takes its place. With Deep Breach it may be open already, or
	#even cleared through the gaps, and then the one after it is next
	while active_layer >= 0 and shells[active_layer].is_empty():
		layer_hp[active_layer] = 0.0
		active_layer -= 1
		if active_layer >= 0 and active_layer < inner_layer:
			spawn_layer(active_layer)
	if active_layer < 0:
		total_hp = 0.0
		hp_dirty = true
		if grid_size >= GameState.get_max_grid_size():
			GameState.complete_run()
		else:
			grid_size += 2
			build_grid(grid_size)
	else:
		#the whole new outermost layer is in reach (its gaps were already open; this catches any left)
		for outer: Cube in shells[active_layer]:
			expose(outer)
		open_inner_layers()
		zoom_camera_to(active_layer * 2 + 1)
		hp_dirty = true
		GameState.set_grid_progress(grid_size, active_layer)

func get_exposed_core() -> Cube:
	#the run's core once it's all that's left (not the small cores run 1 grows out of): Zealot Drones dive into it
	if active_layer != 0 or grid_size < GameState.get_max_grid_size() or shells[0].is_empty():
		return null
	var core: Cube = shells[0][0]
	return core if not core.is_broken else null

func get_active_layer_hp() -> float:
	return layer_hp[active_layer] if active_layer >= 0 else 0.0

func get_active_layer_max_hp() -> float:
	return layer_max_hp[active_layer] if active_layer >= 0 else 0.0

func wear_active_layer(fraction: float) -> void:
	#offline time: takes this share of the current layer away without paying for it (OfflineSim already has),
	#breaking cubes at random and leaving at least one. A lone cube (the core) loses that share of its HP instead
	var shell: Array = shells[active_layer] if active_layer >= 0 and not shells.is_empty() else []
	if shell.is_empty() or fraction <= 0.0:
		return
	if shell.size() == 1:
		var cube: Cube = shell[0]
		var lost := cube.cur_hp * minf(fraction, 0.9)
		cube.cur_hp -= lost
		total_hp -= lost
		layer_hp[active_layer] -= lost
	else:
		var picks := shell.duplicate()
		picks.shuffle()
		for cube: Cube in picks.slice(0, mini(floori(shell.size() * fraction), shell.size() - 1)):
			remove_cube(cube)
		apply_motherlode(active_layer)
	hp_dirty = true
#endregion

#region - DRONE SUPPORT
func get_active_cubes() -> Array:
	#the cubes in reach (see exposed_cubes)
	if active_layer < 0 or shells.is_empty():
		return []
	return exposed_cubes

func get_visible_size() -> int:
	return maxi(active_layer, 0) * 2 + 1

func get_effects_root() -> Node3D:
	#drone shots and blasts go here, in grid space: they turn with the grid and outlive the drone that fired them
	var effects := get_node_or_null(^"Effects") as Node3D
	if effects == null:
		effects = Node3D.new()
		effects.name = &"Effects"
		add_child(effects)
	return effects
#endregion

#region - EXPLOSIONS & SPLASH
func cube_explodes(cube: Cube) -> bool:
	#only Explosive Cubes explode
	return cube.cube_type != null and cube.cube_type.explodes

static func get_blast_reach(radius: int) -> int:
	#a cube is inside a blast of this radius when its squared distance (in grid steps) from the center is at most
	#this, which rounds the blast off like a spell's radius: radius 1 is the 3x3 square, bigger ones lose their corners
	return radius * (radius + 1)

static func get_blast_offsets(radius: int) -> Array[Vector3i]:
	#every grid step from a blast's center out to its radius, worked out once per radius
	if blast_offsets.has(radius):
		return blast_offsets[radius]
	var offsets: Array[Vector3i] = []
	var reach := get_blast_reach(radius)
	for x in range(-radius, radius + 1):
		for y in range(-radius, radius + 1):
			for z in range(-radius, radius + 1):
				var step := Vector3i(x, y, z)
				if step != Vector3i.ZERO and step.length_squared() <= reach:
					offsets.append(step)
	blast_offsets[radius] = offsets
	return offsets

static func get_blast_band(step: Vector3i) -> int:
	#0 for the cubes right around a blast's center (the 3x3), 1 for the band past those, and on out
	var band := 0
	while step.length_squared() > get_blast_reach(band + 1):
		band += 1
	return band

static func get_band_shares(radius: int) -> Array[float]:
	#BLAST_BAND_SHARES for this radius; past the last one listed, each band out is half the one before
	var shares: Array[float] = []
	shares.assign(BLAST_BAND_SHARES[clampi(radius, 0, BLAST_BAND_SHARES.size() - 1)])
	while shares.size() < radius:
		shares.append(shares[-1] * 0.5)
	return shares

func explode_after_delay(center: Vector3i, at: Vector3, generation: int, broke_frame: int, radius: int,
		blast_hp: float) -> void:
	await get_tree().create_timer(explosion_delay).timeout
	if generation != grid_generation:
		return
	play_blast(at, radius)
	#each band out from the Explosive Cube takes its share of the Explosive Cube's max HP (blast_hp), and every
	#Explosive Cube in the blast breaks and carries the chain on. Blast damage pays more (BLAST_CREDITS_MULT), and
	#Fiery Explosions sets the cubes it doesn't break on fire. It reaches every layer that was open when the
	#Explosive Cube broke (Deep Breach can have more than one), not ones that opened since
	var shares := get_band_shares(radius)
	var fiery := GameState.has_skill(GameState.FIERY_EXPLOSIONS_SKILL)
	var fire_damage := GameState.click_damage * GameState.explosion_damage_mult
	for step: Vector3i in get_blast_offsets(radius):
		var cube: Cube = cells.get(center + step)
		if cube == null or not is_open_since(cube, broke_frame):
			continue
		var hit: float = cube.cur_hp if cube_explodes(cube) else blast_hp * shares[get_blast_band(step)]
		payout_mult = BLAST_CREDITS_MULT
		var landed := cube.take_damage(hit, LiveStats.DamageSource.EXPLOSION)
		payout_mult = 1.0
		if not landed:
			continue
		if damage_numbers:
			damage_numbers.spawn(hit, cube.global_position, false)
		if fiery and not cube.is_broken:
			burn_from_hit(cube, fire_damage, 1.0)

func play_blast(at: Vector3, radius: int) -> void:
	#an Explosive Cube's flash and shock ring, sized to its radius. A long chain only shows so many at once
	if active_blasts >= max_blast_effects:
		return
	var blast := BLAST_SCENE.instantiate() as Blast
	get_effects_root().add_child(blast)
	blast.position = at
	blast.play(radius + 0.5)
	active_blasts += 1
	blast.tree_exited.connect(func() -> void: active_blasts -= 1)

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

func apply_splash(center: Vector3i, amount: float, burn_mult: float = 0.0, midas_chance: float = 0.0) -> void:
	#hits every cube touching the center in the open layers; with a burn_mult (Incendiary Clicks or Drones) they
	#catch fire too, and with a midas_chance (Midas' Reach, clicks only) each Metal Cube may go up a metal first.
	#A hit that breaks the last cube of a layer has already opened the next one, so a layer that opened this frame
	#is left out
	var now := Engine.get_process_frames()
	for cube in get_cubes_in_radius(center, 1):
		if not is_open_since(cube, now):
			continue
		if midas_chance > 0.0 and randf() < midas_chance:
			try_midas(cube)
		if cube.take_damage(amount, LiveStats.DamageSource.SPLASH):
			burn_from_hit(cube, amount, burn_mult)

func is_open_since(cube: Cube, frame: int) -> bool:
	#the cube's layer opened before this frame, so an area hit from then can reach it
	return opened_frames[cube.layer] < frame

func get_splash_midas_chance() -> float:
	#Midas' Reach: the chance each Metal Cube a click's splash hits goes up a metal
	return GameState.get_midas_chance() if GameState.has_skill(MIDAS_REACH_SKILL) else 0.0

func try_midas(cube: Cube) -> bool:
	#Midas Touch: a Metal Cube turns into the next metal up, keeping its share of HP. Iridium is the top, and the
	#core is left to Golden Core. True if it went up
	var step := GameState.METAL_TIERS.find(cube.cube_type) + 1
	if step <= 0 or step >= GameState.METAL_TIERS.size() or cube.is_black_hole or cube.is_locked or cube.is_broken:
		return false
	change_cube_type(cube, GameState.METAL_TIERS[step])
	midas_raised.emit(cube)
	return true
#endregion

#region - MERCHANTS
func add_transmute_time(cube: Cube, seconds: float) -> void:
	#one Merchant beam's time on a cube: once the beams on it have built up its step's time, it turns into the
	#next type up the ladder (keeping its share of HP) and starts on the step after. With Lapidary, a Gem Cube
	#that isn't polished yet gets polished first, a click at a time
	if cube.can_polish() and GameState.has_skill(Drones.LAPIDARY_SKILL):
		var polishing: float = transmute_progress.get(cube, 0.0) + seconds
		if polishing >= Drones.get_merchant_polish_time():
			polishing = 0.0
			if polish_cube(cube):
				gem_polished.emit(cube)
		transmute_progress[cube] = polishing
		return
	var step := GameState.CUBE_LADDER.find(cube.cube_type) + 1
	if step >= GameState.CUBE_LADDER.size():
		return
	var progress: float = transmute_progress.get(cube, 0.0) + seconds
	if progress >= Drones.get_merchant_step_time(step):
		progress = 0.0
		change_cube_type(cube, GameState.CUBE_LADDER[step])
	transmute_progress[cube] = progress

func get_transmute_progress(cube: Cube) -> float:
	return transmute_progress.get(cube, 0.0)

func get_work_fraction(cube: Cube) -> float:
	#how far the Merchants' beams on a cube are through its current step (or polish click, with Lapidary), 0 to 1,
	#or -1 when there's nothing to work on it
	if cube.can_polish() and GameState.has_skill(Drones.LAPIDARY_SKILL):
		return clampf(get_transmute_progress(cube) / Drones.get_merchant_polish_time(), 0.0, 1.0)
	var step := GameState.CUBE_LADDER.find(cube.cube_type) + 1
	if step >= GameState.CUBE_LADDER.size():
		return -1.0
	return clampf(get_transmute_progress(cube) / Drones.get_merchant_step_time(step), 0.0, 1.0)

func get_work_step(cube: Cube) -> int:
	#the ladder step a Merchant can take this cube up from (0 plain ... 8 Ruby), 9 for a Diamond that isn't
	#polished yet (Lapidary), or -1: the core, polished Diamonds and cubes off the ladder (Explosive)
	if cube.layer == 0:
		return -1
	if cube.cube_type == null:
		return 0
	var step := GameState.CUBE_LADDER.find(cube.cube_type) + 1
	if step == GameState.CUBE_LADDER.size():
		return step if cube.polish_clicks < cube.cube_type.polish_clicks else -1
	return step if step > 0 else -1

func get_work_step_count() -> int:
	#how many steps Merchants work: the Diamond polishing step only with Lapidary
	return work_counts.size() if GameState.has_skill(Drones.LAPIDARY_SKILL) else work_counts.size() - 1

func polish_cube(cube: Cube) -> bool:
	#one polish click (from a click with Polishing, or a Merchant with Lapidary), keeping the Merchants' counts
	#right: a Diamond leaves their work once it's polished. True if this finished polishing it
	count_work(cube, -1)
	cube.polish()
	count_work(cube, 1)
	return cube.is_polished()

func count_work(cube: Cube, change: int) -> void:
	#only cubes in reach count: Merchants can't get at the rest yet
	if not cube.is_exposed:
		return
	var step := get_work_step(cube)
	if step >= 0:
		work_counts[step] += change

func clear_work_counts() -> void:
	#a step for each cube type below Diamond and one for plain cubes, then the Diamond polishing step
	work_counts.resize(GameState.CUBE_LADDER.size() + 1)
	work_counts.fill(0)

func get_lowest_work_step() -> int:
	#the lowest step any cube in the layer is on that Merchants can take up, or -1 if there's none
	for step in get_work_step_count():
		if work_counts[step] > 0:
			return step
	return -1

func get_core_appraisal() -> float:
	#Merchant Drones holding the core appraise it: each of their beams on it adds a share to the credits it pays
	var drones := get_node_or_null(^"Drones")
	if drones == null:
		return 0.0
	var beams := 0
	for child in drones.get_children():
		var drone := child as Drone
		if drone and drone.is_appraising():
			beams += drone.beam_targets.size()
	return beams * Drones.MERCHANT_APPRAISAL
#endregion

#region - BURNING
func burn_from_hit(cube: Cube, damage: float, burn_mult: float) -> void:
	#a hit that sets its cube on fire: the fire's strength and spread follow the burn upgrades,
	#scaled by burn_mult (1 for clicks and explosions, less for drones, 0 for no fire)
	if burn_mult > 0.0:
		ignite(cube, damage * GameState.burn_dps_fraction * burn_mult, GameState.burn_spread_chance * burn_mult)

func ignite(cube: Cube, dps: float, spread_chance: float) -> void:
	#sets a cube on fire, or refreshes its fire; a stronger fire replaces a weaker one
	if not is_instance_valid(cube) or cube.is_broken or cube.is_locked or dps <= 0.0:
		return
	var burn: Burn = burns.get(cube)
	if burn == null:
		burn = Burn.new()
		burn.tick_timer = GameState.BURN_TICK
		burns[cube] = burn
		cube.set_burning(true)
	burn.dps = maxf(burn.dps, dps)
	burn.spread_chance = maxf(burn.spread_chance, spread_chance)
	burn.time_left = GameState.burn_duration

func is_burning(cube: Cube) -> bool:
	return burns.has(cube)

func tick_burns(delta: float) -> void:
	#burning can break cubes and start new layers, so work on a copy of the list
	for key: Variant in burns.keys():
		if not is_instance_valid(key):
			burns.erase(key)
			continue
		var cube: Cube = key
		var burn: Burn = burns.get(cube)
		if burn == null:
			continue
		if cube.is_broken:
			burns.erase(cube)
			continue
		burn.time_left -= delta
		burn.tick_timer -= delta
		if burn.tick_timer <= 0.0:
			burn.tick_timer += GameState.BURN_TICK
			burn_tick(cube, burn)
		if burn.time_left <= 0.0 and burns.has(cube):
			burns.erase(cube)
			if is_instance_valid(cube) and not cube.is_broken:
				cube.set_burning(false)

func burn_tick(cube: Cube, burn: Burn) -> void:
	var amount := burn.dps * GameState.BURN_TICK
	#fire hurts Explosive Cubes more (only the plain Explosive type, not metal or gem cubes that burst)
	if cube.cube_type == GameState.EXPLOSIVE_TYPE:
		amount *= GameState.BURN_EXPLOSIVE_MULT
	if randf() < burn.spread_chance:
		spread_burn(cube, burn)
	#Flames of Midas: before the fire hits, a burning Metal Cube may go up a metal
	if GameState.has_skill(FLAMES_OF_MIDAS_SKILL) and randf() < GameState.get_midas_chance() * BURN_MIDAS_SHARE:
		try_midas(cube)
	if cube.take_damage(amount, LiveStats.DamageSource.BURN) and damage_numbers:
		damage_numbers.spawn_burn_number(amount, cube.global_position)

func spread_burn(cube: Cube, burn: Burn) -> void:
	#fire jumps to a random touching cube in any open layer (not one that opened this frame), preferring one that
	#isn't burning yet
	var fresh: Array[Cube] = []
	var burning: Array[Cube] = []
	var now := Engine.get_process_frames()
	for other in get_cubes_in_radius(cube.grid_pos, 1):
		if other.is_broken or other.is_locked or not is_open_since(other, now):
			continue
		if burns.has(other):
			burning.append(other)
		else:
			fresh.append(other)
	var choices := fresh if not fresh.is_empty() else burning
	if not choices.is_empty():
		ignite(choices.pick_random(), burn.dps, burn.spread_chance)
#endregion

#region - SAVING
func get_save_state() -> Dictionary:
	#every open layer's cubes as they are now, for the save file: per layer, one entry for each place in it (in
	#get_layer_positions order), "x" where the cube is gone, else its type, HP share, polish clicks and Merchant
	#progress, left off when plain, whole, 0 and 0. Types are listed once and entries give their place in that list
	if active_layer < 0 or shells.is_empty():
		return {}
	var types: Array[String] = []
	var layers: Dictionary = {}
	for layer in range(inner_layer, active_layer + 1):
		var entries := PackedStringArray()
		for pos in get_layer_positions(layer):
			var cube: Cube = cells.get(pos)
			entries.append(encode_cube(cube, types) if cube and not cube.is_broken else "x")
		layers[str(layer)] = ";".join(entries)
	return {"size": grid_size, "layer": active_layer, "types": types, "layers": layers}

func encode_cube(cube: Cube, types: Array[String]) -> String:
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
	var progress := get_transmute_progress(cube)
	fields.append(String.num(progress, 2) if progress > 0.0 else "")
	while not fields.is_empty() and fields[fields.size() - 1] == "":
		fields.remove_at(fields.size() - 1)
	return ",".join(fields)

func restore_cubes(state: Dictionary) -> void:
	#puts the cubes back as the save had them, for the grid and layer it was saved on: their types, HP, polish and
	#Merchant progress, and the broken ones gone
	if state.is_empty() or int(state.get("size", -1)) != grid_size or int(state.get("layer", -2)) != active_layer:
		return
	var types: Array = state.get("types", [])
	var layers: Dictionary = state.get("layers", {})
	for key: Variant in layers:
		var layer := int(key)
		if layer < inner_layer or layer > active_layer:
			continue
		var positions := get_layer_positions(layer)
		var entries := String(layers[key]).split(";")
		if entries.size() != positions.size():
			continue
		for i in positions.size():
			var cube: Cube = cells.get(positions[i])
			if cube == null:
				continue
			if entries[i] == "x":
				remove_cube(cube)
			else:
				restore_cube(cube, entries[i].split(","), types)
	hp_dirty = true

func restore_cube(cube: Cube, fields: PackedStringArray, types: Array) -> void:
	#the core's type comes from Golden Core, so only its HP goes back
	if cube.layer > 0:
		var cube_type: CubeTypeData = null
		if fields[0] != "" and int(fields[0]) < types.size():
			cube_type = find_cube_type(StringName(String(types[int(fields[0])])))
		if cube_type != cube.cube_type:
			change_cube_type(cube, cube_type, false)
	var share := float(fields[1]) if fields.size() > 1 and fields[1] != "" else 1.0
	var hp := cube.max_hp * clampf(share, 0.0001, 1.0)
	total_hp += hp - cube.cur_hp
	layer_hp[cube.layer] += hp - cube.cur_hp
	cube.cur_hp = hp
	var polish := int(fields[2]) if fields.size() > 2 and fields[2] != "" else 0
	if polish != cube.polish_clicks:
		count_work(cube, -1)
		cube.polish_clicks = polish
		count_work(cube, 1)
		cube.update_polish_look()
	if fields.size() > 3 and fields[3] != "":
		transmute_progress[cube] = float(fields[3])

static func find_cube_type(id: StringName) -> CubeTypeData:
	#a cube type by its id: Explosive, or one on the metal and gem ladder
	if id == GameState.EXPLOSIVE_TYPE.id:
		return GameState.EXPLOSIVE_TYPE
	for cube_type in GameState.CUBE_LADDER:
		if cube_type.id == id:
			return cube_type
	return null
#endregion
