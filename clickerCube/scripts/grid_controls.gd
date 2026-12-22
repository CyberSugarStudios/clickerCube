extends Node

#region - CONSTS
#Polishing's words over a gem: its progress, and the moment it's done
const POLISH_COLOR := Color(0.75, 0.92, 1.0)
const POLISHED_COLOR := Color(0.55, 1.0, 0.95)
#Midas Touch's word over a metal it raises
const MIDAS_COLOR := Color(1.0, 0.82, 0.25)
#Leave it Alone: a click this close to a drone on screen (in pixels) clicks it
const DRONE_CLICK_RADIUS: float = 28.0
#endregion

#region - VARS

#region - EXPORT VARS
@export var camera: Camera3D
@export var grid: CubeGrid
@export var drag_threshold: float = 20.0
@export var quick_drag_threshold: float = 80.0
@export var quick_tap_time: float = 0.10
@export var rotate_speed: float = 0.01
@export var click_streak_window: float = 0.35
@export var damage_numbers: DamageNumbers
##the node that holds the drones (Leave it Alone counts clicks on them)
@export var drones_root: Node3D
#endregion

var is_mouse_rotating: bool = false
var last_tap_time: float = -1.0
var in_click_streak: bool = false
var is_pressing: bool = false
var is_dragging: bool = false
var press_pos: Vector2
var pending_tap: bool  = false
var tap_pos: Vector2
var press_time: float = 0.0
#The Abyss Stares Back: how long the run's core has gone unclicked
var core_wait: float = 0.0
#the Cosmic Perks that change clicks (Momentum, Patience, Bullseye, Shadowboxing)
var click_perks: ClickPerks
#endregion

func _ready() -> void:
	#words over cubes the grid changes: Midas Touch raising a metal (from a click, its splash or a burn), and a
	#Merchant Drone finishing a polish (Lapidary)
	if grid:
		grid.midas_raised.connect(show_midas)
		grid.gem_polished.connect(show_polished)
		grid.cube_word.connect(show_word)
		click_perks = ClickPerks.new()
		add_child(click_perks)
		click_perks.setup(grid, camera, damage_numbers)

