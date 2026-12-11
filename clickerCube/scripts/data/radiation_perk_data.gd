extends Resource
class_name RadiationPerkData
#a permanent upgrade bought with Radiation at the black hole. It survives every Collapse

const ROMAN: Array[String] = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X",
	"XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX"]

@export var id: StringName
@export var display_name: String
##what one level does. {value} becomes that level's entry in Values, and {s} becomes "s" unless the value is 1
@export_multiline var effect_text: String
##the Radiation cost of each level, in order; the perk has one level per cost
@export var costs: Array[int] = []
##the effect at each level, one per cost: shown through Effect Text and read by the game
@export var values: Array[float] = []

func get_max_level() -> int:
	return costs.size()

func is_maxed(level: int) -> bool:
	return level >= get_max_level()

func get_next_cost(level: int) -> int:
	#what the next level costs when you own `level` of them
	return costs[level] if level < costs.size() else 0

func get_value(level: int) -> float:
	#0 when not bought yet
	if level <= 0 or values.is_empty():
		return 0.0
	return values[mini(level, values.size()) - 1]

func get_effect(level: int) -> String:
	var value := get_value(level)
	var shown := str(int(value)) if is_equal_approx(value, roundf(value)) else str(value)
	return effect_text.format({"value": shown, "s": "" if is_equal_approx(value, 1.0) else "s"})

func get_level_name(level: int) -> String:
	#"Echo II"; perks with a single level just use their name
	if get_max_level() <= 1 or level <= 0:
		return display_name
	return "%s %s" % [display_name, ROMAN[mini(level, ROMAN.size()) - 1] if level <= ROMAN.size() else str(level)]
