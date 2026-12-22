extends Control
class_name BlackHolePanel
#opened from the black hole at the galaxy's center: Collapse with a reward preview,
#Radiation, the lifetime bonus, what Radiation buys (cap raises and Radiation perks), the Big Bang, and the Cosmic
#Perks its Dark Matter buys. Trials come later.

##Big Bang was confirmed: the galaxy screen plays it (GalaxyScreen.play_big_bang)
signal big_bang_confirmed
##the Cosmic Perks button was pressed: the galaxy screen opens its panel over this one
signal cosmic_perks_requested

#region - EXPORTS
##shop upgrades whose caps Radiation can raise, in the order they're listed
@export var raise_cap_upgrades: Array[UpgradeData] = []
@export var fade_in_time: float = 0.25
##the Raise and Buy buttons in the Raise Caps and Radiation Perks lists
@export var row_button_width: float = 200.0
##the second line of each row, which says what it does
@export var row_detail_color: Color = Color(0.72, 0.66, 0.86)
##the Collapse dialog's text wraps at this width
@export var collapse_text_width: float = 720.0
##room for the Collapse dialog's title bar, buttons and a gap at the screen edges;
##past that, its text scrolls instead of pushing the dialog off the screen
@export var collapse_dialog_margin: float = 170.0
@export var reliquary_label_width: float = 220.0
#endregion

#region - ONREADY
@onready var dim: ColorRect = $Dim
@onready var radiation_label: Label = %RadiationLabel
@onready var bonus_label: Label = %BonusLabel
@onready var collapse_label: Label = %CollapseLabel
@onready var collapse_button: Button = %CollapseButton
@onready var caps_list: VBoxContainer = %CapsList
@onready var perks_list: VBoxContainer = %PerksList
@onready var close_button: Button = %CloseButton
@onready var big_bang_button: Button = %BigBangButton
@onready var cosmic_perks_button: Button = %CosmicPerksButton
@onready var confirm_big_bang: ConfirmationDialog = $ConfirmBigBang
@onready var confirm_collapse: ConfirmationDialog = $ConfirmCollapse
@onready var collapse_scroll: ScrollContainer = $ConfirmCollapse/Content
@onready var collapse_layout: VBoxContainer = $ConfirmCollapse/Content/Layout
@onready var collapse_text: Label = $ConfirmCollapse/Content/Layout/CollapseText
@onready var reliquary_rows: VBoxContainer = $ConfirmCollapse/Content/Layout/ReliquaryRows
#endregion

#region - VARS
var cap_details: Dictionary[UpgradeData, Label] = {}
var raise_buttons: Dictionary[UpgradeData, Button] = {}
var perk_names: Dictionary[RadiationPerkData, Label] = {}
var perk_details: Dictionary[RadiationPerkData, Label] = {}
var perk_buttons: Dictionary[RadiationPerkData, Button] = {}
var fade_tween: Tween
#one choice per Reliquary you own, by Reliquary (0 is Reliquary I), filled each time the Collapse dialog opens
var reliquary_choices: Dictionary[int, OptionButton] = {}
#Embassy and Cycle Memory (Cosmic Perks): their rows in the Collapse dialog, when you own them
var embassy_choice: OptionButton
var memory_choice: OptionButton
#Auto-Collapse (a Cosmic Perk): its target, beside the Collapse button
var auto_collapse_box: SpinBox
#endregion

