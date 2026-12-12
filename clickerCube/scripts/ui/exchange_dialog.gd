extends ConfirmationDialog
class_name ExchangeDialog
#the galaxy's Exchange button: trades Core Shards of one color for another, CoreShards.EXCHANGE_RATE to 1.
#Pick a color to give and one to get, then slide how many to get. It stays open after each trade, so several
#can be made in a row; Close, or a click anywhere off it, returns to the galaxy

#region - EXPORTS
@export var color_button_size: Vector2 = Vector2(132.0, 40.0)
@export var slider_width: float = 420.0
@export var trade_font_size: int = 18
@export var icon_radius: float = 7.0
@export var faded_color: Color = Color(0.68, 0.76, 0.86)
##colors that can't be picked are faded to this
@export var disabled_alpha: float = 0.4
#endregion

#region - VARS
var give: CoreShards.Kind = CoreShards.Kind.PURPLE
var receive: CoreShards.Kind = CoreShards.Kind.RED
var give_buttons: Array[Button] = []
var receive_buttons: Array[Button] = []
#each color button's "12 Purple" label, so the counts can change without rebuilding the buttons
var give_labels: Array[Label] = []
var receive_labels: Array[Label] = []
var slider: HSlider
var trade_label: Label
var after_label: Label
#a clear cover over the galaxy while this is open; a click on it closes this without reaching the perks under it
var click_catcher: Control
#endregion

func _ready() -> void:
	title = "Exchange Core Shards"
	ok_button_text = "Exchange"
	cancel_button_text = "Close"
	#stays open, so a few trades can be made in a row
	dialog_hide_on_ok = false
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override(&"separation", 10)
	add_child(layout)

	layout.add_child(make_label("Trade %d shards of one color for 1 of another." % CoreShards.EXCHANGE_RATE, faded_color))
	layout.add_child(make_color_row("Give", give_buttons, give_labels, _on_give_pressed))
	layout.add_child(make_color_row("Get", receive_buttons, receive_labels, _on_get_pressed))

	slider = HSlider.new()
	slider.step = 1.0
	slider.custom_minimum_size.x = slider_width
	slider.value_changed.connect(update_labels.unbind(1))
	layout.add_child(slider)

	trade_label = make_label("", Color.WHITE)
	trade_label.add_theme_font_size_override(&"font_size", trade_font_size)
	layout.add_child(trade_label)
	after_label = make_label("", faded_color)
	layout.add_child(after_label)
	confirmed.connect(_on_confirmed)
	add_click_catcher()

#region - LAYOUT
func add_click_catcher() -> void:
	#an exclusive dialog swallows clicks off it before any script sees them, so this one isn't exclusive,
	#and the cover blocks the galaxy instead
	exclusive = false
	click_catcher = Control.new()
	click_catcher.name = "ExchangeClickCatcher"
	click_catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	click_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	click_catcher.hide()
	click_catcher.gui_input.connect(_on_catcher_input)
	visibility_changed.connect(func() -> void: click_catcher.visible = visible)
	#the parent is still adding its children; last in line draws over the rest of the galaxy
	get_parent().add_child.call_deferred(click_catcher)

func make_color_row(heading: String, buttons: Array[Button], labels: Array[Label], on_pressed: Callable) -> HBoxContainer:
	#"Give" or "Get", then a toggle button per color, only one of which is down at a time
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	var heading_label := make_label(heading, Color.WHITE)
	heading_label.custom_minimum_size.x = 56.0
	heading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(heading_label)
	var group := ButtonGroup.new()
	for kind: CoreShards.Kind in CoreShards.Kind.values():
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = color_button_size
		button.focus_mode = Control.FOCUS_NONE
		style_color_button(button, CoreShards.get_color(kind))
		button.pressed.connect(on_pressed.bind(kind))
		row.add_child(button)
		buttons.append(button)

		var content := HBoxContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(content)
		content.add_child(ShardIcon.new(kind, icon_radius))
		var label := make_label("", CoreShards.get_color(kind))
		content.add_child(label)
		labels.append(label)
	return row

