extends Button
class_name DroneShopButton
#the shop's drone buying, shown once Clicker Drone is bought. While Basic Drones are the only type you have,
#the button in the upgrade list buys them like any upgrade (Bulk Buying applies). Once another type is
#unlocked, the button pinned at the top of the shop takes over: it opens the Drones menu, where each type is
#bought and sold, and turns gold while you can afford a drone

#region - EXPORTS
##true for the pinned button that opens the Drones menu; false for the upgrade list button that buys Basic Drones
@export var opens_menu: bool = false
@export var menu: DroneMenu
##shown and hidden along with the pinned button (its section, with the header); leave empty for the list button
@export var section: Control
##the pinned button's border, text and tint while you can afford a drone
@export var gold_color: Color = Color(1.0, 0.8, 0.25)
##how far the pinned button's background leans toward Gold Color
@export var gold_tint: float = 0.18
#endregion

#region - VARS
var is_gold: bool = false
var gold_styles: Dictionary[StringName, StyleBox] = {}
#endregion

func _ready() -> void:
	#the sci-fi font runs wide, so long text wraps instead of stretching the shop
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pressed.connect(_on_pressed)
	GameState.credits_changed.connect(refresh.unbind(1))
	GameState.skills_changed.connect(refresh)
	GameState.upgrades_changed.connect(refresh)
	if opens_menu:
		build_gold_styles()
	refresh()

func refresh() -> void:
	var shown := Drones.has_drones() and Drones.has_other_types() == opens_menu
	visible = shown
	if section:
		section.visible = shown
	if not shown:
		return
	if opens_menu:
		#the price of one more Basic Drone, the cheapest type
		text = "Drones (%d)\nBuy from %s" % [Drones.get_total(), NumFormat.short(Drones.get_buy_cost(Drones.BASIC, 1))]
		show_gold(Drones.can_buy_any())
	else:
		var count := Drones.get_buy_count(Drones.BASIC)
		var count_text := " x%d" % count if GameState.get_buy_amount() != 1 else ""
		text = "Buy Drone (%d)\nCost%s: %s" % [Drones.get_total(), count_text,
			NumFormat.short(Drones.get_buy_cost(Drones.BASIC, count))]
		disabled = not Drones.can_buy(Drones.BASIC)

#region - GOLD WHEN AFFORDABLE
func build_gold_styles() -> void:
	#the theme's button looks, with a gold border and a gold-tinted background
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var style := get_theme_stylebox(state).duplicate() as StyleBoxFlat
		if style == null:
			continue
		style.border_color = gold_color if state == &"normal" else gold_color.lightened(0.3)
		style.bg_color = style.bg_color.lerp(gold_color, gold_tint)
		style.shadow_color = Color(gold_color, 0.3)
		gold_styles[state] = style

func show_gold(affordable: bool) -> void:
	#only when it changes, since credits change many times a second
	if affordable == is_gold:
		return
	is_gold = affordable
	for state in gold_styles:
		if affordable:
			add_theme_stylebox_override(state, gold_styles[state])
		else:
			remove_theme_stylebox_override(state)
	for color_name: StringName in [&"font_color", &"font_hover_color", &"font_focus_color"]:
		if affordable:
			add_theme_color_override(color_name, gold_color.lightened(0.15))
		else:
			remove_theme_color_override(color_name)
#endregion

func _on_pressed() -> void:
	if opens_menu:
		menu.open(self)
	else:
		Drones.buy(Drones.BASIC)
