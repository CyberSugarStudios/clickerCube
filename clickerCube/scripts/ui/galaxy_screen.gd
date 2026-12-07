extends Control
class_name GalaxyScreen

@onready var choices: VBoxContainer = $Choices
@onready var black_hole_button: Button = $BlackHoleButton
@onready var continue_button: Button = $Choices/ContinueButton
@onready var collapse_button: Button = $Choices/CollapseButton
@onready var info_label: Label = $InfoLabel
@onready var confirm_collapse: ConfirmationDialog = $ConfirmCollapse

func _ready() -> void:
	hide()
	black_hole_button.pressed.connect(_on_black_hole_pressed)
	continue_button.pressed.connect(_on_continue_pressed)
	collapse_button.pressed.connect(confirm_collapse.popup_centered)
	confirm_collapse.confirmed.connect(_on_collapse_confirmed)
	GameState.core_shards_changed.connect(refresh.unbind(1))
	GameState.radiation_changed.connect(refresh.unbind(1))
	GameState.run_completed.connect(refresh.unbind(1))
	refresh()

func open() -> void:
	choices.hide()
	refresh()
	show()

func refresh() -> void:
	var currency := GameState.COLLAPSE_CURRENCY_NAME
	var bonus_percent := roundi(GameState.COLLAPSE_BONUS_PER * GameState.collapse_count * 100.0)
	var offline_percent := roundi(GameState.get_offline_efficiency() * 100.0)
	info_label.text = "Core Shards: %d\n%s: %d\nCollapses: %d  (+%d%% damage & credits, %d%% offline efficiency)" % [
		GameState.core_shards, currency, GameState.radiation,
		GameState.collapse_count, bonus_percent, offline_percent]

	if GameState.can_collapse():
		var reward := GameState.get_collapse_reward()
		collapse_button.disabled = false
		collapse_button.text = "Collapse (+%d %s)" % [reward, currency]
		confirm_collapse.dialog_text = "Collapse into the black hole?\n\nYou gain %d %s and a permanent +1%% damage and credits.\nCredits, upgrades, Core Shards, skills and your run all reset to the first cube." % [reward, currency]
	else:
		collapse_button.disabled = true
		collapse_button.text = "Collapse (reach run %d)" % GameState.COLLAPSE_MIN_RUN

func _on_black_hole_pressed() -> void:
	choices.visible = not choices.visible

func _on_continue_pressed() -> void:
	hide()
	GameState.start_next_run()

func _on_collapse_confirmed() -> void:
	hide()
	GameState.collapse()
