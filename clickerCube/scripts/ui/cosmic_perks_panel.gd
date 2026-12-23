extends Control
class_name CosmicPerksPanel
#opened from the Black Hole panel: every Cosmic Perk, grouped like the achievements, with what it does, the
#achievement its next rank needs, and a Buy button. Dark Matter comes from the Big Bang, and everything bought
#lasts until the next one, which refunds it. A perk tied to a secret achievement stays hidden until that unlocks.
#Right after a Big Bang it opens by itself, and closing it starts the new universe's first run

signal closed

#region - EXPORTS
@export var fade_in_time: float = 0.2
@export var group_color: Color = Color(0.78, 0.62, 1.0)
@export var owned_color: Color = Color(0.82, 0.68, 1.0)
@export var locked_color: Color = Color(0.62, 0.6, 0.7)
@export var detail_color: Color = Color(0.72, 0.7, 0.82)
@export var need_met_color: Color = Color(0.55, 0.85, 0.6)
@export var need_locked_color: Color = Color(0.85, 0.55, 0.55)
@export var coming_soon_color: Color = Color(0.5, 0.48, 0.58)
@export var button_width: float = 170.0
@export var group_font_size: int = 20
@export var secret_name: String = "???"
@export var secret_text: String = "Tied to a secret achievement."
#the Close button's text when closing it starts the first run (right after a Big Bang)
@export var launch_text: String = "Start Run 1"
#endregion

#region - ONREADY
@onready var dim: ColorRect = $Dim
@onready var summary_label: Label = %SummaryLabel
@onready var list: VBoxContainer = %List
@onready var scroll: ScrollContainer = %Scroll
@onready var restore_button: Button = %RestoreButton
@onready var close_button: Button = %CloseButton
#endregion

#region - VARS
#each perk's row: its name, what it does, what its next rank needs, and its Buy button
var name_labels: Dictionary[CosmicPerkData, Label] = {}
var detail_labels: Dictionary[CosmicPerkData, Label] = {}
var need_labels: Dictionary[CosmicPerkData, Label] = {}
var buy_buttons: Dictionary[CosmicPerkData, Button] = {}
var fade_tween: Tween
#the Close button's own text (from the scene), for when it isn't starting a run
var close_text: String = ""
#endregion

func _ready() -> void:
	hide()
	dim.gui_input.connect(_on_dim_input)
	close_text = close_button.text
	close_button.pressed.connect(close)
	restore_button.pressed.connect(CosmicPerks.restore_loadout)
	CosmicPerks.changed.connect(refresh)
	Achievements.unlocked.connect(refresh.unbind(1))
	build_rows()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

#region - OPEN & CLOSE
func open(launching: bool = false) -> void:
	#launching: right after a Big Bang, so closing it starts the first run
	close_button.text = launch_text if launching else close_text
	refresh()
	scroll.scroll_vertical = 0
	show()
	if fade_tween:
		fade_tween.kill()
	modulate.a = 0.0
	fade_tween = create_tween()
	fade_tween.tween_property(self, "modulate:a", 1.0, fade_in_time)

func close() -> void:
	hide()
	closed.emit()

func _on_dim_input(event: InputEvent) -> void:
	#clicking the dark area around the panel closes it
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close()
#endregion

#region - ROWS
func build_rows() -> void:
	var last_group := ""
	for perk in CosmicPerks.all_perks:
		if perk.group != last_group:
			last_group = perk.group
			add_group_header(perk.group)
		var row := HBoxContainer.new()
		var words := VBoxContainer.new()
		words.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(words)
		var title := Label.new()
		words.add_child(title)
		var detail := make_wrapped_label(detail_color)
		words.add_child(detail)
		var need := make_wrapped_label(need_locked_color)
		words.add_child(need)
		var buy := Button.new()
		buy.custom_minimum_size.x = button_width
		buy.size_flags_vertical = SIZE_SHRINK_CENTER
		buy.pressed.connect(_on_buy_pressed.bind(perk))
		row.add_child(buy)
		list.add_child(row)
		list.add_child(HSeparator.new())
		name_labels[perk] = title
		detail_labels[perk] = detail
		need_labels[perk] = need
		buy_buttons[perk] = buy

