extends Node3D
class_name CubeGrid
#the handler for building the grids of cubes needed for the recursion element of the game

#region - SIGNALS
signal hp_changed
#Midas Touch turned a Metal Cube into the next metal up (from a click, its splash or a burn)
signal midas_raised(cube: Cube)
#a Merchant Drone finished polishing a Gem Cube (Lapidary). GridWork emits it, which Godot doesn't count as a use here
@warning_ignore("unused_signal")
signal gem_polished(cube: Cube)
##a Cosmic Perk did something to this cube worth a word over it (Jackpot!, Meteor!)
signal cube_word(cube: Cube, text: String, color: Color)
#endregion

#region - CONSTS
const CUBE_SCENE: PackedScene = preload("res://scenes/cube.tscn")
const CUBE_SPACING: float = 1.0
const MIDAS_REACH_SKILL: SkillNodeData = preload("res://resources/skills/midas_reach.tres")
#the group the grid is in, so the save can find it
const GROUP: StringName = &"cube_grid"
#Overflow (a Cosmic Perk): the most cubes one hit's leftover damage moves on through
const OVERFLOW_HOPS: int = 10
#Clutch: the share of the core's HP left when it starts taking more
const CLUTCH_SHARE: float = 0.1
#Jackpot: how likely a broken cube is to pay it
const JACKPOT_CHANCE: float = 0.01
#Meteor Shower: each meteor hits for this share of the Iridium Cube's max HP
const METEOR_SHARE: float = 0.1
#random cubes tried when a meteor picks where to land
const METEOR_TRIES: int = 20
const JACKPOT_COLOR := Color(1.0, 0.85, 0.2)
const METEOR_COLOR := Color(0.75, 0.8, 1.0)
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
#what damage pays next to its usual credits: raised while a blast lands (GridBlasts.CREDITS_MULT)
var payout_mult: float = 1.0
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
#the parts of the grid's work kept in their own classes: hiding the cubes the camera can't see, fires, Explosive
#Cubes' blasts, and the Merchant Drones' progress
var culling: FaceCulling = FaceCulling.new(self)
var fires: GridFires = GridFires.new(self)
var blasts: GridBlasts = GridBlasts.new(self)
var work: GridWork = GridWork.new(self)
#the Cosmic Perks that work over time or when cubes break (see GridPerks)
var perks: GridPerks = GridPerks.new(self)
#credits earned by hits this frame, paid in one go (working out every credit bonus for each hit of a big chain of
#blasts adds up). Paid at the start of the next frame, and before a run ends or the grid is cleared
var pending_credits: float = 0.0
#Focus Fire (a Cosmic Perk): the cube you clicked last, which damage drones turn on (it may have been freed since)
var focus_target: Variant = null
#Crumble (a Cosmic Perk): layers whose last cubes are already set to break this frame
var crumbling: Dictionary[int, bool] = {}
#endregion

func _ready() -> void:
	add_to_group(GROUP)
	GameState.run_started.connect(start_run)
	start_run()

func _process(delta: float) -> void:
	pay_pending_credits()
	culling.update_view()
	blasts.tick(delta)
	fires.tick(delta)
	perks.tick(delta)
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
		GridSave.restore(self, saved)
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
	pay_pending_credits()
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
	blasts.clear()
	fires.clear()
	work.clear()
	active_layer = -1
	inner_layer = 0
	total_hp = 0.0
	total_max_hp = 0.0
	layer_hp.clear()
	layer_max_hp.clear()
	player_target = null
	focus_target = null
	show_locked_preview(-1)
	hp_dirty = true
#endregion

#region - BUILDING
func build_grid(size: int, start_layer: int = -1) -> void:
	cells.clear()
	fires.clear()
	work.clear()
	perks.clear()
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
	blasts.clear()
	total_hp = 0.0
	total_max_hp = 0.0
	player_target = null
	focus_target = null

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
	cube.exposed_slot = exposed_cubes.size()
	exposed_cubes.append(cube)
	work.count_cube(cube, 1)

