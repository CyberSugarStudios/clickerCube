extends Button
class_name SkillPip
#one perk on the galaxy tree; owned perks glow in their faction's color, and every pip is opaque
#so the prerequisite lines never show through it

#a bridge that can be paid in more than one mix of its two colors asks how, through the tree's pay dialog
signal bridge_buy_requested(skill: SkillNodeData)

#region - CONSTS
const FILL := Color(0.03, 0.05, 0.1)
const ACCENT_AVAILABLE := Color(0.3, 0.85, 1.0)
const ACCENT_TOO_EXPENSIVE := Color(0.4, 0.5, 0.65)
const ACCENT_LOCKED := Color(0.25, 0.28, 0.36)
const TEXT_AVAILABLE := Color(0.9, 0.97, 1.0)
const TEXT_TOO_EXPENSIVE := Color(0.55, 0.62, 0.72)
const TEXT_LOCKED := Color(0.4, 0.43, 0.5)
#locked pips are darkened, never faded, so they stay opaque
const LOCKED_DIM := Color(0.6, 0.6, 0.65)
#how much of the accent color tints the fill, normally and while hovered or pressed
const FILL_TINT: float = 0.08
const OWNED_FILL_TINT: float = 0.3
const HOVER_FILL_TINT: float = 0.2
const PRESSED_FILL_TINT: float = 0.35
const HOVER_GLOW_SIZE: int = 5
const SYMBOL_RADIUS: float = 6.0
#perk tooltips wrap at this width, so long descriptions don't run off the screen
const TOOLTIP_WIDTH: float = 320.0
const MARGIN_X: float = 8.0
const MARGIN_Y: float = 2.0
const FONT_COLORS: Array[StringName] = [&"font_color", &"font_hover_color", &"font_pressed_color",
	&"font_hover_pressed_color", &"font_focus_color", &"font_disabled_color"]
#endregion

#region - VARS
@export var skill: SkillNodeData
#the theme's button style, copied for each state so the pips match the other buttons
var base_style: StyleBoxFlat
#endregion

func _ready() -> void:
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	base_style = get_theme_stylebox(&"normal") as StyleBoxFlat
	if base_style == null:
		base_style = StyleBoxFlat.new()
	pressed.connect(_on_pressed)
	GameState.skills_changed.connect(refresh)
	GameState.core_shards_changed.connect(refresh.unbind(1))
	refresh()

#region - STATE
func refresh() -> void:
	#perks with ranks show how many you own, e.g. "Coffers (1/3)", under the rank's own name if it has one
	#("Silver Core (2/9)")
	var max_rank := skill.get_max_rank()
	var rank := GameState.get_skill_rank(skill)
	text = skill.get_title(rank)
	if max_rank > 1:
		text = "%s (%d/%d)" % [text, rank, max_rank]
	tooltip_text = build_tooltip()
	self_modulate = Color.WHITE
	if GameState.has_skill(skill):
		#owned perks keep their glow; one with ranks left stays pressable while you can afford the next
		var color := Factions.get_color(skill.faction)
		apply_style(color, OWNED_FILL_TINT, color.lightened(0.5))
		disabled = not GameState.can_buy_skill(skill)
	elif not GameState.prereqs_met(skill):
		apply_style(ACCENT_LOCKED, FILL_TINT, TEXT_LOCKED)
		self_modulate = LOCKED_DIM
		disabled = true
	elif GameState.can_buy_skill(skill):
		apply_style(ACCENT_AVAILABLE, FILL_TINT, TEXT_AVAILABLE)
		disabled = false
	else:
		apply_style(ACCENT_TOO_EXPENSIVE, FILL_TINT, TEXT_TOO_EXPENSIVE)
		disabled = true

func apply_style(accent: Color, tint: float, text_color: Color) -> void:
	var normal := make_style(accent, tint, 0)
	add_theme_stylebox_override(&"normal", normal)
	add_theme_stylebox_override(&"disabled", normal)
	add_theme_stylebox_override(&"hover", make_style(accent.lightened(0.3), HOVER_FILL_TINT, HOVER_GLOW_SIZE))
	var pressed_style := make_style(accent.lightened(0.4), PRESSED_FILL_TINT, HOVER_GLOW_SIZE)
	add_theme_stylebox_override(&"pressed", pressed_style)
	add_theme_stylebox_override(&"hover_pressed", pressed_style)
	var focus := make_style(accent.lightened(0.5), 0.0, 0)
	focus.draw_center = false
	add_theme_stylebox_override(&"focus", focus)
	for font_color in FONT_COLORS:
		add_theme_color_override(font_color, text_color)

func make_style(accent: Color, tint: float, glow_size: int) -> StyleBoxFlat:
	#an opaque copy of the theme's button, with this pip's accent on the border and a hint of it in the fill
	var style := base_style.duplicate() as StyleBoxFlat
	style.bg_color = FILL.lerp(accent, tint)
	style.border_color = accent
	style.content_margin_left = MARGIN_X
	style.content_margin_right = MARGIN_X
	style.content_margin_top = MARGIN_Y
	style.content_margin_bottom = MARGIN_Y
	style.shadow_color = Color(accent, 0.35)
	style.shadow_size = glow_size
	return style
#endregion

#region - LAYOUT
func set_pip_size(pip_size: Vector2, font_size: int) -> void:
	#called by the tree, which shrinks the pips and their text to fit the window
	add_theme_font_size_override(&"font_size", font_size)
	custom_minimum_size = pip_size
	size = pip_size
#endregion

func build_tooltip() -> String:
	var rank := GameState.get_skill_rank(skill)
	var info := "%s\n%s\n\n%s, Tier %d" % [
		skill.get_rank_name(rank), skill.description, Factions.get_display_name(skill.faction), skill.tier]
	#"3 Red Core Shards", or for a bridge "4 Purple or Red Core Shards, in any mix"
	var shards := "%s Core Shards%s" % [CoreShards.describe_kinds(skill.faction), ", in any mix" if skill.is_bridge() else ""]
	if skill.get_max_rank() <= 1:
		info += "\nCost: %d %s" % [skill.cost, shards]
	elif GameState.is_skill_maxed(skill):
		info += "\nRank %d of %d (max)" % [rank, skill.get_max_rank()]
	else:
		info += "\nRank %d of %d, next rank: %d %s" % [rank, skill.get_max_rank(), GameState.get_skill_cost(skill), shards]
		if not skill.rank_names.is_empty():
			info += "\nNext: %s" % skill.get_rank_name(rank + 1)
	if skill.is_kept_through_collapse():
		info += "\nKept through Collapse"
	return info

func _make_custom_tooltip(for_text: String) -> Object:
	#a wrapping label in the theme's tooltip style
	var label := Label.new()
	label.theme_type_variation = &"TooltipLabel"
	label.text = for_text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = TOOLTIP_WIDTH
	return label

func _draw() -> void:
	#the faction symbol sits on the pip's top edge, so factions don't rely on color alone
	Factions.draw_symbol(self, skill.faction, Vector2(size.x / 2.0, 0.0), SYMBOL_RADIUS)

func _on_pressed() -> void:
	#a bridge you could pay for in more than one mix asks how first; everything else is bought right away
	if skill.is_bridge():
		var split_range := CoreShards.get_split_range(GameState.get_skill_cost(skill), skill.faction)
		if split_range.y > split_range.x:
			bridge_buy_requested.emit(skill)
			return
	GameState.try_buy_skill(skill)