func style_color_button(button: Button, color: Color) -> void:
	#the theme's button with a faint border in its color, which brightens and thickens while it's picked
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var style := button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		if style == null:
			continue
		var picked := state == &"pressed" or state == &"hover_pressed"
		style.border_color = color if picked else Color(color, 0.35)
		style.set_border_width_all(2 if picked else 1)
		if picked:
			style.bg_color = style.bg_color.lerp(color, 0.25)
			style.shadow_color = Color(color, 0.3)
		button.add_theme_stylebox_override(state, style)

func make_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", color)
	return label
#endregion

#region - SHOWING
func open() -> void:
	#the last picks stay if they still make sense: otherwise give the color you have most of, and get one
	#whose tree still has perks to buy
	if CoreShards.get_max_exchange(give) <= 0:
		give = get_most_kind()
	var wanted := CoreShards.get_open_kinds().filter(func(kind: CoreShards.Kind) -> bool: return kind != give)
	if receive == give or (receive not in wanted and not wanted.is_empty()):
		receive = wanted[0] if not wanted.is_empty() else get_next_kind(give)
	slider.value = 1.0
	refresh()
	reset_size()
	popup_centered()

func get_most_kind() -> CoreShards.Kind:
	var most := CoreShards.Kind.PURPLE
	for kind: CoreShards.Kind in CoreShards.Kind.values():
		if GameState.core_shards[kind] > GameState.core_shards[most]:
			most = kind
	return most

func get_next_kind(kind: CoreShards.Kind) -> CoreShards.Kind:
	return ((kind + 1) % CoreShards.Kind.size()) as CoreShards.Kind

func refresh() -> void:
	#counts, which colors can be picked, and the slider's range, after opening or a trade
	for kind: CoreShards.Kind in CoreShards.Kind.values():
		var count := "%d %s" % [GameState.core_shards[kind], CoreShards.NAMES[kind]]
		give_labels[kind].text = count
		receive_labels[kind].text = count
		set_choice(give_buttons[kind], kind == give, CoreShards.get_max_exchange(kind) <= 0)
		set_choice(receive_buttons[kind], kind == receive, kind == give)
	var most := CoreShards.get_max_exchange(give)
	slider.max_value = maxi(most, 1)
	slider.min_value = 1.0
	slider.editable = most > 1
	get_ok_button().disabled = most <= 0
	update_labels()

func set_choice(button: Button, picked: bool, off: bool) -> void:
	#a button group only unpresses the others on a click, so each is set here
	button.set_pressed_no_signal(picked)
	button.disabled = off
	button.modulate.a = disabled_alpha if off else 1.0

func update_labels() -> void:
	var amount := int(slider.value)
	if CoreShards.get_max_exchange(give) <= 0:
		trade_label.text = "Nothing to trade"
		after_label.text = "It takes %d shards of one color to get 1 of another." % CoreShards.EXCHANGE_RATE
		return
	trade_label.text = "Give %d %s, get %d %s" % [
		amount * CoreShards.EXCHANGE_RATE, CoreShards.NAMES[give], amount, CoreShards.NAMES[receive]]
	var after: Array[int] = GameState.core_shards.duplicate()
	after[give] -= amount * CoreShards.EXCHANGE_RATE
	after[receive] += amount
	var parts: PackedStringArray = []
	for kind: CoreShards.Kind in CoreShards.Kind.values():
		parts.append("%d %s" % [after[kind], CoreShards.NAMES[kind]])
	after_label.text = "After: " + ", ".join(parts)
#endregion

func _on_give_pressed(kind: CoreShards.Kind) -> void:
	give = kind
	#can't get the color you're giving, so move Get along
	if receive == give:
		receive = get_next_kind(give)
	refresh()

func _on_get_pressed(kind: CoreShards.Kind) -> void:
	receive = kind
	refresh()

func _on_catcher_input(event: InputEvent) -> void:
	#a click off the dialog closes it (the mouse wheel doesn't)
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		click_catcher.accept_event()
		hide()

func _on_confirmed() -> void:
	CoreShards.exchange(give, receive, int(slider.value))
	#keep the amount if it can still be paid; refresh clamps it to what's left otherwise
	refresh()
