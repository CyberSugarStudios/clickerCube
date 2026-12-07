extends Button
class_name SkillPip
#one perk on the galaxy tree; owned perks take their faction's color

const COLOR_AVAILABLE := Color.WHITE
const COLOR_TOO_EXPENSIVE := Color(0.6, 0.6, 0.6)
const COLOR_LOCKED := Color(0.3, 0.3, 0.35)
const SYMBOL_RADIUS: float = 6.0

@export var skill: SkillNodeData

func _ready() -> void:
	text = skill.display_name
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pressed.connect(_on_pressed)
	GameState.skills_changed.connect(refresh)
	GameState.core_shards_changed.connect(refresh.unbind(1))
	refresh()

func refresh() -> void:
	tooltip_text = build_tooltip()
	if GameState.has_skill(skill):
		modulate = Factions.get_color(skill.faction)
		disabled = true
	elif not GameState.prereqs_met(skill):
		modulate = COLOR_LOCKED
		disabled = true
	else:
		modulate = COLOR_AVAILABLE if GameState.can_buy_skill(skill) else COLOR_TOO_EXPENSIVE
		disabled = not GameState.can_buy_skill(skill)

func build_tooltip() -> String:
	var info := "%s\n%s\n\n%s, Tier %d\nCost: %d Core Shards" % [
		skill.display_name, skill.description, Factions.get_display_name(skill.faction), skill.tier, skill.cost]
	if skill.is_kept_through_collapse():
		info += "\nKept through Collapse"
	return info

func _draw() -> void:
	#the faction symbol sits on the pip's top edge, so factions don't rely on color alone
	Factions.draw_symbol(self, skill.faction, Vector2(size.x / 2.0, 0.0), SYMBOL_RADIUS)

func _on_pressed() -> void:
	GameState.try_buy_skill(skill)
