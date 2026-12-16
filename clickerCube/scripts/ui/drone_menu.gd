extends Control
class_name DroneMenu
#the shop's Drones menu, opened by the Drones button: a section for each drone type, to buy or sell it, in two
#columns beside the shop. While it's open this clear layer covers the screen, so a click anywhere off the menu closes it
#without reaching the cube or the shop under it, except on the click_through controls (the bulk bar), which
#take the click and leave the menu open. Buying and selling follow the shop's bulk setting

#region - EXPORTS
##the menu opens just left of this
@export var shop_panel: Control
##clicks on these reach them instead of closing the menu (the shop's x1/x5/x10/Max bar)
@export var click_through: Array[Control] = []
@export var gap: float = 8.0
##each of the menu's two columns
@export var column_width: float = 330.0
@export var column_gap: float = 14.0
@export var title_font_size: int = 18
@export var name_font_size: int = 15
@export var text_font_size: int = 12
@export var faded_color: Color = Color(0.68, 0.76, 0.86)
##the menu's background; left empty, it's a dark sci-fi panel like the dialogs'
@export var panel_style: StyleBox
#endregion

#region - VARS
var panel: PanelContainer
#the width wrapped text gets inside the panel; set before any is made, so labels never measure themselves at
#no width (one word per line) and stretch the panel down the screen
var text_width: float = 0.0
#the button that opened the menu; the menu lines up with it
var opener: Control
#each type's parts, by type id
var count_labels: Dictionary[StringName, Label] = {}
var buy_buttons: Dictionary[StringName, Button] = {}
var sell_buttons: Dictionary[StringName, Button] = {}
var button_rows: Dictionary[StringName, HBoxContainer] = {}
var locked_labels: Dictionary[StringName, Label] = {}
#the note at the bottom, which says how much selling gives back (Resale Value raises it)
var footer_label: Label
#endregion

func _ready() -> void:
	hide()
	mouse_filter = Control.MOUSE_FILTER_STOP
	build()
	GameState.credits_changed.connect(refresh.unbind(1))
	GameState.upgrades_changed.connect(refresh)
	GameState.skills_changed.connect(refresh)
	#the galaxy opens over it, so it's closed for when you come back
	GameState.run_completed.connect(close.unbind(1))
	GameState.collapsed.connect(close)
	GameState.big_banged.connect(close)
	panel.resized.connect(place)

#region - LAYOUT
func build() -> void:
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", panel_style if panel_style else make_panel_style())
	add_child(panel)
	text_width = column_width - panel.get_theme_stylebox(&"panel").get_minimum_size().x
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override(&"separation", 6)
	panel.add_child(layout)
	layout.add_child(make_label("Drones", title_font_size, Color.WHITE))
	layout.add_child(HSeparator.new())
	#the types in two columns, so all five fit on screen: the first half (rounded up) on the left
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", roundi(column_gap))
	layout.add_child(columns)
	var split := ceili(Drones.TYPES.size() / 2.0)
	for part: Array in [Drones.TYPES.slice(0, split), Drones.TYPES.slice(split)]:
		var column := VBoxContainer.new()
		column.add_theme_constant_override(&"separation", 6)
		columns.add_child(column)
		for type: DroneTypeData in part:
			if column.get_child_count() > 0:
				column.add_child(HSeparator.new())
			column.add_child(make_type_section(type))
	layout.add_child(HSeparator.new())
	footer_label = make_label(get_footer_text(), text_font_size, faded_color, true)
	footer_label.custom_minimum_size.x = text_width * 2.0 + column_gap
	layout.add_child(footer_label)

func get_footer_text() -> String:
	return ("Every drone bought raises the next one's price, whatever its type. Selling gives back %d%% of the last "
		+ "one's price; the free Basic Drone sells last, for nothing.") % roundi(Drones.get_sell_share() * 100.0)

func make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.04, 0.08, 0.97)
	style.border_color = Color(0.25, 0.75, 0.95, 0.85)
	style.set_border_width_all(1)
	style.border_width_bottom = 2
	style.corner_radius_top_left = 12
	style.corner_radius_bottom_right = 12
	style.corner_detail = 1
	style.set_content_margin_all(12.0)
	style.shadow_color = Color(0.2, 0.7, 1.0, 0.18)
	style.shadow_size = 8
	return style

