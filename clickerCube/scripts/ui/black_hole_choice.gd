extends ConfirmationDialog
class_name BlackHoleChoice
#opened by Continue after run 1: black holes for the next run, each paying its Core Shards mostly in one color
#(Purple, Red, Yellow, left to right). A color whose tree is full gets no black hole (see CoreShards.get_open_kinds),
#and a note says so. Picking one starts the run; Back returns to the galaxy

signal picked(lean: CoreShards.Kind)

#region - EXPORTS
@export var card_size: Vector2 = Vector2(200.0, 170.0)
@export var card_gap: int = 16
@export var card_padding: int = 12
@export var title_font_size: int = 16
@export var row_font_size: int = 14
@export var total_font_size: int = 12
@export var icon_radius: float = 7.0
##rows for colors a black hole pays none of are faded to this
@export var empty_row_alpha: float = 0.35
@export var note_color: Color = Color(0.68, 0.76, 0.86)
#endregion

#region - VARS
var cards: HBoxContainer
var note_label: Label
#endregion

func _ready() -> void:
	cancel_button_text = "Back"
	#the cards are the choice, so there's no OK
	get_ok_button().hide()
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override(&"separation", card_gap)
	add_child(layout)
	cards = HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override(&"separation", card_gap)
	layout.add_child(cards)
	note_label = make_label("", total_font_size, note_color)
	layout.add_child(note_label)

func open() -> void:
	for card in cards.get_children():
		cards.remove_child(card)
		card.queue_free()
	var open_kinds := CoreShards.get_open_kinds()
	for lean in open_kinds:
		add_card(lean, CoreShards.get_choice(lean))
	title = "Run %d: %s" % [CoreShards.get_next_run(), "Choose a Black Hole" if open_kinds.size() > 1 else "Black Hole"]
	note_label.text = get_note(open_kinds)
	note_label.visible = not note_label.text.is_empty()
	reset_size()
	popup_centered()

#region - CARDS
func add_card(lean: CoreShards.Kind, mix: Array[int]) -> void:
	#a button bordered in its color, listing what it pays in each color and in total
	var card := Button.new()
	card.custom_minimum_size = card_size
	card.focus_mode = Control.FOCUS_NONE
	cards.add_child(card)
	style_card(card, CoreShards.get_color(lean))
	card.pressed.connect(_on_card_pressed.bind(lean))

	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, card_padding)
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(layout)
	layout.add_child(make_label("Leans %s" % CoreShards.NAMES[lean], title_font_size, CoreShards.get_color(lean)))
	for kind: CoreShards.Kind in CoreShards.Kind.values():
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ShardIcon.new(kind, icon_radius))
		row.add_child(make_label("%d %s" % [mix[kind], CoreShards.NAMES[kind]], row_font_size, CoreShards.get_color(kind)))
		if mix[kind] == 0:
			row.modulate.a = empty_row_alpha
		layout.add_child(row)
	layout.add_child(make_label("%d Core Shards" % CoreShards.sum(mix), total_font_size, Color.WHITE))

func style_card(card: Button, color: Color) -> void:
	#the theme's button, with the black hole's color on a thicker border
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var style := card.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		if style == null:
			continue
		style.border_color = color if state == &"normal" else color.lightened(0.35)
		style.set_border_width_all(2)
		style.shadow_color = Color(color, 0.3)
		card.add_theme_stylebox_override(state, style)

func get_note(open_kinds: Array[CoreShards.Kind]) -> String:
	#why a color is missing: "No Purple black holes: the Religious tree is full"
	var closed: PackedStringArray = []
	var trees: PackedStringArray = []
	for kind: CoreShards.Kind in CoreShards.Kind.values():
		if kind not in open_kinds:
			closed.append(CoreShards.NAMES[kind])
			trees.append(Factions.get_display_name(CoreShards.get_faction(kind)))
	if closed.is_empty():
		return ""
	return "No %s black holes: the %s %s full" % [
		" or ".join(closed), " and ".join(trees), "tree is" if trees.size() == 1 else "trees are"]

func make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label
#endregion

func _on_card_pressed(lean: CoreShards.Kind) -> void:
	hide()
	picked.emit(lean)
