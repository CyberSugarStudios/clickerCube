extends Node
class_name ClickPerks
#the Cosmic Perks that change how clicks work: Momentum's combo, Patience's charge, Bullseye's moving target and its
#combo, Deep Thought's counted clicks, Tantrum's opening seconds, the cubes a click also hits (Mirror Image,
#Piercing, Hammer Fall, Face Slam, Cheat Code), the per-hit ones (Bruiser,
#Four-Leaf Clover, Overcrit, Armor Break, Golden Clicks), and the cubes Shadowboxing and Ricochet send a click to.
#GridControls asks it for each click's multiplier

#region - CONSTS
#Momentum: a click this soon after the last one adds a step; a longer pause starts over
const MOMENTUM_WINDOW: float = 1.0
const MOMENTUM_MAX_BONUS: float = 5.0
#Momentum's word shows every this many steps
const MOMENTUM_SHOW_EVERY: int = 10
#Patience: this long without a click charges it fully
const PATIENCE_FULL_SECONDS: float = 60.0
#Patience's word shows from this multiplier up
const PATIENCE_SHOW_FROM: float = 2.0
#Bullseye: how long it waits on a cube before moving on (and resetting the combo)
const BULLSEYE_SECONDS: float = 3.0
#a face counts as turned toward the camera past this (its outward direction against the way to the camera)
const FACING_MIN: float = 0.35
#random cubes tried when picking one that faces the camera
const PICK_TRIES: int = 40
const MOMENTUM_COLOR := Color(1.0, 0.7, 0.3)
const PATIENCE_COLOR := Color(0.6, 0.85, 1.0)
const BULLSEYE_COLOR := Color(1.0, 0.3, 0.3)
#Ricochet: the most bounces one click makes, and the share of the click each lands
const RICOCHET_MAX_BOUNCES: int = 10
const RICOCHET_SHARE: float = 1.0
#Deep Thought: every this many clicks (since the game started)
const DEEP_THOUGHT_EVERY: int = 42
#Tantrum: how long after a run starts it lasts
const TANTRUM_SECONDS: float = 5.0
#Armor Break: how long a click leaves a cube open to drones
const ARMOR_BREAK_MSEC: int = 5000
const OVERCRIT_COLOR := Color(1.0, 0.45, 0.85)
const DEEP_THOUGHT_COLOR := Color(0.7, 0.75, 1.0)
#Meteor: how often one is ready (msec) and how far its patch reaches (2 is 5x5)
const METEOR_MSEC: int = 60000
const METEOR_REACH: int = 2
const HAMMER_COLOR := Color(0.85, 0.85, 0.95)
const METEOR_STRIKE_COLOR := Color(1.0, 0.55, 0.25)
#endregion

#region - VARS
var grid: CubeGrid
var camera: Camera3D
var numbers: DamageNumbers
var reticle: BullseyeReticle
#Momentum: clicks in a row
var momentum_steps: int = 0
#when the last click landed, in seconds since the game started (-1 before the first)
var last_click_time: float = -1.0
#Bullseye: the cube it's on, hits on it in a row, and how long until it moves on
var bullseye_cube: Cube
var bullseye_combo: int = 0
var bullseye_timer: float = 0.0
#Deep Thought: clicks since the game started
var total_clicks: int = 0
#Hammer Fall: clicks that landed on a cube since the game started; Meteor: when the next is ready
var cube_clicks: int = 0
var meteor_ready_msec: int = 0
#endregion

func setup(on_grid: CubeGrid, on_camera: Camera3D, on_numbers: DamageNumbers) -> void:
	grid = on_grid
	camera = on_camera
	numbers = on_numbers
	reticle = BullseyeReticle.new()
	grid.add_child(reticle)

func _process(delta: float) -> void:
	update_bullseye(delta)