func _ready() -> void:
	hide()
	#the dialog's own text would sit on top of the Content node, so CollapseText is used instead
	confirm_collapse.dialog_text = ""
	collapse_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	collapse_text.custom_minimum_size.x = collapse_text_width
	dim.gui_input.connect(_on_dim_input)
	close_button.pressed.connect(close)
	collapse_button.pressed.connect(_on_collapse_pressed)
	big_bang_button.pressed.connect(_on_big_bang_pressed)
	cosmic_perks_button.pressed.connect(cosmic_perks_requested.emit)
	CosmicPerks.changed.connect(refresh_cosmic_button)
	confirm_big_bang.confirmed.connect(_on_big_bang_confirmed)
	confirm_collapse.confirmed.connect(_on_collapse_confirmed)
	#Cold Feet
	confirm_collapse.canceled.connect(Achievements.add.bind(Achievements.COLLAPSE_CANCELS, 1.0))
	confirm_collapse.canceled.connect(_on_collapse_canceled)
	GameState.radiation_changed.connect(refresh.unbind(1))
	GameState.upgrades_changed.connect(refresh)
	GameState.run_completed.connect(refresh.unbind(1))
	GameState.core_shards_changed.connect(refresh.unbind(1))
	GameState.collapsed.connect(refresh)
	build_cap_rows()
	build_perk_rows()
	add_auto_collapse_box()
	refresh()
	refresh_cosmic_button()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

#region - OPEN & CLOSE
func open() -> void:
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
	refresh_perk_rows()

func refresh_collapse() -> void:
	var currency := GameState.COLLAPSE_CURRENCY_NAME
	collapse_button.disabled = not Prestige.can_collapse()
	if Prestige.can_collapse():
		var reward := Prestige.get_collapse_reward()
		collapse_label.text = "Collapse now for +%d %s. Lifetime bonus goes from +%d%% to +%d%%." % [
			reward, currency, GameState.get_lifetime_bonus_percent(), GameState.get_lifetime_bonus_percent(reward)]
	elif GameState.run_number < GameState.COLLAPSE_MIN_RUN:
		var next_run := CoreShards.get_next_run() if GameState.run_waiting else GameState.run_number
		collapse_label.text = "Collapse opens after run %d. Your next run is run %d." % [GameState.COLLAPSE_MIN_RUN, next_run]
	else:
		collapse_label.text = "Finish this run to Collapse."
#endregion

#region - ROWS
func make_row(list: VBoxContainer, title: String) -> Array:
	#a two-line row: the name and a button on top, what it does underneath. Returns [name, detail, button]
	var name_label := Label.new()
	name_label.text = title
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var button := Button.new()
	button.custom_minimum_size.x = row_button_width
	var top := HBoxContainer.new()
	top.add_child(name_label)
	top.add_child(button)
	var detail := Label.new()
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_color_override(&"font_color", row_detail_color)
	var row := VBoxContainer.new()
	row.add_theme_constant_override(&"separation", 2)
	row.add_child(top)
	row.add_child(detail)
	list.add_child(row)
	return [name_label, detail, button]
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
		var parts := make_row(caps_list, upgrade.display_name)
		var raise_button: Button = parts[2]
		raise_button.pressed.connect(_on_raise_pressed.bind(upgrade))
		cap_details[upgrade] = parts[1]
		raise_buttons[upgrade] = raise_button

func refresh_cap_rows() -> void:
	for upgrade in raise_buttons:
		var raises := GameState.get_cap_raises(upgrade)
		var detail := cap_details[upgrade]
		var raise_button := raise_buttons[upgrade]
		if GameState.is_cap_fully_raised(upgrade):
			detail.text = "Max %s" % upgrade.get_cap_label(raises)
			raise_button.text = "Fully raised"
			raise_button.disabled = true
		else:
			detail.text = "Max %s, next %s" % [upgrade.get_cap_label(raises), upgrade.get_cap_label(raises + 1)]
			raise_button.text = "Raise: %d Radiation" % GameState.get_cap_raise_cost(upgrade)
			raise_button.disabled = not GameState.can_raise_cap(upgrade)

func _on_raise_pressed(upgrade: UpgradeData) -> void:
	GameState.try_raise_cap(upgrade)
#endregion

#region - RADIATION PERKS
func build_perk_rows() -> void:
	for perk in GameState.RADIATION_PERKS:
		var parts := make_row(perks_list, perk.display_name)
		var buy_button: Button = parts[2]
		buy_button.pressed.connect(_on_perk_pressed.bind(perk))
		perk_names[perk] = parts[0]
		perk_details[perk] = parts[1]
		perk_buttons[perk] = buy_button