func take_from_shell(cube: Cube) -> void:
	#the layer's last cube moves into its place, so taking one out of thousands doesn't shift all the rest over
	var shell: Array = shells[cube.layer]
	if cube.shell_slot < 0 or cube.shell_slot >= shell.size() or shell[cube.shell_slot] != cube:
		return
	var last: Cube = shell.back()
	shell[cube.shell_slot] = last
	last.shell_slot = cube.shell_slot
	shell.pop_back()
	cube.shell_slot = -1

func take_from_exposed(cube: Cube) -> void:
	#the same for the cubes in reach
	var slot := cube.exposed_slot
	if slot < 0 or slot >= exposed_cubes.size() or exposed_cubes[slot] != cube:
		return
	var last: Cube = exposed_cubes.back()
	exposed_cubes[slot] = last
	last.exposed_slot = slot
	exposed_cubes.pop_back()
	cube.exposed_slot = -1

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
	take_from_shell(cube)
	cells.erase(cube.grid_pos)
	fires.forget(cube)
	work.forget(cube)
	take_from_exposed(cube)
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
	cube.grid = self
	cube.damaged.connect(_on_cube_damaged.bind(cube))
	cube.broken.connect(_on_cube_broken.bind(cube))
	#an inner layer (Deep Breach) opens under the outer one, where nobody sees it: it starts hidden, without a
	#physics body, and doesn't grow in (FaceCulling shows the ones that can be seen)
	cube.visible = cube_layer == active_layer
	cube.process_mode = Node.PROCESS_MODE_INHERIT if cube.visible else Node.PROCESS_MODE_DISABLED
	cube.pop_in = cube.visible
	add_child(cube)
	cells[grid_pos] = cube
	if cube_layer == 0:
		#Golden Core: the core counts as its rank's type for HP and credits, but still looks like a black hole
		var core_type := RareCubes.get_core_type()
		if core_type:
			apply_cube_type(cube, core_type)
	else:
		roll_cube_type(cube)
	count_type(cube.layer, cube.cube_type, 1)
	cube.set_locked(false)
	if cube_layer == 0:
		cube.become_black_hole()
	cube.shell_slot = shells[cube_layer].size()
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
	#Locksmith (a Cosmic Perk) slows the growth with depth, and Fast Track halves it until you're back to the run
	#you last Collapsed on
	return base_cube_hp * CosmicPerks.get_hp_growth(depth, hp_growth_per_depth) * CosmicPerks.get_hp_mult()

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
	return cube_type.credit_mult * RareCubes.get_rare_payout_mult(cube_type)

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
func roll_cube_type(cube: Cube) -> void:
	#Philosopher's Stone and Geode (Cosmic Perks) may change a cube that rolled plain
	var chosen := CubeRolls.choose_cube_type()
	if chosen == null:
		chosen = perks.get_plain_type(cube)
	if chosen:
		apply_cube_type(cube, chosen)

func apply_cube_type(cube: Cube, cube_type: CubeTypeData) -> void:
	var old_max := cube.max_hp
	cube.cube_type = cube_type
	cube.max_hp *= RareCubes.get_type_hp_mult(cube_type)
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
	#a Geode (a Cosmic Perk) that turns into something else has no gem left inside
	if cube.is_geode:
		cube.set_geode(false)
	count_type(cube.layer, cube.cube_type, -1)
	count_type(cube.layer, cube_type, 1)
	work.count_cube(cube, -1)
	cube.cube_type = cube_type
	cube.touched_msec = Time.get_ticks_msec()
	work.count_cube(cube, 1)
	cube.max_hp = get_cube_hp(depth) * (RareCubes.get_type_hp_mult(cube_type) if cube_type else 1.0)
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
	if layer <= 0 or not GameState.has_skill(RareCubes.MOTHERLODE_SKILL):
		return
	var shell: Array = shells[layer]
	if shell.size() != 1:
		return
	var last: Cube = shell[0]
	var types := RareCubes.get_motherlode_types()
	if types.is_empty() or last.cube_type in types:
		return
	change_cube_type(last, RareCubes.pick_weighted_type(types))

