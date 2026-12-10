extends Control
class_name GalaxyScreen
#the galaxy between runs: the faction perk tree, Continue, and the black hole at its center,
#which opens the Black Hole panel (Collapse, Radiation and cap raises)

@onready var black_hole_button: Button = $BlackHoleButton
@onready var continue_button: Button = $ContinueButton
@onready var info_label: Label = $InfoLabel
@onready var black_hole_panel: BlackHolePanel = $BlackHolePanel

func _ready() -> void:
	hide()
	black_hole_button.pressed.connect(black_hole_panel.open)
	continue_button.pressed.connect(_on_continue_pressed)
	GameState.core_shards_changed.connect(refresh.unbind(1))
	GameState.radiation_changed.connect(refresh.unbind(1))
	GameState.run_completed.connect(refresh.unbind(1))
	GameState.collapsed.connect(hide)
	refresh()

func open() -> void:
	black_hole_panel.hide()
	refresh()
	show()

func refresh() -> void:
	#one line, so the perk tree can use the rest of the screen
	info_label.text = "Core Shards: %d      %s: %d   (lifetime bonus +%d%%)" % [
		GameState.core_shards, GameState.COLLAPSE_CURRENCY_NAME, GameState.radiation,
		GameState.get_lifetime_bonus_percent()]
	#the black hole hints when a Collapse is ready
	black_hole_button.tooltip_text = "The Black Hole: Collapse is ready" if GameState.can_collapse() else "The Black Hole"

func _on_continue_pressed() -> void:
	hide()
	GameState.start_next_run()