func refresh_perk_rows() -> void:
	for perk in perk_buttons:
		var level := GameState.get_radiation_perk_level(perk)
		var buy_button := perk_buttons[perk]
		perk_names[perk].text = perk.get_level_name(level)
		var lines: PackedStringArray = []
		if level > 0:
			lines.append("Now: " + perk.get_effect(level))
		if perk.is_maxed(level):
			buy_button.text = "Maxed"
			buy_button.disabled = true
		else:
			lines.append(("Next: " if level > 0 else "") + perk.get_effect(level + 1))
			buy_button.text = "Buy: %d Radiation" % perk.get_next_cost(level)
			buy_button.disabled = not GameState.can_buy_radiation_perk(perk)
		if perk == GameState.DORMANT_SHARDS_PERK and level > 0:
			lines.append(get_dormant_line())
		perk_details[perk].text = "\n".join(lines)

func get_dormant_line() -> String:
	#what your unspent shards give right now
	return "Your shards: +%d%% damage, +%d%% credits, +%d%% credits kept" % [
		roundi(GameState.get_dormant_bonus(CoreShards.Kind.RED) * 100.0),
		roundi(GameState.get_dormant_bonus(CoreShards.Kind.YELLOW) * 100.0),
		roundi(GameState.get_dormant_bonus(CoreShards.Kind.PURPLE) * 100.0)]

func _on_perk_pressed(perk: RadiationPerkData) -> void:
	GameState.try_buy_radiation_perk(perk)
#endregion

#region - COLLAPSE DIALOG
func _on_collapse_pressed() -> void:
	#filled in as it opens, so it always matches what you own right now
	collapse_text.text = get_collapse_text()
	fill_reliquary_choices()
	fit_collapse_dialog()
	confirm_collapse.reset_size()
	confirm_collapse.popup_centered()

func fit_collapse_dialog() -> void:
	#measure the wrapped text at its real width, then let the dialog grow only as tall as the screen allows
	collapse_text.size = Vector2(collapse_text_width, collapse_text.size.y)
	collapse_text.update_minimum_size()
	var content_height := collapse_layout.get_combined_minimum_size().y
	var max_height := get_viewport_rect().size.y - collapse_dialog_margin
	collapse_scroll.custom_minimum_size.y = clampf(content_height, 0.0, max_height)
	collapse_scroll.scroll_vertical = 0

func get_collapse_text() -> String:
	var currency := GameState.COLLAPSE_CURRENCY_NAME
	var reward := Prestige.get_collapse_reward()
	var text := "Collapse into the black hole?\n\nYou gain %d %s, and +%d%% damage, credits and offline efficiency for good.\nCredits, upgrades, Core Shards, Militant and Economic perks and your run all reset to the first cube.\nRadiation and cap raises stay, and you can spend Radiation before you Continue." % [
		reward, currency, reward]
	var kept := get_kept_lines()
	if not kept.is_empty():
		text += "\n\nYou keep:\n- " + "\n- ".join(kept)
	return text

