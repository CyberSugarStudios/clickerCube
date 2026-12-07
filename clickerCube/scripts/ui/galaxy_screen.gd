extends Control
class_name GalaxyScreen

@onready var choices: VBoxContainer = $Choices
@onready var black_hole_button: Button = $BlackHoleButton
@onready var continue_button: Button = $Choices/ContinueButton
@onready var collapse_button: Button = $Choices/CollapseButton
@onready var info_label: Label = $InfoLabel
@onready var confirm_collapse: ConfirmationDialog = $ConfirmCollapse
@onready var collapse_text: Label = $ConfirmCollapse/Content/CollapseText
@onready var reliquary_row: HBoxContainer = $ConfirmCollapse/Content/ReliquaryRow
@onready var reliquary_choice: OptionButton = $ConfirmCollapse/Content/ReliquaryRow/ReliquaryChoice

func _ready() -> void:
	hide()
	#the dialog's own text would sit on top of the Content node, so CollapseText is used instead
	confirm_collapse.dialog_text = ""
	black_hole_button.pressed.connect(_on_black_hole_pressed)
	continue_button.pressed.connect(_on_continue_pressed)
	collapse_button.pressed.connect(_on_collapse_pressed)
	confirm_collapse.confirmed.connect(_on_collapse_confirmed)
	GameState.core_shards_changed.connect(refresh.unbind(1))
	GameState.radiation_changed.connect(refresh.unbind(1))
	GameState.run_completed.connect(refresh.unbind(1))
	GameState.skills_changed.connect(refresh)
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
		collapse_button.disabled = false
		collapse_button.text = "Collapse (+%d %s)" % [GameState.get_collapse_reward(), currency]
	else:
		collapse_button.disabled = true
		collapse_button.text = "Collapse (reach run %d)" % GameState.COLLAPSE_MIN_RUN

#region - COLLAPSE DIALOG
func _on_collapse_pressed() -> void:
	#filled in as it opens, so it always matches what you own right now
	collapse_text.text = get_collapse_text()
	fill_reliquary_choices()
	confirm_collapse.reset_size()
	confirm_collapse.popup_centered()

func get_collapse_text() -> String:
	var currency := GameState.COLLAPSE_CURRENCY_NAME
	var text := "Collapse into the black hole?\n\nYou gain %d %s and a permanent +1%% damage and credits.\nCredits, upgrades, Core Shards, Militant and Economic perks and your run all reset to the first cube." % [
		GameState.get_collapse_reward(), currency]
	var kept := get_kept_lines()
	if not kept.is_empty():
		text += "\n\nYou keep:\n- " + "\n- ".join(kept)
	return text

func get_kept_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	var perk_names := PackedStringArray()
	for skill in GameState.get_kept_perks():
		perk_names.append(skill.display_name)
	if not perk_names.is_empty():
		lines.append(", ".join(perk_names))
	if GameState.has_skill(GameState.FAITHFUL_DRONES_SKILL):
		lines.append("Clicker Drones (Faithful Drones)")
	if GameState.has_skill(GameState.ETERNAL_SWARM_SKILL):
		var bought := GameState.get_level(GameState.BUY_DRONE_UPGRADE)
		if bought > 0:
			lines.append("%d bought drones (Eternal Swarm)" % bought)
	if GameState.has_skill(GameState.TITHE_SKILL):
		lines.append("%s credits (Tithe)" % NumFormat.short(GameState.get_tithe_credits()))
	return lines

func fill_reliquary_choices() -> void:
	#only shown when you own Reliquary and have a tier 1-2 Militant or Economic perk it can keep
	reliquary_choice.clear()
	var options := GameState.get_reliquary_options()
	reliquary_row.visible = not options.is_empty()
	for skill in options:
		reliquary_choice.add_item(skill.display_name)
		reliquary_choice.set_item_metadata(reliquary_choice.item_count - 1, skill.id)

func get_reliquary_pick() -> StringName:
	if not reliquary_row.visible or reliquary_choice.selected < 0:
		return &""
	return reliquary_choice.get_item_metadata(reliquary_choice.selected)

func _on_collapse_confirmed() -> void:
	hide()
	GameState.collapse(get_reliquary_pick())
#endregion

func _on_black_hole_pressed() -> void:
	choices.visible = not choices.visible

func _on_continue_pressed() -> void:
	hide()
	GameState.start_next_run()
