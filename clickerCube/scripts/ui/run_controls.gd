extends HBoxContainer

@export var grid: CubeGrid
@export var galaxy_screen: GalaxyScreen
@export var achievements_panel: AchievementsPanel
@export var auto_continue_delay: float = 1.5

@onready var achievements_button: Button = $AchievementsButton
@onready var restart_button: Button = $RestartButton
@onready var abandon_button: Button = $AbandonButton
@onready var auto_continue: CheckBox = $AutoContinue
@onready var confirm_restart: ConfirmationDialog = $ConfirmRestart
@onready var confirm_abandon: ConfirmationDialog = $ConfirmAbandon

func _ready() -> void:
	achievements_button.pressed.connect(achievements_panel.open)
	restart_button.pressed.connect(confirm_restart.popup_centered)
	abandon_button.pressed.connect(confirm_abandon.popup_centered)
	confirm_restart.confirmed.connect(grid.restart_grid)
	confirm_abandon.confirmed.connect(_on_abandon_confirmed)
	auto_continue.toggled.connect(_on_auto_continue_toggled)
	GameState.run_completed.connect(_on_run_completed.unbind(1))
	GameState.run_started.connect(refresh)
	refresh()

func refresh() -> void:
	restart_button.disabled = GameState.run_waiting
	abandon_button.disabled = GameState.run_waiting

func _on_abandon_confirmed() -> void:
	Achievements.note_abandon(grid.get_exposed_core() != null)
	grid.abandon_run()
	galaxy_screen.open()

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