func get_cube_value(cube: Cube) -> float:
	var value := get_base_value(cube)
	if GameState.has_skill(RareCubes.BOUNTY_SKILL) and is_last_in_layer(cube):
		value *= GameState.bounty_mult
	if GameState.has_skill(GameState.SCORCHED_EARTH_SKILL) and fires.is_burning(cube):
		value *= GameState.SCORCHED_EARTH_MULT
	if cube.is_polished():
		value *= RareCubes.POLISHED_CREDITS_MULT
	if cube.layer == 0:
		value *= 1.0 + work.get_core_appraisal()
	return value

func get_base_value(cube: Cube) -> float:
	#its credits with its type's payouts, before Bounty, Scorched Earth and Polishing
	return cube.credit_reward * RareCubes.get_rare_payout_mult(cube.cube_type)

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
	pending_credits += get_cube_value(cube) * amount / cube.max_hp * payout_mult

func pay_pending_credits() -> void:
	if pending_credits > 0.0:
		GameState.add_credits(pending_credits)
		pending_credits = 0.0

func _on_cube_broken(_credit_reward: float, cube: Cube) -> void:
	#Jackpot reads the cube's value, so it goes before the cube leaves its layer (Bounty looks at what's left)
	roll_jackpot(cube)
	perks.on_broken(cube)
	take_from_shell(cube)
	cells.erase(cube.grid_pos)
	fires.forget(cube)
	work.forget(cube)
	take_from_exposed(cube)
	expose_under(cube)
	culling.reveal_around(cube.grid_pos)
	Achievements.note_broken(cube.cube_type)
	if GridBlasts.explodes(cube) or is_volatile(cube):
		blasts.add(cube)
	apply_motherlode(cube.layer)
	check_crumble(cube.layer)
	drop_meteor_shower(cube)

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
		Achievements.note_max(Achievements.GRID_CLEARED, grid_size)
		if grid_size >= GameState.get_max_grid_size():
			pay_pending_credits()
			GameState.complete_run()
		else:
			grid_size += 2
			build_grid(grid_size)
	else:
		#the whole new outermost layer is in reach (its gaps were already open; this catches any left)
		for outer: Cube in shells[active_layer]:
			expose(outer)
		open_inner_layers()
		perks.shock_layer(active_layer)
		zoom_camera_to(active_layer * 2 + 1)
		hp_dirty = true
		GameState.set_grid_progress(grid_size, active_layer)

func get_exposed_core() -> Cube:
	#the run's core once it's all that's left (not the small cores run 1 grows out of)
	if grid_size < GameState.get_max_grid_size():
		return null
	return get_lone_core()

func get_lone_core() -> Cube:
	#the core once it's all that's left, the small cores run 1 grows out of too: Zealot Drones dive into it (and come
	#back when the grid grows around it)
	if active_layer != 0 or shells.is_empty() or shells[0].is_empty():
		return null
	var core: Cube = shells[0][0]
	return core if not core.is_broken else null

func get_open_layer_list() -> Array[int]:
	#the layers open right now, outermost first: just the outermost, or with Deep Breach the ones under it too
	var open: Array[int] = []
	if active_layer < 0 or shells.is_empty():
		return open
	for layer in range(active_layer, inner_layer - 1, -1):
		open.append(layer)
	return open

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

#region - SPLASH
func touches_type(center: Vector3i, cube_type: CubeTypeData) -> bool:
	#a cube of this type touches the center (sides, edges or corners)
	for cube in get_cubes_in_radius(center, 1):
		if cube.cube_type == cube_type and not cube.is_broken:
			return true
	return false

func get_weakest_neighbor(center: Vector3i) -> Cube:
	#the touching cube (sides, edges and corners) with the least HP that can take a hit, or null
	var weakest: Cube = null
	for cube in get_cubes_in_radius(center, 1):
		if not cube.is_broken and not cube.is_locked and (weakest == null or cube.cur_hp < weakest.cur_hp):
			weakest = cube
	return weakest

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

