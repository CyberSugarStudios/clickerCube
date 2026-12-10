extends Control
class_name BlackHolePanel
#opened from the black hole at the galaxy's center: Collapse with a reward preview,
#Radiation, the lifetime bonus, and Radiation upgrades. Big Bang and Trials come later.

#region - EXPORTS
##shop upgrades whose caps Radiation can raise, in the order they're listed
@export var raise_cap_upgrades: Array[UpgradeData] = []
##one is picked at random each time the panel opens
@export var whispers: Array[String] = [
	"It remembers everything that falls in.",
	"Something on the other side is counting.",
	"The light bends toward a voice you can't hear.",
	"Nothing leaves. It only waits.",
]
@export var fade_in_time: float = 0.25
@export var cap_label_width: float = 190.0
@export var raise_button_width: float = 190.0
#endregion

#region - ONREADY
@onready var dim: ColorRect = $Dim
@onready var whisper_label: Label = %WhisperLabel
@onready var radiation_label: Label = %RadiationLabel
@onready var bonus_label: Label = %BonusLabel
@onready var collapse_label: Label = %CollapseLabel
@onready var collapse_button: Button = %CollapseButton
@onready var caps_list: VBoxContainer = %CapsList
@onready var close_button: Button = %CloseButton
@onready var confirm_collapse: ConfirmationDialog = $ConfirmCollapse
@onready var collapse_text: Label = $ConfirmCollapse/Content/CollapseText
@onready var reliquary_row: HBoxContainer = $ConfirmCollapse/Content/ReliquaryRow
@onready var reliquary_choice: OptionButton = $ConfirmCollapse/Content/ReliquaryRow/ReliquaryChoice
@onready var reliquary_row_2: HBoxContainer = $ConfirmCollapse/Content/ReliquaryRow2
@onready var reliquary_choice_2: OptionButton = $ConfirmCollapse/Content/ReliquaryRow2/ReliquaryChoice2
#endregion

#region - VARS
var cap_labels: Dictionary[UpgradeData, Label] = {}
var raise_buttons: Dictionary[UpgradeData, Button] = {}
var fade_tween: Tween
#endregion

func _ready() -> void:
	hide()
	#the dialog's own text would sit on top of the Content node, so CollapseText is used instead
	confirm_collapse.dialog_text = ""
	dim.gui_input.connect(_on_dim_input)
	close_button.pressed.connect(close)
	collapse_button.pressed.connect(_on_collapse_pressed)
	confirm_collapse.confirmed.connect(_on_collapse_confirmed)
	reliquary_choice.item_selected.connect(_on_reliquary_selected.bind(reliquary_choice))
	reliquary_choice_2.item_selected.connect(_on_reliquary_selected.bind(reliquary_choice_2))
	GameState.radiation_changed.connect(refresh.unbind(1))
	GameState.upgrades_changed.connect(refresh)
	GameState.run_completed.connect(refresh.unbind(1))
	build_cap_rows()
	refresh()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

#region - OPEN & CLOSE
func open() -> void:
	if not whispers.is_empty():
		whisper_label.text = whispers.pick_random()
	refresh()
	show()
	if fade_tween:
		fade_tween.kill()
	modulate.a = 0.0
	fade_tween = create_tween()
	fade_tween.tween_property(self, "modulate:a", 1.0, fade_in_time)

func close() -> void:
	hide()

func _on_dim_input(event: InputEvent) -> void:
	#clicking the dark area around the panel closes it
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close()
#endregion

#region - REFRESH
func refresh() -> void:
	var currency := GameState.COLLAPSE_CURRENCY_NAME
	var bonus := GameState.get_lifetime_bonus_percent()
	radiation_label.text = "%s: %d   (lifetime: %d)" % [currency, GameState.radiation, GameState.lifetime_radiation]
	bonus_label.text = "Lifetime bonus: +%d%% damage, +%d%% credits, %d%% offline efficiency" % [
		bonus, bonus, roundi(GameState.get_offline_efficiency() * 100.0)]
	refresh_collapse()
	refresh_cap_rows()

func refresh_collapse() -> void:
	var currency := GameState.COLLAPSE_CURRENCY_NAME
	collapse_button.disabled = not GameState.can_collapse()
	if GameState.can_collapse():
		var reward := GameState.get_collapse_reward()
		collapse_label.text = "Collapse now for +%d %s. Lifetime bonus goes from +%d%% to +%d%%." % [
			reward, currency, GameState.get_lifetime_bonus_percent(), GameState.get_lifetime_bonus_percent(reward)]
	elif GameState.run_number < GameState.COLLAPSE_MIN_RUN:
		collapse_label.text = "Collapse opens after run %d. You're on run %d." % [
			GameState.COLLAPSE_MIN_RUN, GameState.run_number]
	else:
		collapse_label.text = "Finish this run to Collapse."
#endregion

