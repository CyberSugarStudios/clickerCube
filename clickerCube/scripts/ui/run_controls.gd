extends HBoxContainer

@export var grid: CubeGrid
@export var galaxy_screen: GalaxyScreen
@export var auto_continue_delay: float = 1.5

@onready var restart_button: Button = $RestartButton
@onready var auto_continue: CheckBox = $AutoContinue
@onready var confirm_restart: ConfirmationDialog = $ConfirmRestart

func _ready() -> void:
	restart_button.pressed.connect(confirm_restart.popup_centered)
	confirm_restart.confirmed.connect(grid.restart_grid)
	auto_continue.toggled.connect(_on_auto_continue_toggled)
	GameState.run_completed.connect(_on_run_completed.unbind(1))
	GameState.run_started.connect(refresh)
	refresh()

func refresh() -> void:
	restart_button.disabled = GameState.run_waiting

func _on_run_completed() -> void:
	refresh()
	try_auto_continue()

func _on_auto_continue_toggled(enabled: bool) -> void:
	if enabled:
		try_auto_continue()

func try_auto_continue() -> void:
	if not auto_continue.button_pressed or not GameState.run_waiting:
		return
	await get_tree().create_timer(auto_continue_delay).timeout
	if auto_continue.button_pressed and GameState.run_waiting and not galaxy_screen.visible:
		GameState.start_next_run()