func apply_splash(center: Vector3i, amount: float, burn_mult: float = 0.0, midas_chance: float = 0.0,
		radius: int = 1, detonates: bool = false) -> void:
	#hits every cube within radius of the center (touching it, normally) in the open layers; with a burn_mult
	#(Incendiary Clicks or Drones) they catch fire too, and with a midas_chance (Midas' Reach, clicks only) each
	#Metal Cube may go up a metal first. detonates (Carpet Bombing) sets off the Explosive Cubes it reaches. A hit
	#that breaks the last cube of a layer has already opened the next one, so a layer that opened this frame is left
	#out
	var now := Engine.get_process_frames()
	for cube in get_cubes_in_radius(center, radius):
		if not is_open_since(cube, now):
			continue
		if midas_chance > 0.0 and randf() < midas_chance:
			try_midas(cube)
		if detonates and cube.cube_type == GameState.EXPLOSIVE_TYPE and not cube.is_broken:
			cube.take_damage(cube.max_hp * 2.0, LiveStats.DamageSource.SPLASH)
			continue
		if cube.take_damage(amount, LiveStats.DamageSource.SPLASH):
			fires.burn_from_hit(cube, amount, burn_mult)

func is_open_since(cube: Cube, frame: int) -> bool:
	#the cube's layer opened before this frame, so an area hit from then can reach it
	return opened_frames[cube.layer] < frame

func get_splash_midas_chance() -> float:
	#Midas' Reach: the chance each Metal Cube a click's splash hits goes up a metal
	return RareCubes.get_midas_chance() if GameState.has_skill(MIDAS_REACH_SKILL) else 0.0

func try_midas(cube: Cube) -> bool:
	#Midas Touch: a Metal Cube turns into the next metal up, keeping its share of HP. Iridium is the top, and the
	#core is left to Golden Core. True if it went up
	var step := RareCubes.METAL_TIERS.find(cube.cube_type) + 1
	if step <= 0 or step >= RareCubes.METAL_TIERS.size() or cube.is_black_hole or cube.is_locked or cube.is_broken:
		return false
	change_cube_type(cube, RareCubes.METAL_TIERS[step])
	midas_raised.emit(cube)
	return true
#endregion

#region - COSMIC PERKS
func spill_overflow(from: Vector3i, excess: float, source: LiveStats.DamageSource, generation: int) -> void:
	#Overflow: the damage a hit had left after breaking its cube goes on to the touching cube with the least HP, and
	#on from there while it keeps breaking them. generation is the grid's before the hit, so nothing spills into a
	#grid that the hit's break rebuilt (a run's next, bigger cube)
	if not CosmicPerks.has(CosmicPerks.OVERFLOW) or generation != grid_generation:
		return
	excess *= CosmicPerks.get_value(CosmicPerks.OVERFLOW)
	var at := from
	for _hop in OVERFLOW_HOPS:
		if excess <= 0.0 or generation != grid_generation:
			return
		var next := get_weakest_neighbor(at)
		if next == null:
			return
		var hp := next.cur_hp
		if not next.take_damage(excess, source) or not next.is_broken:
			return
		excess -= hp
		at = next.grid_pos

func check_crumble(layer: int) -> void:
	#Crumble: once few enough of a layer's cubes are left, the rest break on their own and pay in full. Next frame,
	#so the break that set it off finishes first. Never the core
	if layer <= 0 or crumbling.has(layer) or layer >= shells.size() or not CosmicPerks.has(CosmicPerks.CRUMBLE):
		return
	var left := shells[layer].size()
	if left == 0 or left > floori(get_layer_count(layer) * CosmicPerks.get_value(CosmicPerks.CRUMBLE)):
		return
	crumbling[layer] = true
	crumble_layer.call_deferred(layer, grid_generation)