#region - CLICKS
func get_click_mult(cube: Cube) -> float:
	#called once per click, before its hits, with the cube it landed on (null for empty space): how many times
	#harder every hit of this click lands
	var now := Time.get_ticks_msec() / 1000.0
	var idle := now - last_click_time if last_click_time >= 0.0 else now
	last_click_time = now
	CosmicPerks.note_click()
	var at := cube.global_position if cube else Vector3.ZERO
	var mult := get_momentum_mult(idle, at, cube != null)
	mult *= get_patience_mult(idle, at, cube != null)
	mult *= get_bullseye_mult(cube, at)
	mult *= get_counted_mult(at, cube != null)
	if CosmicPerks.has(CosmicPerks.TANTRUM) and Achievements.run_started_msec >= 0:
		#Tantrum: the first seconds of every run
		if (Time.get_ticks_msec() - Achievements.run_started_msec) / 1000.0 < TANTRUM_SECONDS:
			mult *= CosmicPerks.get_value(CosmicPerks.TANTRUM)
	return mult

func get_counted_mult(at: Vector3, show_word: bool) -> float:
	#Deep Thought: every 42nd click
	total_clicks += 1
	var mult := 1.0
	if CosmicPerks.has(CosmicPerks.DEEP_THOUGHT) and total_clicks % DEEP_THOUGHT_EVERY == 0:
		mult *= CosmicPerks.get_value(CosmicPerks.DEEP_THOUGHT)
		if show_word:
			numbers.spawn_text("42!", at, DEEP_THOUGHT_COLOR, true)
	return mult

func get_momentum_mult(idle: float, at: Vector3, show_word: bool) -> float:
	#Momentum: each quick click adds a step of click damage, up to a cap
	if not CosmicPerks.has(CosmicPerks.MOMENTUM):
		momentum_steps = 0
		return 1.0
	momentum_steps = momentum_steps + 1 if idle < MOMENTUM_WINDOW else 0
	var bonus := minf(momentum_steps * CosmicPerks.get_value(CosmicPerks.MOMENTUM), MOMENTUM_MAX_BONUS)
	if show_word and momentum_steps > 0 and momentum_steps % MOMENTUM_SHOW_EVERY == 0:
		numbers.spawn_text("Combo +%d%%" % roundi(bonus * 100.0), at, MOMENTUM_COLOR)
	return 1.0 + bonus

func get_patience_mult(idle: float, at: Vector3, show_word: bool) -> float:
	#Patience: the longer the wait since the last click, the harder this one hits
	if not CosmicPerks.has(CosmicPerks.PATIENCE):
		return 1.0
	var charge := clampf(idle / PATIENCE_FULL_SECONDS, 0.0, 1.0)
	var mult := 1.0 + (CosmicPerks.get_value(CosmicPerks.PATIENCE) - 1.0) * charge
	if show_word and mult >= PATIENCE_SHOW_FROM:
		numbers.spawn_text("Patience x%s" % String.num(mult, 1), at, PATIENCE_COLOR, true)
	return mult

func get_bullseye_mult(cube: Cube, at: Vector3) -> float:
	#Bullseye: a click on its cube lands times the combo (x2, x3... up to the perk's top) and moves it on; a click
	#anywhere else starts the combo over
	if bullseye_cube == null or not CosmicPerks.has(CosmicPerks.BULLSEYE):
		return 1.0
	if cube != bullseye_cube:
		bullseye_combo = 0
		return 1.0
	var top := maxi(2, int(CosmicPerks.get_value(CosmicPerks.BULLSEYE)))
	bullseye_combo = mini(bullseye_combo + 1, top - 1)
	numbers.spawn_text("Bullseye x%d!" % (bullseye_combo + 1), at, BULLSEYE_COLOR, true)
	move_bullseye()
	return bullseye_combo + 1.0
#endregion

