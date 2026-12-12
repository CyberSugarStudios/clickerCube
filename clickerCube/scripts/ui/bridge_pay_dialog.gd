extends ConfirmationDialog
class_name BridgePayDialog
#buying a bridge perk: it takes the Core Shards of both factions it joins, in any mix. The slider picks the mix,
#from mostly the left column's color to mostly the right's, starting where the two are left most even

#region - EXPORTS
@export var slider_width: float = 380.0
@export var split_font_size: int = 18
@export var left_after_color: Color = Color(0.68, 0.76, 0.86)
#endregion

#region - VARS
var skill: SkillNodeData
var slider: HSlider
var first_label: Label
var second_label: Label
var left_after_label: Label
#endregion

func _ready() -> void:
	ok_button_text = "Buy"
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override(&"separation", 10)
	add_child(layout)

	var prompt := Label.new()
	prompt.text = "Slide to choose how to pay:"
	layout.add_child(prompt)

	slider = HSlider.new()
	slider.step = 1.0
	slider.custom_minimum_size.x = slider_width
	slider.value_changed.connect(update_labels.unbind(1))
	layout.add_child(slider)

	var split_row := HBoxContainer.new()
	first_label = make_split_label(HORIZONTAL_ALIGNMENT_LEFT)
	second_label = make_split_label(HORIZONTAL_ALIGNMENT_RIGHT)
	split_row.add_child(first_label)
	split_row.add_child(second_label)
	layout.add_child(split_row)

	left_after_label = Label.new()
	left_after_label.add_theme_color_override(&"font_color", left_after_color)
	layout.add_child(left_after_label)
	confirmed.connect(_on_confirmed)

func make_split_label(align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = align
	label.add_theme_font_size_override(&"font_size", split_font_size)
	return label

func open(perk: SkillNodeData) -> void:
	skill = perk
	var cost := GameState.get_skill_cost(skill)
	var split_range := CoreShards.get_split_range(cost, skill.faction)
	#the slider is how much of the second (right) color to pay, so dragging right pays more of it
	slider.max_value = cost - split_range.x
	slider.min_value = cost - split_range.y
	slider.value = cost - CoreShards.get_even_split(cost, skill.faction)
	title = "Buy %s: %d Core Shards" % [skill.get_rank_name(GameState.get_skill_rank(skill) + 1), cost]
	update_labels()
	reset_size()
	popup_centered()

func update_labels() -> void:
	if skill == null:
		return
	var kinds := CoreShards.get_kinds(skill.faction)
	var second := int(slider.value)
	var first := GameState.get_skill_cost(skill) - second
	show_part(first_label, first, kinds[0])
	show_part(second_label, second, kinds[1])
	left_after_label.text = "Left after: %d %s, %d %s" % [
		GameState.core_shards[kinds[0]] - first, CoreShards.NAMES[kinds[0]],
		GameState.core_shards[kinds[1]] - second, CoreShards.NAMES[kinds[1]]]

func show_part(label: Label, amount: int, kind: CoreShards.Kind) -> void:
	label.text = "%d %s" % [amount, CoreShards.NAMES[kind]]
	label.add_theme_color_override(&"font_color", CoreShards.get_color(kind))

func _on_confirmed() -> void:
	GameState.try_buy_skill(skill, GameState.get_skill_cost(skill) - int(slider.value))
