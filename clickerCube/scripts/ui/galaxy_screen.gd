extends Control
class_name GalaxyScreen
#the galaxy between runs: the faction perk tree, Continue, and the black hole at its center,
#which opens the Black Hole panel (Collapse, Radiation and cap raises). After run 1, Continue offers three
#black holes to choose from. Each faction's Core Shards show in its column header

@onready var black_hole_button: Button = $BlackHoleButton
@onready var continue_button: Button = $ContinueButton
@onready var info_label: Label = $InfoLabel
@onready var black_hole_panel: BlackHolePanel = $BlackHolePanel
@onready var black_hole_choice: BlackHoleChoice = $BlackHoleChoice

func _ready() -> void:
	hide()
	black_hole_button.pressed.connect(black_hole_panel.open)
	continue_button.pressed.connect(_on_continue_pressed)
	black_hole_choice.picked.connect(start_run)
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
	info_label.text = "%s: %d   (lifetime bonus +%d%%)" % [
		GameState.COLLAPSE_CURRENCY_NAME, GameState.radiation, GameState.get_lifetime_bonus_percent()]
	#the black hole hints when a Collapse is ready
	black_hole_button.tooltip_text = "The Black Hole: Collapse is ready" if GameState.can_collapse() else "The Black Hole"

func _on_continue_pressed() -> void:
	if CoreShards.has_choice():
		black_hole_choice.open()
	else:
		start_run(-1)

func start_run(lean: int) -> void:
	hide()
	GameState.start_next_run(lean)