#region - HITS
func get_crit_extra(cube: Cube) -> float:
	#Four-Leaf Clover: crit chance for a click hit on a cube touching an Emerald Cube
	if not CosmicPerks.has(CosmicPerks.FOUR_LEAF_CLOVER) or not grid.touches_type(cube.grid_pos, RareCubes.EMERALD_TYPE):
		return 0.0
	return CosmicPerks.get_value(CosmicPerks.FOUR_LEAF_CLOVER)

func rolls_overcrit(crit_extra: float) -> bool:
	#Overcrit: a crit rolls again with the crit chance past 100%
	if not CosmicPerks.has(CosmicPerks.OVERCRIT):
		return false
	return randf() < GameState.get_click_crit_chance(crit_extra) - 1.0

func get_hit_mult(cube: Cube) -> float:
	#Bruiser: the more of its HP a cube has lost, the harder a click hit lands on it
	if not CosmicPerks.has(CosmicPerks.BRUISER) or cube.max_hp <= 0.0:
		return 1.0
	var lost := clampf(1.0 - cube.cur_hp / cube.max_hp, 0.0, 1.0)
	return 1.0 + CosmicPerks.get_value(CosmicPerks.BRUISER) * lost

func after_hit(cube: Cube, value: float) -> void:
	#a click hit landed: Armor Break opens the cube to drones for a while, Golden Clicks pays a share of what it
	#was worth (value, from before the hit), Irradiate makes it glow, and a hit on the core ends Stare Down's build-up
	if cube.is_black_hole:
		grid.perks.click_core()
	grid.perks.irradiate(cube)
	if CosmicPerks.has(CosmicPerks.ARMOR_BREAK):
		cube.armor_break_until = Time.get_ticks_msec() + ARMOR_BREAK_MSEC
	if CosmicPerks.has(CosmicPerks.GOLDEN_CLICKS):
		grid.pending_credits += value * grid.payout_mult * CosmicPerks.get_value(CosmicPerks.GOLDEN_CLICKS)
#endregion

#region - EXTRA HITS
func get_extra_hits(cube: Cube) -> Array[Array]:
	#the other cubes a click that landed on this cube hits, each as [cube, share of the click]: Mirror Image's
	#three straight lines through it, Piercing's line behind it, and on every 25th click, Hammer Fall's 3x3 patch
	#around it. Called once per click, so it counts the click too
	var extra: Array[Array] = []
	if CosmicPerks.has(CosmicPerks.MIRROR_IMAGE):
		var share := CosmicPerks.get_value(CosmicPerks.MIRROR_IMAGE)
		for crossed in get_cross(cube):
			extra.append([crossed, share])
	if CosmicPerks.has(CosmicPerks.PIERCING):
		var share := CosmicPerks.get_value(CosmicPerks.PIERCING)
		for behind in get_line_behind(cube):
			extra.append([behind, share])
	cube_clicks += 1
	if CosmicPerks.has(CosmicPerks.HAMMER_FALL) and cube_clicks % get_every(CosmicPerks.HAMMER_FALL) == 0:
		numbers.spawn_text("Hammer Fall!", cube.global_position, HAMMER_COLOR, true)
		for next in get_face_patch(cube, 1):
			extra.append([next, 1.0])
	return extra

func after_click(cube: Cube) -> void:
	#after a click's hits: a Meteor once a minute
	var now := Time.get_ticks_msec()
	if CosmicPerks.has(CosmicPerks.METEOR) and now >= meteor_ready_msec:
		meteor_ready_msec = now + METEOR_MSEC
		call_meteor(cube)

