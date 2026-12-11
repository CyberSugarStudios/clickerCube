extends Resource
class_name UpgradeData

#region - VARS
#region - EXPORTS
@export var id: StringName
@export var display_name: String
@export var base_cost: float = 10.0
@export var cost_growth: float = 1.15
@export var effect_per_level: float = 1.0
##the cap for upgrades without cap stages, 0 = no cap. Ignored once Level Caps has entries
@export var max_level: int = 0
@export var required_skill: SkillNodeData
##for upgrades that unlock something each level: what the shop button says before each purchase,
##in place of the name and level (e.g. "Unlock Silver Cubes"). These upgrades buy one level at a time
@export var level_names: Array[String] = []

@export_group("Cap Stages")
##the max level at each stage: the first is where it starts, each Radiation raise moves to the next one
@export var level_caps: Array[int] = []
##Radiation cost of each raise: the first entry moves stage 1 to stage 2, and so on
@export var raise_costs: Array[int] = []
##what each stage means to the player, shown in the Black Hole panel (e.g. "25%")
@export var cap_labels: Array[String] = []
#endregion
#endregion

func get_cost(level: int) -> float:
	return base_cost * pow(cost_growth, level)

func get_max_level(raises: int = 0) -> int:
	#-1 means there is no cap
	if not level_caps.is_empty():
		return level_caps[clampi(raises, 0, level_caps.size() - 1)]
	return max_level if max_level > 0 else -1

func is_maxed(level: int, raises: int = 0) -> bool:
	var cap := get_max_level(raises)
	return cap >= 0 and level >= cap

func get_raise_count() -> int:
	#how many times Radiation can raise this cap
	return maxi(level_caps.size() - 1, 0)

func get_raise_cost(raises: int) -> int:
	if raise_costs.is_empty():
		return 0
	return raise_costs[clampi(raises, 0, raise_costs.size() - 1)]

func has_level_names() -> bool:
	return not level_names.is_empty()

func get_level_name(level: int) -> String:
	#what buying the level after `level` does, or the plain name when there's no list
	if level_names.is_empty():
		return display_name
	return level_names[clampi(level, 0, level_names.size() - 1)]

func get_cap_label(raises: int) -> String:
	if cap_labels.is_empty():
		return "Lv %d" % get_max_level(raises)
	return cap_labels[clampi(raises, 0, cap_labels.size() - 1)]
