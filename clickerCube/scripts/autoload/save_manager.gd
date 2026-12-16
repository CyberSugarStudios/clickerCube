extends Node

const SAVE_PATH := "user://save.json"
const TEMP_PATH := "user://save.tmp"
const CORRUPT_PATH := "user://save_corrupt.json"
const SAVE_VERSION: int = 1
const AUTOSAVE_SECONDS: float = 30.0
const DEBUG_DELETE_SAVE_ON_START: bool = false

#the cubes in play as the save had them (GridSave.get_state), until the grid takes them to resume the run
var saved_cubes: Dictionary = {}

func _ready() -> void:
	if DEBUG_DELETE_SAVE_ON_START:
		push_warning("DEBUG_DELETE_SAVE_ON_START is on")
		delete_save()
	load_game()

	var timer := Timer.new()
	timer.wait_time = AUTOSAVE_SECONDS
	timer.autostart = true
	timer.timeout.connect(save_game)
	add_child(timer)

	GameState.run_completed.connect(save_game.unbind(1))
	GameState.skills_changed.connect(save_game)
	GameState.collapsed.connect(save_game)
	GameState.big_banged.connect(save_game)
	#Radiation is only spent on cap raises, so save right away
	GameState.radiation_changed.connect(save_game.unbind(1))
	#an Exchange between Core Shard colors changes nothing else, so save whenever the shards change
	GameState.core_shards_changed.connect(save_game.unbind(1))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_game()

func save_game() -> void:
	#achievements keep a file of their own (nothing resets them), saved along with the game
	Achievements.save_file()
	var data := GameSave.get_data()
	data["cubes"] = get_cube_state()
	data["version"] = SAVE_VERSION
	data["saved_at"] = Time.get_unix_time_from_system()
	var file := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Save failed: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	DirAccess.rename_absolute(TEMP_PATH, SAVE_PATH)

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Dictionary:
		push_error("Save file unreadable, starting fresh. Kept a copy at %s" % CORRUPT_PATH)
		DirAccess.rename_absolute(SAVE_PATH, CORRUPT_PATH)
		return
	if int(data.get("version", 0)) > SAVE_VERSION:
		push_error("Save file is from a newer version of the game")
		return
	GameSave.load_data(data)
	var cubes: Variant = data.get("cubes", {})
	saved_cubes = cubes if cubes is Dictionary else {}
	var now := Time.get_unix_time_from_system()
	var saved_at := float(data.get("saved_at", now))
	GameState.offline_seconds = maxf(0.0, now - saved_at)

func get_cube_state() -> Dictionary:
	#the grid's cubes as they are now. Until the grid has taken the loaded ones back (it does as it starts), saves
	#keep those, so a save made while the game is still starting up doesn't lose them
	if not saved_cubes.is_empty():
		return saved_cubes
	var grid := get_tree().get_first_node_in_group(CubeGrid.GROUP) as CubeGrid
	return GridSave.get_state(grid) if grid else {}

func take_saved_cubes() -> Dictionary:
	var state := saved_cubes
	saved_cubes = {}
	return state

func delete_save() -> void:
	saved_cubes = {}
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