func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			queue_tap(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			is_mouse_rotating = event.pressed
		return

	if event is InputEventMouseMotion:
		if is_mouse_rotating:
			rotate_grid(event.relative)
		return

	if event is InputEventScreenTouch and event.index == 0:
		if event.pressed:
			is_pressing = true
			is_dragging = false
			press_pos = event.position
			press_time = Time.get_ticks_msec() / 1000.0
			in_click_streak = last_tap_time >= 0.0 and press_time - last_tap_time < click_streak_window
		else:
			if is_pressing and not is_dragging:
				queue_tap(event.position)
				last_tap_time = Time.get_ticks_msec() / 1000.0
			is_pressing = false
			is_dragging = false
	elif event is InputEventScreenDrag and event.index == 0 and is_pressing:
		var held_for := Time.get_ticks_msec() / 1000.0 - press_time
		var use_quick := held_for < quick_tap_time or in_click_streak
		var threshold := quick_drag_threshold if use_quick else drag_threshold
		if not is_dragging and event.position.distance_to(press_pos) > threshold:
			is_dragging = true
		if is_dragging:
			rotate_grid(event.relative)

func _process(delta: float) -> void:
	#The Abyss Stares Back: the run's core, all that's left, goes a minute without a click
	if GameState.run_waiting or grid.get_exposed_core() == null:
		core_wait = 0.0
		return
	core_wait += delta
	if core_wait >= Achievements.ABYSS_SECONDS:
		Achievements.note_once(Achievements.ABYSS)

func _physics_process(_delta: float) -> void:
	if pending_tap:
		pending_tap = false
		hit_cube_at(tap_pos)

func hit_cube_at(screen_pos: Vector2) -> void:
	var from := camera.project_ray_origin(screen_pos)
	var to := from + camera.project_ray_normal(screen_pos) * 1000.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var result := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if is_near_drone(screen_pos):
		Achievements.add(Achievements.DRONE_CLICKS)
	if result.is_empty():
		Achievements.add(Achievements.EMPTY_CLICKS)
		shadowbox()
		return
	var cube := result.collider as Cube
	#Deep Breach: a cube under the outermost layer can be seen through a gap before it's in reach. A miss on the
	#grid (the gray preview of the next layer) or on a cube out of reach is a click on a locked cube
	if cube == null or not cube.is_exposed:
		Achievements.add(Achievements.LOCKED_CLICKS)
		return
	if cube.is_locked:
		Achievements.add(Achievements.LOCKED_CLICKS)
	else:
		grid.player_target = cube
	if cube.is_black_hole:
		core_wait = 0.0
	land_click(cube, result.position, click_perks.get_click_mult(cube))

func shadowbox() -> void:
	#Shadowboxing (a Cosmic Perk): a click on empty space hits a random cube you can reach instead, for part of a click
	if GameState.run_waiting or not CosmicPerks.has(CosmicPerks.SHADOWBOXING):
		return
	var cube := click_perks.pick_cube()
	if cube:
		land_click(cube, cube.global_position,
			click_perks.get_click_mult(null) * CosmicPerks.get_value(CosmicPerks.SHADOWBOXING))

func land_click(cube: Cube, at: Vector3, mult: float) -> void:
	#one click on a cube. mult is what the Cosmic Perks that change clicks multiply every hit of it by
	LiveStats.record_click()
	Achievements.add(Achievements.CLICKS)
	#Echo: one click can hit several times; each hit rolls its own crit, splashes and burns
	var landed := false
	var hits := GameState.get_click_hits()
	#Quicksilver (a Cosmic Perk): a few clicks after a Silver Cube breaks hit twice as often
	if CosmicPerks.take_quicksilver():
		hits *= 2
	for _hit in hits:
		var hp_before := cube.cur_hp
		var more := hit_once(cube, at, mult)
		landed = landed or cube.cur_hp < hp_before
		if not more:
			break
	if landed:
		ricochet(cube, mult)

func ricochet(from: Cube, mult: float) -> void:
	#Ricochet (a Cosmic Perk): a click that landed may bounce on to another cube for part of its damage, and that
	#bounce may bounce again
	if not CosmicPerks.has(CosmicPerks.RICOCHET):
		return
	var last := from
	for _bounce in ClickPerks.RICOCHET_MAX_BOUNCES:
		if randf() >= CosmicPerks.get_value(CosmicPerks.RICOCHET):
			return
		var next := click_perks.pick_cube(last)
		if next == null or next == last:
			return
		hit_once(next, next.global_position, mult * ClickPerks.RICOCHET_SHARE)
		last = next

func hit_once(cube: Cube, at: Vector3, mult: float = 1.0) -> bool:
	#one click hit; false once the cube can't take more (broken or locked)
	if GameState.has_skill(RareCubes.POLISHING_SKILL) and cube.can_polish():
		#Polishing: a click on a Gem Cube that isn't polished yet polishes it instead of hitting it
		if grid.work.polish_cube(cube):
			damage_numbers.spawn_text("Polished!", at, POLISHED_COLOR, true)
		else:
			damage_numbers.spawn_text("%d/%d" % [cube.polish_clicks, cube.cube_type.polish_clicks], at, POLISH_COLOR)
		return true
	if GameState.has_skill(RareCubes.MIDAS_TOUCH_SKILL) and randf() < RareCubes.get_midas_chance():
		grid.try_midas(cube)
	var crit_extra := click_perks.get_crit_extra(cube)
	var is_crit := GameState.roll_click_crit(crit_extra)
	Achievements.note_click_crit(is_crit)
	CosmicPerks.note_click_crit(is_crit)
	var damage := GameState.get_click_damage(is_crit) * mult * click_perks.get_hit_mult(cube)
	if is_crit and click_perks.rolls_overcrit(crit_extra):
		#Overcrit (a Cosmic Perk): crit chance past 100% can crit the crit
		damage *= GameState.crit_mult
		damage_numbers.spawn_text("Overcrit!", at, ClickPerks.OVERCRIT_COLOR)
	var total := damage
	if cube.is_black_hole:
		#Event Horizon
		total *= GameState.get_core_click_mult()
	else:
		#Fracture: a share of the cube's max HP on top, never on the core
		total += GameState.get_fracture_damage(cube.max_hp)
	var max_hp := cube.max_hp
	var hp_before := cube.cur_hp
	var generation := grid.grid_generation
	#Golden Clicks pays a share of what the cube is worth before the hit (a break can change it)
	var value := grid.get_cube_value(cube) if CosmicPerks.has(CosmicPerks.GOLDEN_CLICKS) else 0.0
	if not cube.take_damage(total, LiveStats.DamageSource.CLICK):
		return false
	click_perks.after_hit(cube, value)
	if cube.is_broken:
		#Overflow (a Cosmic Perk): what the break didn't need moves on
		grid.spill_overflow(cube.grid_pos, cube.last_hit - hp_before, LiveStats.DamageSource.CLICK, generation)
	Achievements.note_max(Achievements.CLICK_DAMAGE, total)
	if total >= max_hp * Achievements.OVERKILL_MULT:
		Achievements.note_once(Achievements.OVERKILL)
	damage_numbers.spawn(total, at, is_crit)
	var burn_mult := GameState.get_click_burn_mult()
	if GameState.has_skill(GameState.SPLASH_SKILL):
		grid.apply_splash(cube.grid_pos, damage * GameState.splash_fraction, burn_mult, grid.get_splash_midas_chance())
	grid.fires.burn_from_hit(cube, damage, burn_mult)
	return not cube.is_broken

func is_near_drone(screen_pos: Vector2) -> bool:
	#Leave it Alone: drones can't be hit, so a click close to one on screen counts as clicking it
	if drones_root == null:
		return false
	for drone in drones_root.get_children():
		var spot: Vector3 = (drone as Node3D).global_position
		if not camera.is_position_behind(spot) and camera.unproject_position(spot).distance_to(screen_pos) <= DRONE_CLICK_RADIUS:
			return true
	return false

func queue_tap(screen_pos: Vector2) -> void:
	pending_tap = true
	tap_pos = screen_pos

func rotate_grid(relative: Vector2) -> void:
	grid.rotate(Vector3.UP, relative.x * rotate_speed)
	grid.rotate(Vector3.RIGHT, relative.y * rotate_speed)

func show_midas(cube: Cube) -> void:
	if damage_numbers and faces_camera(cube):
		damage_numbers.spawn_text("%s!" % cube.cube_type.display_name, cube.global_position, MIDAS_COLOR, true)

func show_word(cube: Cube, text: String, color: Color) -> void:
	if damage_numbers and faces_camera(cube):
		damage_numbers.spawn_text(text, cube.global_position, color, true)

func show_polished(cube: Cube) -> void:
	if damage_numbers and faces_camera(cube):
		damage_numbers.spawn_text("Polished!", cube.global_position, POLISHED_COLOR, true)

func faces_camera(cube: Cube) -> bool:
	#the half of the layer turned toward the camera, so words don't float over cubes hidden behind it
	if camera == null:
		return true
	return (cube.global_position - grid.global_position).dot(camera.global_position - grid.global_position) > 0.0