func add_area_hits(cube: Cube, at: Vector3, mult: float) -> void:
	#Face Slam: every other cube on the clicked face; Cheat Code: every other cube in reach. Both take a share of
	#the click (its average crit included), paid out a little at a time by the grid (see GridPerks.add_area)
	var slam := CosmicPerks.has(CosmicPerks.FACE_SLAM)
	var cheat := CosmicPerks.has(CosmicPerks.CHEAT_CODE)
	if not slam and not cheat:
		return
	var crit := clampf(GameState.get_click_crit_chance(), 0.0, 1.0)
	var click := lerpf(GameState.get_click_damage(false), GameState.get_click_damage(true), crit) * mult
	var face := get_click_face(cube, at) if slam else -1
	var face_damage := click * CosmicPerks.get_value(CosmicPerks.FACE_SLAM) if slam else 0.0
	var all_damage := click * CosmicPerks.get_value(CosmicPerks.CHEAT_CODE) if cheat else 0.0
	grid.perks.add_area(face, face_damage, all_damage, cube)

func get_every(id: StringName) -> int:
	return maxi(int(CosmicPerks.get_value(id)), 1)

func call_meteor(cube: Cube) -> void:
	#Meteor: many clicks' worth of damage, spread over a patch of the face around the clicked cube
	var side := METEOR_REACH * 2 + 1
	var damage := GameState.click_damage * CosmicPerks.get_value(CosmicPerks.METEOR) / (side * side)
	numbers.spawn_text("Meteor strike!", cube.global_position, METEOR_STRIKE_COLOR, true)
	var targets := get_face_patch(cube, METEOR_REACH)
	if is_open(cube):
		targets.append(cube)
	land_all(targets, func(_target: Cube) -> float: return damage)

func land_all(targets: Array[Cube], get_damage: Callable) -> void:
	#hits each cube that's still standing; stops if a break finished the grid (the rest belong to the old one)
	var generation := grid.grid_generation
	for target in targets:
		if generation != grid.grid_generation:
			return
		if is_instance_valid(target) and not target.is_broken:
			target.take_damage(get_damage.call(target), LiveStats.DamageSource.PERK)

func is_open(found: Variant) -> bool:
	#a cube in reach that can be hit (a Variant, so a freed cube can be checked too)
	if not is_instance_valid(found):
		return false
	var cube := found as Cube
	return cube != null and cube.is_exposed and not cube.is_broken and not cube.is_locked

func get_face_axis(cube: Cube) -> int:
	#the axis the face it's on looks along (the first one, for a cube on an edge or corner)
	for axis in 3:
		if absi(cube.grid_pos[axis]) == cube.layer:
			return axis
	return 0

func get_face_patch(cube: Cube, reach: int) -> Array[Cube]:
	#the cubes in reach in a square on its face around it (not the cube itself): reach 1 is 3x3
	var patch: Array[Cube] = []
	var axis := get_face_axis(cube)
	var first := (axis + 1) % 3
	var second := (axis + 2) % 3
	for i in range(-reach, reach + 1):
		for j in range(-reach, reach + 1):
			if i == 0 and j == 0:
				continue
			var pos := cube.grid_pos
			pos[first] += i
			pos[second] += j
			var next: Cube = grid.cells.get(pos)
			if is_open(next):
				patch.append(next)
	return patch

func get_click_face(cube: Cube, at: Vector3) -> int:
	#the face of its layer the click landed on, as axis * 2 (+1 on the positive side): the outer face of the cube
	#the click point is furthest out on, or get_face_axis's when the point says nothing (a click at the center)
	var local := grid.to_local(at) - cube.position
	var best := -1
	var best_reach := 0.01
	for axis in 3:
		if cube.grid_pos[axis] == 0 or absi(cube.grid_pos[axis]) != cube.layer:
			continue
		var reach := local[axis] * signf(cube.grid_pos[axis])
		if reach > best_reach:
			best_reach = reach
			best = axis
	if best < 0:
		best = get_face_axis(cube)
	return best * 2 + (1 if cube.grid_pos[best] > 0 else 0)