#region - RAISE CAPS
func build_cap_rows() -> void:
	for upgrade in raise_cap_upgrades:
		if upgrade == null:
			continue
		if upgrade.get_raise_count() == 0:
			#a listed upgrade without Cap Stages is a data mistake, so say so instead of quietly hiding its row
			push_warning("%s is in Raise Caps but has no Cap Stages. Check its Level Caps in the Inspector." % upgrade.display_name)
			continue
		var row := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = upgrade.display_name
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_label := Label.new()
		cap_label.custom_minimum_size.x = cap_label_width
		var raise_button := Button.new()
		raise_button.custom_minimum_size.x = raise_button_width
		raise_button.pressed.connect(_on_raise_pressed.bind(upgrade))
		row.add_child(name_label)
		row.add_child(cap_label)
		row.add_child(raise_button)
		caps_list.add_child(row)
		cap_labels[upgrade] = cap_label
		raise_buttons[upgrade] = raise_button

func refresh_cap_rows() -> void:
	for upgrade in raise_buttons:
		var raises := GameState.get_cap_raises(upgrade)
		var cap_label := cap_labels[upgrade]
		var raise_button := raise_buttons[upgrade]
		if GameState.is_cap_fully_raised(upgrade):
			cap_label.text = "Max %s" % upgrade.get_cap_label(raises)
			raise_button.text = "Fully raised"
			raise_button.disabled = true
		else:
			cap_label.text = "Max %s (next %s)" % [upgrade.get_cap_label(raises), upgrade.get_cap_label(raises + 1)]
			raise_button.text = "Raise: %d Radiation" % GameState.get_cap_raise_cost(upgrade)
			raise_button.disabled = not GameState.can_raise_cap(upgrade)

func _on_raise_pressed(upgrade: UpgradeData) -> void:
	GameState.try_raise_cap(upgrade)
#endregion

#region - COLLAPSE DIALOG
func _on_collapse_pressed() -> void:
	#filled in as it opens, so it always matches what you own right now
	collapse_text.text = get_collapse_text()
	fill_reliquary_choices()
	confirm_collapse.reset_size()
	confirm_collapse.popup_centered()

func get_collapse_text() -> String:
	var currency := GameState.COLLAPSE_CURRENCY_NAME
	var reward := GameState.get_collapse_reward()
	var text := "Collapse into the black hole?\n\nYou gain %d %s, and +%d%% damage, credits and offline efficiency for good.\nCredits, upgrades, Core Shards, Militant and Economic perks and your run all reset to the first cube.\nRadiation and cap raises stay." % [
		reward, currency, reward]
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
	var kept_drones := GameState.get_kept_drone_count()
	if kept_drones > 0:
		var swarm: SkillNodeData = GameState.CRUSADING_SWARM_SKILL
		if GameState.has_skill(GameState.ETERNAL_SWARM_SKILL):
			swarm = GameState.ETERNAL_SWARM_SKILL
		lines.append("%d of %d bought drones (%s)" % [
			kept_drones, GameState.get_level(GameState.BUY_DRONE_UPGRADE), swarm.display_name])
	if GameState.get_tithe_credits() > 0.0:
		var tithe: SkillNodeData = GameState.TITHE_SKILL
		if GameState.has_skill(GameState.TITHE_II_SKILL):
			tithe = GameState.TITHE_II_SKILL
		lines.append("%s credits (%s)" % [NumFormat.short(GameState.get_tithe_credits()), tithe.display_name])
	return lines

func fill_reliquary_choices() -> void:
	#shown when you own Reliquary and have a low-tier Militant or Economic perk it can keep;
	#Reliquary II adds a second row when there are two or more to choose from
	var options := GameState.get_reliquary_options()
	for choice: OptionButton in [reliquary_choice, reliquary_choice_2]:
		choice.clear()
		for skill in options:
			choice.add_item(skill.display_name)
			choice.set_item_metadata(choice.item_count - 1, skill.id)
	reliquary_row.visible = not options.is_empty()
	reliquary_row_2.visible = GameState.get_reliquary_pick_count() >= 2 and options.size() >= 2
	if reliquary_row_2.visible:
		reliquary_choice_2.select(1)

func _on_reliquary_selected(_index: int, changed: OptionButton) -> void:
	#both rows can't keep the same perk, so the other row moves on to the next one
	if not reliquary_row_2.visible or reliquary_choice.selected != reliquary_choice_2.selected:
		return
	var other := reliquary_choice_2 if changed == reliquary_choice else reliquary_choice
	other.select((other.selected + 1) % other.item_count)

func get_reliquary_picks() -> Array[StringName]:
	var picks: Array[StringName] = []
	add_reliquary_pick(picks, reliquary_row, reliquary_choice)
	add_reliquary_pick(picks, reliquary_row_2, reliquary_choice_2)
	return picks

func add_reliquary_pick(picks: Array[StringName], row: HBoxContainer, choice: OptionButton) -> void:
	if row.visible and choice.selected >= 0:
		picks.append(choice.get_item_metadata(choice.selected))

func _on_collapse_confirmed() -> void:
	hide()
	GameState.collapse(get_reliquary_picks())
#endregion