func get_kept_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	var kept_names := PackedStringArray()
	for skill in Prestige.get_kept_perks():
		kept_names.append(skill.get_rank_name(GameState.get_skill_rank(skill)))
	if not kept_names.is_empty():
		lines.append(", ".join(kept_names))
	if GameState.has_skill(GameState.FAITHFUL_DRONES_SKILL):
		lines.append("Clicker Drones (Faithful Drones)")
	if GameState.has_skill(GameState.PILGRIMAGE_SKILL):
		lines.append("You start on run %d (Pilgrimage)" % GameState.PILGRIMAGE_START_RUN)
	var kept_drones := Drones.get_kept_total()
	if kept_drones > 0:
		var swarm: SkillNodeData = GameState.CRUSADING_SWARM_SKILL
		if GameState.has_skill(GameState.ETERNAL_SWARM_SKILL):
			swarm = GameState.ETERNAL_SWARM_SKILL
		lines.append("%d of %d bought drones (%s)" % [
			kept_drones, Drones.get_bought_total(), swarm.display_name])
	if Prestige.get_kept_credits() > 0.0:
		var sources := PackedStringArray()
		var coffers_rank := GameState.get_skill_rank(GameState.COFFERS_SKILL)
		if coffers_rank > 0:
			sources.append(GameState.COFFERS_SKILL.get_rank_name(coffers_rank))
		if GameState.get_dormant_bonus(CoreShards.Kind.PURPLE) > 0.0:
			sources.append(GameState.DORMANT_SHARDS_PERK.display_name)
		lines.append("%s credits, %d%% of yours (%s)" % [NumFormat.short(Prestige.get_kept_credits()),
			roundi(Prestige.get_kept_credit_fraction() * 100.0), ", ".join(sources)])
	return lines

func fill_reliquary_choices() -> void:
	#one row per Reliquary you own; its list is filled by refresh_reliquary_options
	for row in reliquary_rows.get_children():
		#removed right away, so the dialog sizes itself without the old rows
		reliquary_rows.remove_child(row)
		row.queue_free()
	reliquary_choices.clear()
	for i in GameState.RELIQUARY_SKILLS.size():
		if not GameState.has_skill(GameState.RELIQUARY_SKILLS[i]):
			continue
		var tiers := GameState.RELIQUARY_TIERS[i]
		var choice := OptionButton.new()
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.item_selected.connect(_on_reliquary_selected.bind(i))
		var label := Label.new()
		label.custom_minimum_size.x = reliquary_label_width
		label.text = "%s keeps (tier %d-%d):" % [GameState.RELIQUARY_SKILLS[i].display_name, tiers.x, tiers.y]
		var row := HBoxContainer.new()
		row.add_child(label)
		row.add_child(choice)
		reliquary_rows.add_child(row)
		reliquary_choices[i] = choice
	embassy_choice = null
	memory_choice = null
	if not Prestige.get_embassy_options(Prestige.get_base_kept_ids()).is_empty():
		embassy_choice = add_choice_row("%s keeps (any tier):" % CosmicPerks.get_perk(CosmicPerks.EMBASSY).display_name)
	if not Prestige.get_memory_options().is_empty():
		memory_choice = add_choice_row("%s keeps:" % CosmicPerks.get_perk(CosmicPerks.CYCLE_MEMORY).display_name)
		fill_memory_options()
	refresh_reliquary_options(0)

func add_choice_row(label_text: String) -> OptionButton:
	var choice := OptionButton.new()
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.item_selected.connect(_on_cosmic_choice_selected.unbind(1))
	var label := Label.new()
	label.custom_minimum_size.x = reliquary_label_width
	label.text = label_text
	var row := HBoxContainer.new()
	row.add_child(label)
	row.add_child(choice)
	reliquary_rows.add_child(row)
	return choice

func fill_memory_options() -> void:
	#Cycle Memory: every upgrade with levels, showing what it would keep
	memory_choice.clear()
	for upgrade in Prestige.get_memory_options():
		memory_choice.add_item("%s (level %d)" % [upgrade.display_name, GameState.get_level(upgrade)])
		memory_choice.set_item_metadata(memory_choice.item_count - 1, upgrade.id)
	select_id(memory_choice, CosmicPerks.memory_pick)

func refresh_embassy_options(kept: Array[StringName]) -> void:
	#Embassy: any perk you own that nothing above already keeps
	if embassy_choice == null:
		return
	var wanted := get_choice_id(embassy_choice)
	if wanted == &"":
		wanted = CosmicPerks.embassy_pick
	embassy_choice.clear()
	for skill in Prestige.get_embassy_options(kept):
		embassy_choice.add_item(skill.get_rank_name(GameState.get_skill_rank(skill)))
		embassy_choice.set_item_metadata(embassy_choice.item_count - 1, skill.id)
	embassy_choice.disabled = embassy_choice.item_count == 0
	if embassy_choice.item_count == 0:
		embassy_choice.add_item("Nothing it can keep")
		embassy_choice.set_item_metadata(0, &"")
	select_id(embassy_choice, wanted)