func add_group_header(text: String) -> void:
	var header := Label.new()
	header.text = text
	header.add_theme_font_size_override("font_size", group_font_size)
	header.add_theme_color_override("font_color", group_color)
	list.add_child(header)

func make_wrapped_label(color: Color) -> Label:
	var label := Label.new()
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func refresh() -> void:
	if not is_node_ready():
		return
	var currency := CosmicPerks.CURRENCY_NAME
	summary_label.text = "%s: %d   (%d in perks)" % [currency, CosmicPerks.dark_matter, CosmicPerks.get_spent()]
	summary_label.tooltip_text = ("Each Big Bang pays %s: the square root of the Radiation earned that universe. "
		+ "Perks last until the next Big Bang, which hands back everything spent on them.") % currency
	var loadout_cost := CosmicPerks.get_loadout_cost()
	restore_button.visible = loadout_cost > 0
	restore_button.disabled = not CosmicPerks.can_restore_loadout()
	restore_button.text = "Buy last loadout (%d)" % loadout_cost
	restore_button.tooltip_text = "Buys the perks you had last universe again, as far as your %s goes." % currency
	for perk in CosmicPerks.all_perks:
		refresh_row(perk)

func refresh_row(perk: CosmicPerkData) -> void:
	var rank := CosmicPerks.get_rank(perk.id)
	var top := perk.get_max_rank()
	var title := name_labels[perk]
	var detail := detail_labels[perk]
	var need := need_labels[perk]
	var buy := buy_buttons[perk]
	if is_hidden(perk):
		title.text = secret_name
		title.add_theme_color_override("font_color", locked_color)
		detail.text = secret_text
		need.hide()
		buy.text = "Locked"
		buy.disabled = true
		buy.tooltip_text = ""
		return
	title.text = perk.display_name
	if top > 1:
		title.text += "   (%d / %d)" % [rank, top]
	title.add_theme_color_override("font_color", owned_color if rank > 0 else locked_color)
	detail.text = perk.get_text(maxi(rank, 1))
	if rank > 0 and rank < top:
		detail.text += "\nNext: " + perk.get_text(rank + 1)
	refresh_need(perk, rank, need)
	refresh_buy(perk, rank, buy)

func is_hidden(perk: CosmicPerkData) -> bool:
	#a perk whose first rank needs a secret achievement that isn't unlocked yet
	var first := CosmicPerks.get_rank_achievement(perk, 1)
	return first != null and first.secret and not Achievements.is_unlocked(first)

func refresh_need(perk: CosmicPerkData, rank: int, need: Label) -> void:
	#the achievement the next rank needs, green once it's unlocked
	var next := CosmicPerks.get_rank_achievement(perk, rank + 1)
	need.visible = next != null
	if next == null:
		return
	var met := Achievements.is_unlocked(next)
	need.text = "Needs %s: %s%s" % [next.display_name, next.requirement, " (unlocked)" if met else ""]
	need.add_theme_color_override("font_color", need_met_color if met else need_locked_color)

func refresh_buy(perk: CosmicPerkData, rank: int, buy: Button) -> void:
	buy.tooltip_text = ""
	if not perk.built:
		buy.text = "Coming soon"
		buy.disabled = true
		buy.add_theme_color_override("font_disabled_color", coming_soon_color)
		return
	if CosmicPerks.is_maxed(perk):
		buy.text = "Owned" if perk.get_max_rank() == 1 else "Maxed"
		buy.disabled = true
		return
	var cost := CosmicPerks.get_next_cost(perk)
	if not CosmicPerks.is_rank_unlocked(perk, rank + 1):
		buy.text = "Locked"
		buy.disabled = true
		return
	buy.text = "%s (%d)" % ["Buy" if rank == 0 else "Rank up", cost]
	buy.disabled = not CosmicPerks.can_buy(perk)
	buy.tooltip_text = "%d %s" % [cost, CosmicPerks.CURRENCY_NAME]

func _on_buy_pressed(perk: CosmicPerkData) -> void:
	CosmicPerks.try_buy(perk)
#endregion