func get_cross(cube: Cube) -> Array[Cube]:
	#Mirror Image: the cubes in reach on the three straight lines through it, from one side of the grid to the other
	var cross: Array[Cube] = []
	for axis in 3:
		var pos := cube.grid_pos
		for i in range(-grid.grid_half, grid.grid_half + 1):
			pos[axis] = i
			if pos == cube.grid_pos:
				continue
			var next: Cube = grid.cells.get(pos)
			if is_open(next):
				cross.append(next)
	return cross

func get_line_behind(cube: Cube) -> Array[Cube]:
	#Piercing: the cubes in reach on the straight line from its face through the grid (Deep Breach's open layers,
	#and the cube on the far side)
	var line: Array[Cube] = []
	var axis := get_face_axis(cube)
	var step := -signi(cube.grid_pos[axis])
	if step == 0:
		return line
	var pos := cube.grid_pos
	pos[axis] += step
	while absi(pos[axis]) <= grid.grid_half:
		var next: Cube = grid.cells.get(pos)
		if is_open(next):
			line.append(next)
		pos[axis] += step
	return line
#endregion

#region - BULLSEYE
func update_bullseye(delta: float) -> void:
	#shown while you own it and a run is on; it moves on when its cube breaks (keeping the combo) or its time is up
	if not CosmicPerks.has(CosmicPerks.BULLSEYE) or GameState.run_waiting or grid.shells.is_empty():
		reticle.hide()
		bullseye_cube = null
		bullseye_combo = 0
		return
	if not is_target(bullseye_cube):
		move_bullseye()
		return
	bullseye_timer -= delta
	if bullseye_timer <= 0.0:
		bullseye_combo = 0
		move_bullseye()

func move_bullseye() -> void:
	bullseye_timer = BULLSEYE_SECONDS
	bullseye_cube = pick_cube(bullseye_cube)
	if bullseye_cube == null:
		reticle.hide()
		return
	var normal := get_facing_normal(bullseye_cube)
	if normal == Vector3.ZERO:
		normal = get_outward_normals(bullseye_cube)[0]
	reticle.place(bullseye_cube, normal)
#endregion

#region - PICKING
func pick_cube(avoid: Cube = null) -> Cube:
	#a random cube you can hit, one with a face turned toward the camera if possible, other than avoid unless it's
	#the only one (a lone core)
	var pool := grid.exposed_cubes
	if pool.is_empty():
		return null
	var fallback: Cube = null
	for _try in PICK_TRIES:
		var cube := pool[randi() % pool.size()] as Cube
		if cube == avoid or not is_target(cube):
			continue
		if get_facing_normal(cube) != Vector3.ZERO:
			return cube
		if fallback == null:
			fallback = cube
	if fallback == null and is_target(avoid):
		return avoid
	return fallback

func is_target(cube: Cube) -> bool:
	return is_instance_valid(cube) and not cube.is_broken and not cube.is_locked and cube.is_exposed and cube.visible

func get_outward_normals(cube: Cube) -> Array[Vector3]:
	#the directions (grid space) its outer faces point: one for a face cube, two on an edge, three on a corner,
	#and all six for the core
	var normals: Array[Vector3] = []
	var pos := cube.grid_pos
	var reach := maxi(absi(pos.x), maxi(absi(pos.y), absi(pos.z)))
	for axis in 3:
		var along := pos[axis]
		if absi(along) != reach:
			continue
		var sides: Array[int] = [-1, 1]
		if along != 0:
			sides = [signi(along)]
		for side in sides:
			var normal := Vector3.ZERO
			normal[axis] = side
			normals.append(normal)
	return normals

func get_facing_normal(cube: Cube) -> Vector3:
	#the outer face most turned toward the camera, or zero when none is turned toward it enough
	var to_camera := (camera.global_position - cube.global_position).normalized()
	var best := Vector3.ZERO
	var best_facing := FACING_MIN
	for normal in get_outward_normals(cube):
		var facing := (grid.global_basis * normal).normalized().dot(to_camera)
		if facing > best_facing:
			best_facing = facing
			best = normal
	return best
#endregion