func select_id(choice: OptionButton, id: StringName) -> void:
	for item in choice.item_count:
		if choice.get_item_metadata(item) == id:
			choice.select(item)
			return
	if choice.item_count > 0:
		choice.select(0)

func _on_cosmic_choice_selected() -> void:
	remember_cosmic_picks()

func remember_cosmic_picks() -> void:
	#a pick that isn't showing (its row is gone) stays remembered for when it comes back
	var embassy := get_choice_id(embassy_choice) if embassy_choice else CosmicPerks.embassy_pick
	var memory := get_choice_id(memory_choice) if memory_choice else CosmicPerks.memory_pick
	CosmicPerks.set_collapse_picks(embassy, memory)

func refresh_reliquary_options(first: int) -> void:
	#each Reliquary's list depends on what the ones below it keep, so rebuild from the changed one upward
	var kept := Prestige.get_base_kept_ids()
	for i in reliquary_choices:
		var choice := reliquary_choices[i]
		if i >= first:
			#land on the remembered pick if it's on the list, else on what was showing, else on the first
			#perk no other Reliquary remembers (so a fallback doesn't bump the others off their picks)
			var wanted: Array[StringName] = [get_remembered_pick(i), get_choice_id(choice)]
			choice.clear()
			for skill in Prestige.get_reliquary_options(i, kept):
				choice.add_item(skill.get_rank_name(GameState.get_skill_rank(skill)))
				choice.set_item_metadata(choice.item_count - 1, skill.id)
			choice.disabled = choice.item_count == 0
			if choice.item_count == 0:
				choice.add_item("Nothing it can keep")
				choice.set_item_metadata(0, &"")
			else:
				choice.select(find_item(choice, wanted, i))
		var picked := get_choice_id(choice)
		if picked != &"":
			kept.append(picked)
	refresh_embassy_options(kept)

func find_item(choice: OptionButton, wanted: Array[StringName], reliquary: int) -> int:
	for id in wanted:
		for item in choice.item_count:
			if id != &"" and choice.get_item_metadata(item) == id:
				return item
	for item in choice.item_count:
		if not is_remembered_by_another(choice.get_item_metadata(item), reliquary):
			return item
	return 0

func is_remembered_by_another(id: StringName, reliquary: int) -> bool:
	for i in GameState.reliquary_memory.size():
		if i != reliquary and GameState.reliquary_memory[i] == id:
			return true
	return false

func get_remembered_pick(reliquary: int) -> StringName:
	if reliquary >= GameState.reliquary_memory.size():
		return &""
	return GameState.reliquary_memory[reliquary]

func remember_pick(reliquary: int, id: StringName) -> void:
	#a remembered pick stays until you choose another, even through Collapses where it isn't on the list
	if id == &"":
		return
	if GameState.reliquary_memory.size() <= reliquary:
		GameState.reliquary_memory.resize(reliquary + 1)
	GameState.reliquary_memory[reliquary] = id

func get_choice_id(choice: OptionButton) -> StringName:
	if choice.selected < 0:
		return &""
	var id: Variant = choice.get_item_metadata(choice.selected)
	return id if id is StringName else &""

func _on_reliquary_selected(_index: int, reliquary: int) -> void:
	#only your own choices are remembered, not where a list fell back to because its pick was missing
	remember_pick(reliquary, get_choice_id(reliquary_choices[reliquary]))
	refresh_reliquary_options(reliquary + 1)