func crumble_layer(layer: int, generation: int) -> void:
	#the flag comes off after, so these breaks don't set it off again
	if generation == grid_generation and layer < shells.size():
		for cube: Cube in shells[layer].duplicate():
			if generation != grid_generation:
				break
			if is_instance_valid(cube) and not cube.is_broken and not cube.is_black_hole:
				cube.take_damage(cube.cur_hp, LiveStats.DamageSource.SPLASH)
	crumbling.erase(layer)

func get_damage_taken_mult(cube: Cube, source: LiveStats.DamageSource) -> float:
	#what the Cosmic Perks multiply a hit on this cube by (Cube.take_damage asks): Clutch on the core's last stretch,
	#Under Pressure as its layer empties, Armor Break on drone hits after a click, and GridPerks' own (Fault Lines,
	#Supercritical, Spaghettification)
	if CosmicPerks.get_owned_count() == 0:
		return 1.0
	var mult := 1.0
	if cube.is_black_hole:
		if CosmicPerks.has(CosmicPerks.CLUTCH) and cube.cur_hp <= cube.max_hp * CLUTCH_SHARE:
			mult *= CosmicPerks.get_value(CosmicPerks.CLUTCH)
	elif CosmicPerks.has(CosmicPerks.UNDER_PRESSURE) and cube.layer < shells.size():
		#0 with the layer full, all of it on the last cube left
		var count := get_layer_count(cube.layer)
		var gone := float(count - shells[cube.layer].size()) / maxi(count - 1, 1)
		mult *= 1.0 + CosmicPerks.get_value(CosmicPerks.UNDER_PRESSURE) * clampf(gone, 0.0, 1.0)
	if source == LiveStats.DamageSource.DRONE and cube.armor_break_until > Time.get_ticks_msec():
		mult *= 1.0 + CosmicPerks.get_value(CosmicPerks.ARMOR_BREAK)
	return mult * perks.get_taken_mult(cube, source)

func shatters(cube: Cube, amount: float) -> bool:
	#Shatterpoint: a hit that leaves a cube (not the core) under a share of its max HP breaks it
	if cube.is_black_hole or not CosmicPerks.has(CosmicPerks.SHATTERPOINT):
		return false
	return cube.cur_hp - amount < cube.max_hp * CosmicPerks.get_value(CosmicPerks.SHATTERPOINT)

func is_volatile(cube: Cube) -> bool:
	#Volatile: a cube an explosion broke may explode too
	return (cube.last_source == LiveStats.DamageSource.EXPLOSION and CosmicPerks.has(CosmicPerks.VOLATILE)
		and randf() < CosmicPerks.get_value(CosmicPerks.VOLATILE))

func roll_jackpot(cube: Cube) -> void:
	#Jackpot: now and then a broken cube pays many times over (on top of what its HP already paid)
	if not CosmicPerks.has(CosmicPerks.JACKPOT) or randf() >= JACKPOT_CHANCE:
		return
	pending_credits += get_cube_value(cube) * payout_mult * (CosmicPerks.get_value(CosmicPerks.JACKPOT) - 1.0)
	cube_word.emit(cube, "Jackpot!", JACKPOT_COLOR)

func drop_meteor_shower(cube: Cube) -> void:
	#Meteor Shower: a broken Iridium Cube drops meteors on random cubes in reach, next frame
	if cube.cube_type != RareCubes.IRIDIUM_TYPE or not CosmicPerks.has(CosmicPerks.METEOR_SHOWER):
		return
	land_meteors.call_deferred(int(CosmicPerks.get_value(CosmicPerks.METEOR_SHOWER)), cube.max_hp * METEOR_SHARE,
		grid_generation)

func land_meteors(count: int, damage: float, generation: int) -> void:
	for _meteor in count:
		if generation != grid_generation or exposed_cubes.is_empty():
			return
		for _try in METEOR_TRIES:
			var target := exposed_cubes[randi() % exposed_cubes.size()] as Cube
			if is_instance_valid(target) and not target.is_broken and not target.is_locked:
				cube_word.emit(target, "Meteor!", METEOR_COLOR)
				target.take_damage(damage, LiveStats.DamageSource.EXPLOSION)
				break
#endregion
