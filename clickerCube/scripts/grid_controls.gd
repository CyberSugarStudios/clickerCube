extends Node

#region - CONSTS
#Polishing's words over a gem: its progress, and the moment it's done
const POLISH_COLOR := Color(0.75, 0.92, 1.0)
const POLISHED_COLOR := Color(0.55, 1.0, 0.95)
#Midas Touch's word over a metal it raises
const MIDAS_COLOR := Color(1.0, 0.82, 0.25)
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
#endregion

func _ready() -> void:
	#words over cubes the grid changes: Midas Touch raising a metal (from a click, its splash or a burn), and a
	#Merchant Drone finishing a polish (Lapidary)
	if grid:
		grid.midas_raised.connect(show_midas)
		grid.gem_polished.connect(show_polished)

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

func _physics_process(_delta: float) -> void:
	if pending_tap:
		pending_tap = false
		hit_cube_at(tap_pos)

func hit_cube_at(screen_pos: Vector2) -> void:
	var from := camera.project_ray_origin(screen_pos)
	var to := from + camera.project_ray_normal(screen_pos) * 1000.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var result := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return
	var cube := result.collider as Cube
	#Deep Breach: a cube under the outermost layer can be seen through a gap before it's in reach
	if cube == null or not cube.is_exposed:
		return
	if not cube.is_locked:
		grid.player_target = cube
	LiveStats.record_click()
	#Echo: one click can hit several times; each hit rolls its own crit, splashes and burns
	for _hit in GameState.get_click_hits():
		if not hit_once(cube, result.position):
			return

func hit_once(cube: Cube, at: Vector3) -> bool:
	#one click hit; false once the cube can't take more (broken or locked)
	if GameState.has_skill(GameState.POLISHING_SKILL) and cube.can_polish():
		#Polishing: a click on a Gem Cube that isn't polished yet polishes it instead of hitting it
		if grid.work.polish_cube(cube):
			damage_numbers.spawn_text("Polished!", at, POLISHED_COLOR, true)
		else:
			damage_numbers.spawn_text("%d/%d" % [cube.polish_clicks, cube.cube_type.polish_clicks], at, POLISH_COLOR)
		return true
	if GameState.has_skill(GameState.MIDAS_TOUCH_SKILL) and randf() < GameState.get_midas_chance():
		grid.try_midas(cube)
	var is_crit := GameState.roll_click_crit()
	var damage := GameState.get_click_damage(is_crit)
	var total := damage
	if cube.is_black_hole:
		#Event Horizon
		total *= GameState.get_core_click_mult()
	else:
		#Fracture: a share of the cube's max HP on top, never on the core
		total += GameState.get_fracture_damage(cube.max_hp)
	if not cube.take_damage(total, LiveStats.DamageSource.CLICK):
		return false
	damage_numbers.spawn(total, at, is_crit)
	var burn_mult := GameState.get_click_burn_mult()
	if GameState.has_skill(GameState.SPLASH_SKILL):
		grid.apply_splash(cube.grid_pos, damage * GameState.splash_fraction, burn_mult, grid.get_splash_midas_chance())
	grid.fires.burn_from_hit(cube, damage, burn_mult)
	return not cube.is_broken

func queue_tap(screen_pos: Vector2) -> void:
	pending_tap = true
	tap_pos = screen_pos

func rotate_grid(relative: Vector2) -> void:
	grid.rotate(Vector3.UP, relative.x * rotate_speed)
	grid.rotate(Vector3.RIGHT, relative.y * rotate_speed)

func show_midas(cube: Cube) -> void:
	if damage_numbers and faces_camera(cube):
		damage_numbers.spawn_text("%s!" % cube.cube_type.display_name, cube.global_position, MIDAS_COLOR, true)

func show_polished(cube: Cube) -> void:
	if damage_numbers and faces_camera(cube):
		damage_numbers.spawn_text("Polished!", cube.global_position, POLISHED_COLOR, true)

func faces_camera(cube: Cube) -> bool:
	#the half of the layer turned toward the camera, so words don't float over cubes hidden behind it
	if camera == null:
		return true
	return (cube.global_position - grid.global_position).dot(camera.global_position - grid.global_position) > 0.0
