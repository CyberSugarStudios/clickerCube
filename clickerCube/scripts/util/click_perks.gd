extends Node
class_name ClickPerks
#the Cosmic Perks that change how clicks work: Momentum's combo, Patience's charge, Bullseye's moving target and its
#combo, the counted clicks (Deep Thought, Second Wind), Tantrum's opening seconds, the per-hit ones (Bruiser,
#Four-Leaf Clover, Overcrit, Armor Break, Golden Clicks), and the cubes Shadowboxing and Ricochet send a click to.
#GridControls asks it for each click's multiplier

#region - CONSTS
#Momentum: a click this soon after the last one adds a step; a longer pause starts over
const MOMENTUM_WINDOW: float = 1.0
const MOMENTUM_MAX_BONUS: float = 1.0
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
const RICOCHET_SHARE: float = 0.5
#Second Wind: every this many clicks in a run sets it off, for this long
const SECOND_WIND_CLICKS: int = 1000
const SECOND_WIND_SECONDS: float = 10.0
#Deep Thought: every this many clicks (since the game started)
const DEEP_THOUGHT_EVERY: int = 42
#Tantrum: how long after a run starts it lasts
const TANTRUM_SECONDS: float = 5.0
#Armor Break: how long a click leaves a cube open to drones
const ARMOR_BREAK_MSEC: int = 5000
const OVERCRIT_COLOR := Color(1.0, 0.45, 0.85)
const SECOND_WIND_COLOR := Color(0.55, 1.0, 0.7)
const DEEP_THOUGHT_COLOR := Color(0.7, 0.75, 1.0)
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
#Deep Thought: clicks since the game started; Second Wind: clicks this run, and when its boost ends (seconds)
var total_clicks: int = 0
var run_clicks: int = 0
var second_wind_until: float = -1.0
#endregion

func setup(on_grid: CubeGrid, on_camera: Camera3D, on_numbers: DamageNumbers) -> void:
	grid = on_grid
	camera = on_camera
	numbers = on_numbers
	reticle = BullseyeReticle.new()
	grid.add_child(reticle)
	GameState.run_started.connect(_on_run_started)

func _on_run_started() -> void:
	run_clicks = 0
	second_wind_until = -1.0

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
	mult *= get_counted_mult(now, at, cube != null)
	if CosmicPerks.has(CosmicPerks.TANTRUM) and Achievements.run_started_msec >= 0:
		#Tantrum: the first seconds of every run
		if (Time.get_ticks_msec() - Achievements.run_started_msec) / 1000.0 < TANTRUM_SECONDS:
			mult *= CosmicPerks.get_value(CosmicPerks.TANTRUM)
	return mult

func get_counted_mult(now: float, at: Vector3, show_word: bool) -> float:
	#Deep Thought: every 42nd click; Second Wind: every 1,000th click of a run starts a few seconds of harder clicks
	total_clicks += 1
	run_clicks += 1
	var mult := 1.0
	if CosmicPerks.has(CosmicPerks.DEEP_THOUGHT) and total_clicks % DEEP_THOUGHT_EVERY == 0:
		mult *= CosmicPerks.get_value(CosmicPerks.DEEP_THOUGHT)
		if show_word:
			numbers.spawn_text("42!", at, DEEP_THOUGHT_COLOR, true)
	if CosmicPerks.has(CosmicPerks.SECOND_WIND):
		if run_clicks % SECOND_WIND_CLICKS == 0:
			second_wind_until = now + SECOND_WIND_SECONDS
			if show_word:
				numbers.spawn_text("Second Wind!", at, SECOND_WIND_COLOR, true)
		if now < second_wind_until:
			mult *= CosmicPerks.get_value(CosmicPerks.SECOND_WIND)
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