func get_reliquary_picks() -> Array[StringName]:
	#one id per Reliquary, lowest first; empty where there's no pick
	var picks: Array[StringName] = []
	picks.resize(GameState.RELIQUARY_SKILLS.size())
	for i in reliquary_choices:
		picks[i] = get_choice_id(reliquary_choices[i])
	return picks

func _on_collapse_canceled() -> void:
	#Second Thoughts (a Cosmic Perk) may have raised the reward
	CosmicPerks.note_collapse_cancel()
	refresh_collapse()

func _on_collapse_confirmed() -> void:
	#the panel stays open, so the new Radiation can be spent before Continue
	var picks := get_reliquary_picks()
	#collapsing with a Reliquary left on its default counts as choosing it, if it had nothing remembered yet
	for i in picks.size():
		if get_remembered_pick(i) == &"":
			remember_pick(i, picks[i])
	remember_cosmic_picks()
	Prestige.collapse(picks)
#endregion

#region - AUTO-COLLAPSE
func add_auto_collapse_box() -> void:
	#beside the Collapse button: Collapse on its own once a finished run's Collapse pays this much (0 is off)
	auto_collapse_box = SpinBox.new()
	auto_collapse_box.min_value = 0.0
	auto_collapse_box.max_value = 1000000000.0
	auto_collapse_box.step = 1.0
	auto_collapse_box.rounded = true
	auto_collapse_box.allow_greater = true
	auto_collapse_box.prefix = "Auto at"
	auto_collapse_box.tooltip_text = ("Auto-Collapse: when a run finishes and a Collapse would pay at least this much %s, "
			+ "Collapse with your last picks. 0 is off.") % GameState.COLLAPSE_CURRENCY_NAME
	auto_collapse_box.value = CosmicPerks.auto_collapse_target
	auto_collapse_box.value_changed.connect(_on_auto_collapse_changed)
	collapse_button.add_sibling(auto_collapse_box)
	auto_collapse_box.visible = CosmicPerks.has(CosmicPerks.AUTO_COLLAPSE)

func _on_auto_collapse_changed(value: float) -> void:
	CosmicPerks.set_auto_collapse_target(roundi(value))
#endregion

#region - BIG BANG
func _on_big_bang_pressed() -> void:
	#filled in as it opens, so it always matches what you have right now
	var collapses := "%d Collapse%s" % [GameState.collapse_count, "" if GameState.collapse_count == 1 else "s"]
	confirm_big_bang.dialog_text = ("Start the universe over from the first run, with a single cube?\n\n"
		+ "Everything resets: credits, Core Shards, every perk, Radiation and its perks, cap raises and your %s.\n\n"
		+ "Only your achievements are kept: %d unlocked, +%s%% credits.\n\n"
		+ "%s") % [collapses, Achievements.get_unlocked_count(), String.num(Achievements.credit_bonus_percent),
		get_dark_matter_line()]
	confirm_big_bang.popup_centered(confirm_big_bang.size)

func get_dark_matter_line() -> String:
	#what the Big Bang pays in Dark Matter, and what it hands back from this universe's Cosmic Perks
	var currency := CosmicPerks.CURRENCY_NAME
	var line := "You'll get %d %s (the square root of the %d %s earned this universe)." % [
		CosmicPerks.get_big_bang_payout(), currency, GameState.lifetime_radiation, GameState.COLLAPSE_CURRENCY_NAME]
	var spent := CosmicPerks.get_spent()
	if spent > 0:
		line += " Your Cosmic Perks end, and the %d %s spent on them comes back." % [spent, currency]
	return line

func refresh_cosmic_button() -> void:
	cosmic_perks_button.text = "Cosmic Perks (%d %s)" % [CosmicPerks.dark_matter, CosmicPerks.CURRENCY_NAME]
	auto_collapse_box.visible = CosmicPerks.has(CosmicPerks.AUTO_COLLAPSE)
	auto_collapse_box.set_value_no_signal(CosmicPerks.auto_collapse_target)

func _on_big_bang_confirmed() -> void:
	close()
	big_bang_confirmed.emit()
#endregion