func make_type_section(type: DroneTypeData) -> VBoxContainer:
	#its color, name and count, what it does, then Buy and Sell (or what unlocks it)
	var section := VBoxContainer.new()
	section.add_theme_constant_override(&"separation", 4)
	var header := HBoxContainer.new()
	var swatch := ColorRect.new()
	swatch.color = type.beam_color
	swatch.custom_minimum_size = Vector2(10.0, 10.0)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(swatch)
	var name_label := make_label(type.display_name, name_font_size, type.beam_color.lerp(Color.WHITE, 0.25))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_label)
	var count_label := make_label("", name_font_size, Color.WHITE)
	header.add_child(count_label)
	section.add_child(header)
	section.add_child(make_label(type.description, text_font_size, faded_color, true))

	var row := HBoxContainer.new()
	var buy := make_button()
	buy.pressed.connect(_on_buy_pressed.bind(type))
	row.add_child(buy)
	var sell := make_button()
	sell.pressed.connect(_on_sell_pressed.bind(type))
	row.add_child(sell)
	section.add_child(row)
	var locked_label := make_label("", text_font_size, faded_color, true)
	section.add_child(locked_label)

	count_labels[type.id] = count_label
	buy_buttons[type.id] = buy
	sell_buttons[type.id] = sell
	button_rows[type.id] = row
	locked_labels[type.id] = locked_label
	return section

func make_label(text: String, font_size: int, color: Color, wraps: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	if wraps:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = text_width
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label

func make_button() -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override(&"font_size", text_font_size + 1)
	return button

func place() -> void:
	#just left of the shop, level with the button that opened it, kept on screen
	if not visible or shop_panel == null:
		return
	var screen := get_viewport_rect().size
	var top := opener.global_position.y if opener else gap
	panel.global_position = Vector2(
		maxf(shop_panel.global_position.x - panel.size.x - gap, gap),
		clampf(top, gap, maxf(screen.y - panel.size.y - gap, gap)))
#endregion

#region - SHOWING
func open(from: Control) -> void:
	opener = from
	show()
	refresh()
	fit.call_deferred()

func fit() -> void:
	#once the text has wrapped at its width, shrink to fit and line up again
	panel.reset_size()
	place()

func close() -> void:
	hide()

func refresh() -> void:
	if not visible:
		return
	footer_label.text = get_footer_text()
	for type in Drones.TYPES:
		var unlocked := Drones.is_unlocked(type)
		count_labels[type.id].text = "x%d" % Drones.get_owned(type)
		button_rows[type.id].visible = unlocked
		locked_labels[type.id].visible = not unlocked
		if not unlocked:
			locked_labels[type.id].text = "Unlocked by the %s perk." % type.required_skill.display_name if type.required_skill else ""
			continue
		var buy := buy_buttons[type.id]
		var count := Drones.get_buy_count(type)
		var cost := Drones.get_buy_cost(type, count)
		buy.text = "Buy%s: %s" % [get_count_text(count), NumFormat.short(cost)]
		buy.disabled = GameState.credits < cost

		var sell := sell_buttons[type.id]
		var sell_count := Drones.get_sell_count(type)
		sell.disabled = sell_count <= 0
		if sell_count > 0:
			sell.text = "Sell%s: +%s" % [get_count_text(sell_count), NumFormat.short(Drones.get_refund(type, sell_count))]
			sell.tooltip_text = ""
		else:
			sell.text = "Sell"
			sell.tooltip_text = "None to sell."

func get_count_text(count: int) -> String:
	#" x5" when a press buys or sells more than one
	return " x%d" % count if count != 1 else ""
#endregion

func _has_point(point: Vector2) -> bool:
	#the layer has a hole over each click-through control, so clicks (and hovers) there reach it
	var screen_point := get_global_transform() * point
	for control in click_through:
		if is_instance_valid(control) and control.is_visible_in_tree() and control.get_global_rect().has_point(screen_point):
			return false
	return Rect2(Vector2.ZERO, size).has_point(point)

func _gui_input(event: InputEvent) -> void:
	#a click off the menu (on this clear layer) closes it; the mouse wheel doesn't
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		accept_event()
		close()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _on_buy_pressed(type: DroneTypeData) -> void:
	Drones.buy(type)

func _on_sell_pressed(type: DroneTypeData) -> void:
	Drones.sell(type)
